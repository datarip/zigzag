import AppKit
import Testing
@testable import Zigzag

/// The card and favorite drag fixes from the third hand test: one drop for the line and the landing, a card kept
/// at the top level or demoted inside a folder, cross-window grids, the shut folder's wait and flash, and the
/// favorites-only numbers.
@MainActor
struct SidebarCardDragTests {
    /// Runs `body` against a fresh library, putting the saved one back afterwards.
    private func withLibrary(_ body: () throws -> Void) rethrows {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        try body()
    }

    /// Waits for `condition`, looking every 20 ms, for `seconds` of looking. A busy test host can hold the
    /// main thread past the spring's 0.8 seconds, so the open is waited for, not measured with one sleep.
    private func until(_ seconds: Double = 3, _ condition: () -> Bool) async -> Bool {
        for _ in 0..<Int(seconds / 0.02) {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    private struct Tree {
        let space: UUID
        let a: Bookmark, b: Bookmark, c: Bookmark, d: Bookmark, e: Bookmark
        let work: BookmarkFolder, docs: BookmarkFolder, old: BookmarkFolder
    }

    private func makeTree() throws -> Tree {
        let space = Library.shared.spaces[0].id
        func page(_ title: String, _ path: String) throws -> Bookmark {
            try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/\(path)")!, title: title, to: space))
        }
        let a = try page("A", "a"), b = try page("B", "b"), c = try page("C", "c"), d = try page("D", "d"), e = try page("E", "e")
        let work = try #require(Library.shared.addFolder(named: "Work", with: [a.id, e.id], in: space))
        let docs = try #require(Library.shared.addFolder(named: "Docs", with: [b.id, c.id], in: space, parent: .some(work.id)))
        let old = try #require(Library.shared.addFolder(named: "Old", with: [d.id], in: space, parent: .some(work.id)))
        return Tree(space: space, a: a, b: b, c: c, d: d, e: e, work: work, docs: docs, old: old)
    }

    private func window(_ manager: TabManager) -> BrowserWindowController {
        BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
    }

    private func screenPoint(_ topLeft: NSPoint, in window: NSWindow) -> NSPoint {
        window.convertPoint(toScreen: NSPoint(x: topLeft.x, y: window.frame.height - topLeft.y))
    }

    /// The middle of a row as it is on screen now, after any layout that followed the first read.
    private func point(of row: NSView, in window: NSWindow) -> NSPoint {
        window.convertPoint(toScreen: row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil))
    }

    private func rows(_ list: SidebarListView) -> [String: NSRect] {
        Dictionary(uniqueKeysWithValues: list.debugRows().map { ($0.0, $0.1) })
    }

    /// X1 above Old: the line draws above Old and the drop lands above Old, inside Work.
    @Test func aFavoriteOverOldDrawsAndLandsAtTheSameGap() throws {
        try withLibrary {
            let tree = try makeTree()
            let profile = Library.shared.profileID(ofSpace: tree.space)
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/x1")!, title: "X1", in: profile)
            let manager = TabManager(spaceID: tree.space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.window?.orderFront(nil)
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let frames = rows(list)
            let old = try #require(frames["folder:Old"])
            let d = try #require(frames["pin:D"])
            let point = screenPoint(NSPoint(x: old.midX, y: old.minY + 1), in: try #require(controller.window))
            let drop = list.externalHover(at: point, allowsPinned: true, carrying: .bookmark(favorite.id))
            let resolved = try #require(drop)
            #expect(resolved.folder == tree.work.id)
            #expect(resolved.index == Library.shared.bookmarks(in: tree.space).firstIndex { $0.id == tree.d.id })
            let line = try #require(list.debugInsertionLineInWindow())
            #expect(abs(line.midY - (old.minY - Tokens.Sidebar.rowGap / 2)) <= 1)
            #expect(abs(line.midY - (d.minY - Tokens.Sidebar.rowGap / 2)) > 1)
            _ = controller.dropFavorite(favorite, at: point, to: list.externalDropTarget)
            #expect(Library.shared.folderID(containing: favorite.id) == tree.work.id)
            let order = Library.shared.bookmarks(in: tree.space).map(\.id)
            #expect(order.firstIndex(of: favorite.id) == order.firstIndex(of: tree.d.id).map { $0 - 1 })
        }
    }

    /// X1 below Docs: the line and the landing are the gap above B, inside Docs.
    @Test func aFavoriteBelowDocsDrawsAndLandsAboveB() throws {
        try withLibrary {
            let tree = try makeTree()
            let profile = Library.shared.profileID(ofSpace: tree.space)
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/x1")!, title: "X1", in: profile)
            let manager = TabManager(spaceID: tree.space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.window?.orderFront(nil)
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let frames = rows(list)
            let docs = try #require(frames["folder:Docs"])
            let b = try #require(frames["pin:B"])
            let point = screenPoint(NSPoint(x: docs.midX, y: docs.maxY + 1), in: try #require(controller.window))
            let drop = list.externalHover(at: point, allowsPinned: true, carrying: .bookmark(favorite.id))
            let resolved = try #require(drop)
            #expect(resolved.folder == tree.docs.id)
            #expect(resolved.index == Library.shared.bookmarks(in: tree.space).firstIndex { $0.id == tree.b.id })
            let line = try #require(list.debugInsertionLineInWindow())
            #expect(abs(line.midY - (b.minY - Tokens.Sidebar.rowGap / 2)) <= 1)
            _ = controller.dropFavorite(favorite, at: point, to: list.externalDropTarget)
            #expect(Library.shared.folderID(containing: favorite.id) == tree.docs.id)
            let order = Library.shared.bookmarks(in: tree.space).map(\.id)
            #expect(order.firstIndex(of: favorite.id) == order.firstIndex(of: tree.b.id).map { $0 - 1 })
        }
    }

    /// A pinned card dropped at the top level stays a card; inside Work it is demoted to a row there.
    @Test func aCardStaysACardAtTheRootAndBecomesARowInsideAFolder() throws {
        try withLibrary {
            let tree = try makeTree()
            let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: tree.space))
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let manager = TabManager(spaceID: tree.space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.window?.orderFront(nil)
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let list = controller.sidebar.list
            let grid = controller.sidebar.pinnedTiles
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let frames = rows(list)
            let first = try #require(frames.values.min { $0.minY < $1.minY })
            let top = screenPoint(NSPoint(x: first.midX, y: first.minY - 2), in: try #require(controller.window))
            _ = grid.onDragMove?(f, top)
            _ = grid.onDrop?(f, top)
            #expect(Library.shared.folderID(containing: f.id) == nil)
            #expect(grid.tileIDs.contains(f.id))
            // Inside Work, in the gap above A.
            let a = try #require(frames["pin:A"])
            let inside = screenPoint(NSPoint(x: a.midX, y: a.minY - 1), in: try #require(controller.window))
            _ = grid.onDragMove?(f, inside)
            _ = grid.onDrop?(f, inside)
            #expect(Library.shared.folderID(containing: f.id) == tree.work.id)
            #expect(!grid.tileIDs.contains(f.id))
            #expect(list.debugRows().contains { $0.0 == "pin:F" })
        }
    }

    /// A pinned card and a tab cross into another window's grids, and a tab moves before it becomes a card.
    @Test func cardsAndTabsMoveIntoAnotherWindowsGrids() throws {
        try withLibrary {
            let tree = try makeTree()
            let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: tree.space))
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g")!, title: "G", to: tree.space))
            let sourceManager = TabManager(spaceID: tree.space)
            let targetManager = TabManager(spaceID: tree.space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager)
            let target = window(targetManager)
            defer { source.window?.close(); target.window?.close() }
            source.window?.orderFront(nil)
            target.window?.orderFront(nil)
            // A pinned card to the other window's favorites.
            target.sidebar.favorites.isDropTarget = true
            _ = target.takePinned(f.id, from: source, at: .zero)
            #expect(Library.shared.isFavorite(f.id))
            // A pinned card to the other window's pinned cards.
            target.sidebar.favorites.isDropTarget = false
            target.sidebar.pinnedTiles.isDropTarget = true
            _ = target.takePinned(g.id, from: source, at: .zero)
            #expect(Library.shared.spaceID(ofBookmark: g.id) == tree.space)
            #expect(Library.shared.isFavorite(g.id) == false)
            // A tab to the other window's favorites, then another to its pinned cards.
            let tab = Tab(url: URL(string: "https://example.com/tab")!, title: "Tab", spaceID: tree.space)
            sourceManager.adopt([tab], in: tree.space)
            #expect(target.listFavoriteTabInWindow(tab, controller: source))
            #expect(targetManager.tab(with: tab.id) === tab || targetManager.bookmarkTab(for: tab.bookmarkID ?? UUID()) != nil)
            let tab2 = Tab(url: URL(string: "https://example.com/tab2")!, title: "Tab 2", spaceID: tree.space)
            sourceManager.adopt([tab2], in: tree.space)
            target.sidebar.favorites.isDropTarget = false
            target.sidebar.pinnedTiles.isDropTarget = true
            #expect(target.listPinTabInWindowToTiles(tab2, from: source))
            #expect(targetManager.bookmarkTab(for: tab2.bookmarkID ?? UUID()) != nil)
        }
    }

    /// A card over a shut folder lights it, flashes twice and opens it after the 0.8 second wait.
    @Test func aCardOverAShutFolderFlashesTwiceThenOpensIt() async throws {
        let saved = Library.shared.snapshot
        defer { Library.shared.restore(saved) }
        do {
            let tree = try makeTree()
            Library.shared.setFolderOpen(tree.old.id, false)
            let profile = Library.shared.profileID(ofSpace: tree.space)
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/x1")!, title: "X1", in: profile)
            let manager = TabManager(spaceID: tree.space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.window?.orderFront(nil)
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let oldFrame = try #require(rows(list)["folder:Old"])
            let point = screenPoint(NSPoint(x: oldFrame.midX, y: oldFrame.midY), in: try #require(controller.window))
            _ = list.externalHover(at: point, allowsPinned: true, carrying: .bookmark(favorite.id))
            let row = try #require(list.folderRow(tree.old.id) as? FolderRowView)
            #expect(!row.isDropTarget)
            try await Task.sleep(for: .milliseconds(120))
            #expect(row.isDropTarget)
            #expect(row.debugDropFlashes == 2)
            // The 0.8 second wait: still shut at 0.7, then open. A shorter spring opens too soon and fails here.
            try await Task.sleep(for: .milliseconds(580))
            #expect(Library.shared.folder(tree.old.id)?.isOpen == false, "still shut at 0.7 seconds")
            #expect(await until { Library.shared.folder(tree.old.id)?.isOpen == true }, "opens after 0.8 seconds")
        }
    }
    /// A folder opened by the drag closes when the pointer leaves it for another folder. The folder that holds the
    /// new pointer stays open, and so does the folder a drop lands in.
    @Test func aFolderOpenedByTheDragClosesWhenThePointerLeavesIt() async throws {
        let saved = Library.shared.snapshot
        defer { Library.shared.restore(saved) }
        let tree = try makeTree()
        Library.shared.setFolderOpen(tree.work.id, false)
        Library.shared.setFolderOpen(tree.docs.id, false)
        let profile = Library.shared.profileID(ofSpace: tree.space)
        let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/x1")!, title: "X1", in: profile)
        let manager = TabManager(spaceID: tree.space)
        defer { manager.invalidate() }
        let controller = window(manager)
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        let list = controller.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let window = try #require(controller.window)
        func point(_ name: String, y: CGFloat? = nil) throws -> NSPoint {
            let frame = try #require(rows(list)[name])
            return screenPoint(NSPoint(x: frame.midX, y: y ?? frame.midY), in: window)
        }
        _ = list.externalHover(at: try point("folder:Work"), allowsPinned: true, carrying: .bookmark(favorite.id))
        #expect(await until { Library.shared.folder(tree.work.id)?.isOpen == true })
        _ = list.externalHover(at: try point("folder:Docs"), allowsPinned: true, carrying: .bookmark(favorite.id))
        #expect(await until { Library.shared.folder(tree.docs.id)?.isOpen == true })
        // The gap above A is inside Work but outside Docs. Docs closes, Work stays.
        let a = try #require(rows(list)["pin:A"])
        _ = list.externalHover(at: screenPoint(NSPoint(x: a.midX, y: a.minY - 1), in: window),
                               allowsPinned: true, carrying: .bookmark(favorite.id))
        #expect(Library.shared.folder(tree.docs.id)?.isOpen == false)
        #expect(Library.shared.folder(tree.work.id)?.isOpen == true)
        let drop = try #require(list.externalDropTarget)
        #expect(drop.folder == tree.work.id)
        list.externalDragFinished(keeping: drop)
        #expect(Library.shared.folder(tree.work.id)?.isOpen == true)
    }
    /// A folder a canceled drag opened closes again. The landing path keeps the folder it lands in.
    @Test func aCancelledDragClosesTheFolderItOpened() async throws {
        let saved = Library.shared.snapshot
        defer { Library.shared.restore(saved) }
        let tree = try makeTree()
        Library.shared.setFolderOpen(tree.old.id, false)
        let profile = Library.shared.profileID(ofSpace: tree.space)
        let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/x1")!, title: "X1", in: profile)
        let manager = TabManager(spaceID: tree.space)
        defer { manager.invalidate() }
        let controller = window(manager)
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        let list = controller.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let window = try #require(controller.window)
        let old = try #require(rows(list)["folder:Old"])
        _ = list.externalHover(at: screenPoint(NSPoint(x: old.midX, y: old.midY), in: window),
                               allowsPinned: true, carrying: .bookmark(favorite.id))
        #expect(await until { Library.shared.folder(tree.old.id)?.isOpen == true })
        list.externalDragFinished(keeping: nil)
        #expect(Library.shared.folder(tree.old.id)?.isOpen == false)
    }

    /// A folder open before the drag is never in the ledger, so moving away leaves it open.
    @Test func aFolderAlreadyOpenStaysOpenWhenTheDragMovesOn() async throws {
        let saved = Library.shared.snapshot
        defer { Library.shared.restore(saved) }
        let tree = try makeTree()
        Library.shared.setFolderOpen(tree.work.id, true)
        Library.shared.setFolderOpen(tree.docs.id, false)
        let profile = Library.shared.profileID(ofSpace: tree.space)
        let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/x1")!, title: "X1", in: profile)
        let manager = TabManager(spaceID: tree.space)
        defer { manager.invalidate() }
        let controller = window(manager)
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        let list = controller.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let window = try #require(controller.window)
        func point(_ name: String) throws -> NSPoint {
            let frame = try #require(rows(list)[name])
            return screenPoint(NSPoint(x: frame.midX, y: frame.midY), in: window)
        }

        _ = list.externalHover(at: try point("folder:Work"), allowsPinned: true, carrying: .bookmark(favorite.id))
        try await Task.sleep(for: .milliseconds(150))
        _ = list.externalHover(at: try point("folder:Docs"), allowsPinned: true, carrying: .bookmark(favorite.id))
        try await Task.sleep(for: .milliseconds(1000))
        #expect(Library.shared.folder(tree.docs.id)?.isOpen == true)
        #expect(Library.shared.folder(tree.work.id)?.isOpen == true)
        list.externalDragFinished(keeping: nil)
        #expect(Library.shared.folder(tree.docs.id)?.isOpen == false)
        #expect(Library.shared.folder(tree.work.id)?.isOpen == true)
    }

    /// A fast sweep across shut folders lights none of the rows it crosses. The landing is the last folder at once;
    /// the fill waits for the rest, then the one folder left behind flashes twice and opens. A row left behind goes
    /// dark at once, with no fade or flash still running.
    @Test func aFastSweepLightsOnlyTheFolderItStopsOn() async throws {
        let saved = Library.shared.snapshot
        defer { Library.shared.restore(saved) }
        let tree = try makeTree()
        let names = ["Library", "Java", "Web", "Linux", "Saved 2", "Saved 3", "Saved 4"]
        var folders: [(id: UUID, name: String)] = []
        for name in names {
            let page = try #require(Library.shared.addBookmark(
                url: URL(string: "https://example.com/\(UUID().uuidString)")!, title: name + " page", to: tree.space))
            let folder = try #require(Library.shared.addFolder(named: name, with: [page.id], in: tree.space))
            Library.shared.setFolderOpen(folder.id, false)
            folders.append((folder.id, name))
        }
        let profile = Library.shared.profileID(ofSpace: tree.space)
        let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/x1")!, title: "X1", in: profile)
        let manager = TabManager(spaceID: tree.space)
        defer { manager.invalidate() }
        let controller = window(manager)
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        let list = controller.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let frames = rows(list)
        let ordered = folders.compactMap { folder -> (id: UUID, name: String, frame: NSRect)? in
            frames["folder:" + folder.name].map { (folder.id, folder.name, $0) }
        }.sorted { $0.frame.minY < $1.frame.minY }
        #expect(ordered.count == names.count)
        let window = try #require(controller.window)

        // The whole sweep lands in one turn of the run loop, as a quick hand moves it: no row waits long enough to
        // light while the pointer crosses it.
        for folder in ordered {
            let row = try #require(list.folderRow(folder.id))
            _ = list.externalHover(at: point(of: row, in: window), allowsPinned: true, carrying: .bookmark(favorite.id))
        }
        let last = try #require(ordered.last)
        #expect(list.externalDropTarget?.folder == last.id)
        for folder in ordered {
            #expect((list.folderRow(folder.id) as? FolderRowView)?.isDropTarget == false, "\(folder.name)")
        }

        try await Task.sleep(for: .milliseconds(120))
        for folder in ordered {
            let row = try #require(list.folderRow(folder.id) as? FolderRowView)
            #expect(row.isDropTarget == (folder.id == last.id), "\(folder.name)")
            if folder.id != last.id { #expect(row.debugDropFlashes == 0, "\(folder.name) flashed") }
        }
        let lastRow = try #require(list.folderRow(last.id) as? FolderRowView)
        #expect(lastRow.debugDropFlashes == 2)
        #expect(!lastRow.debugDropAnimations.isEmpty)

        // Leaving it for another folder clears it at once: no fill, no flash, still running.
        let first = try #require(ordered.first)
        let firstView = try #require(list.folderRow(first.id))
        _ = list.externalHover(at: point(of: firstView, in: window), allowsPinned: true, carrying: .bookmark(favorite.id))
        #expect(!lastRow.isDropTarget)
        #expect(lastRow.debugDropAnimations.isEmpty)

        try await Task.sleep(for: .milliseconds(120))
        let firstRow = try #require(list.folderRow(first.id) as? FolderRowView)
        #expect(firstRow.isDropTarget)
        #expect(firstRow.debugDropFlashes == 2)
        try await Task.sleep(for: .milliseconds(900))
        #expect(Library.shared.folder(first.id)?.isOpen == true)
    }


    /// Numbers show on favorites only: not on pinned cards, pinned rows or tabs.
    @Test func numbersShowOnFavoritesOnly() throws {
        try withLibrary {
            let tree = try makeTree()
            let root = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/root")!, title: "Root", to: tree.space))
            let profile = Library.shared.profileID(ofSpace: tree.space)
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/x1")!, title: "X1", in: profile)
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let manager = TabManager(spaceID: tree.space)
            defer { manager.invalidate() }
            let tab = Tab(url: URL(string: "https://example.com/tab")!, title: "Tab", spaceID: tree.space)
            manager.adopt([tab], in: tree.space)
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.window?.orderFront(nil)
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            controller.numberHints?.show(force: true)
            let favoriteTile = try #require(controller.sidebar.favorites.tile(for: favorite.id) as? FavoriteTile)
            #expect(favoriteTile.number != nil)
            let pinnedTile = try #require(controller.sidebar.pinnedTiles.tile(for: root.id) as? FavoriteTile)
            #expect(pinnedTile.number == nil)
            let pinnedRow = try #require(controller.sidebar.list.row(forBookmark: tree.e.id) as? TabRowView)
            #expect(pinnedRow.number == nil)
            let tabRow = try #require(controller.sidebar.list.row(for: tab) as? TabRowView)
            #expect(tabRow.number == nil)
        }
    }
}

extension SidebarCardDragTests {
    /// A pinned page carried from one window into another's Tabs section lands as a regular tab there, not as a pin.
    @Test func aPinnedPageIntoAnotherWindowsTabsSectionBecomesATab() throws {
        try withLibrary {
            let tree = try makeTree()
            let other = Library.shared.addSpace(name: "Other window").id
            let sourceManager = TabManager(spaceID: tree.space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            _ = targetManager.newTab(url: URL(string: "https://example.com/existing")!, spaceID: other, select: false)
            let source = BrowserWindowController(tabManager: sourceManager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
            let target = BrowserWindowController(tabManager: targetManager, frame: NSRect(x: 950, y: 0, width: 900, height: 700))
            defer { source.window?.close(); target.window?.close() }
            source.window?.orderFront(nil)
            target.window?.orderFront(nil)
            let sourceList = source.sidebar.list
            let targetList = target.sidebar.list
            sourceList.reload(animated: false)
            targetList.reload(animated: false)
            sourceList.layoutSubtreeIfNeeded()
            targetList.layoutSubtreeIfNeeded()

            let row = try #require(sourceList.bookmarkRow(tree.a.id) as? InteractiveView)
            let sourceWindow = try #require(source.window)
            let start = row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil)
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: start, modifierFlags: [],
                                                       timestamp: ProcessInfo.processInfo.systemUptime,
                                                       windowNumber: sourceWindow.windowNumber, context: nil, eventNumber: 0,
                                                       clickCount: 1, pressure: 1))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(row.onDragStart?(down) == true)

            let existing = try #require(targetList.debugRows().first { $0.0.hasPrefix("tab:") }?.1)
            let targetWindow = try #require(target.window)
            let inTabs = NSPoint(x: existing.midX, y: existing.minY - 2)
            let screen = targetWindow.convertPoint(toScreen: NSPoint(x: inTabs.x, y: targetWindow.frame.height - inTabs.y))
            finger.move(to: screen)
            finger.release(at: screen)
            target.sidebar.layoutSubtreeIfNeeded()

            #expect(targetList.debugRows().contains { $0.0 == "tab:A" }, "the pinned page is a regular tab in the other window")
            #expect(!targetList.debugRows().contains { $0.0 == "pin:A" }, "it is not a pin there")
            #expect(Library.shared.bookmark(tree.a.id) == nil, "it left Pinned")
        }
    }
}

extension SidebarCardDragTests {
    /// A pinned tile carried into another window's Tabs section lands as a regular tab there too.
    @Test func aPinnedTileIntoAnotherWindowsTabsSectionBecomesATab() throws {
        try withLibrary {
            let tree = try makeTree()
            let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: tree.space))
            let other = Library.shared.addSpace(name: "Other tiled window").id
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let sourceManager = TabManager(spaceID: tree.space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            _ = targetManager.newTab(url: URL(string: "https://example.com/existing")!, spaceID: other, select: false)
            let source = BrowserWindowController(tabManager: sourceManager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
            let target = BrowserWindowController(tabManager: targetManager, frame: NSRect(x: 950, y: 0, width: 900, height: 700))
            defer { source.window?.close(); target.window?.close() }
            source.window?.orderFront(nil)
            target.window?.orderFront(nil)
            source.reloadPinnedTiles()
            target.reloadPinnedTiles()
            source.sidebar.layoutSubtreeIfNeeded()
            let sourceGrid = source.sidebar.pinnedTiles
            let targetList = target.sidebar.list
            targetList.reload(animated: false)
            targetList.layoutSubtreeIfNeeded()

            let existing = try #require(targetList.debugRows().first { $0.0.hasPrefix("tab:") }?.1)
            let targetWindow = try #require(target.window)
            let inTabs = NSPoint(x: existing.midX, y: existing.minY - 2)
            let screen = targetWindow.convertPoint(toScreen: NSPoint(x: inTabs.x, y: targetWindow.frame.height - inTabs.y))
            _ = sourceGrid.onDragMove?(f, screen)
            _ = sourceGrid.onDrop?(f, screen)
            target.sidebar.layoutSubtreeIfNeeded()

            #expect(targetList.debugRows().contains { $0.0 == "tab:F" }, "the pinned tile is a regular tab in the other window")
            #expect(!targetList.debugRows().contains { $0.0 == "pin:F" }, "it is not a pin there")
            #expect(Library.shared.bookmark(f.id) == nil, "it left Pinned")
        }
    }
}

extension SidebarCardDragTests {
    /// A favorite let go on a tab's right line in another window nests under that tab, where the line showed, not at
    /// the tab's own level.
}

extension SidebarCardDragTests {
    /// With no tab rows in the other window, a pinned tile still goes into the Tabs section, not Pinned.
    @Test func aPinnedTileIntoAnotherWindowsEmptyTabsSectionBecomesATab() throws {
        try withLibrary {
            let tree = try makeTree()
            let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: tree.space))
            let other = Library.shared.addSpace(name: "Other empty tabs").id
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let sourceManager = TabManager(spaceID: tree.space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = BrowserWindowController(tabManager: sourceManager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
            let target = BrowserWindowController(tabManager: targetManager, frame: NSRect(x: 950, y: 0, width: 900, height: 700))
            defer { source.window?.close(); target.window?.close() }
            source.window?.orderFront(nil)
            target.window?.orderFront(nil)
            source.reloadPinnedTiles()
            target.reloadPinnedTiles()
            source.sidebar.layoutSubtreeIfNeeded()
            let sourceGrid = source.sidebar.pinnedTiles
            let targetList = target.sidebar.list
            targetList.reload(animated: false)
            targetList.layoutSubtreeIfNeeded()

            let newTab = try #require(targetList.debugRows().first { $0.0 == "newtab" }?.1)
            let targetWindow = try #require(target.window)
            let inTabs = NSPoint(x: newTab.midX, y: newTab.maxY + 4)
            let screen = targetWindow.convertPoint(toScreen: NSPoint(x: inTabs.x, y: targetWindow.frame.height - inTabs.y))
            _ = sourceGrid.onDragMove?(f, screen)
            #expect(targetList.externalDropTarget?.section == .tabs, "the target resolves the Tabs section")
            _ = sourceGrid.onDrop?(f, screen)
            target.sidebar.layoutSubtreeIfNeeded()

            #expect(targetList.debugRows().contains { $0.0 == "tab:F" }, "the pinned tile is a regular tab there")
            #expect(!targetList.debugRows().contains { $0.0 == "pin:F" }, "it is not a pin there")
        }
    }
}

extension SidebarCardDragTests {
    /// A picked set of pinned rows into another window's Tabs section becomes regular tabs there, not pins.
    @Test func aPickedPinnedSetIntoAnotherWindowsTabsSectionBecomesTabs() throws {
        try withLibrary {
            let tree = try makeTree()
            let other = Library.shared.addSpace(name: "Other picked tabs").id
            let sourceManager = TabManager(spaceID: tree.space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = BrowserWindowController(tabManager: sourceManager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
            let target = BrowserWindowController(tabManager: targetManager, frame: NSRect(x: 950, y: 0, width: 900, height: 700))
            defer { source.window?.close(); target.window?.close() }
            source.window?.orderFront(nil)
            target.window?.orderFront(nil)
            let sourceList = source.sidebar.list
            let targetList = target.sidebar.list
            sourceList.reload(animated: false)
            targetList.reload(animated: false)
            sourceList.layoutSubtreeIfNeeded()
            targetList.layoutSubtreeIfNeeded()

            sourceList.mark(pins: [tree.a.id, tree.b.id])
            #expect(sourceList.marked.count == 2)

            let row = try #require(sourceList.bookmarkRow(tree.a.id) as? InteractiveView)
            let sourceWindow = try #require(source.window)
            let start = row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil)
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: start, modifierFlags: [],
                                                       timestamp: ProcessInfo.processInfo.systemUptime,
                                                       windowNumber: sourceWindow.windowNumber, context: nil, eventNumber: 0,
                                                       clickCount: 1, pressure: 1))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(row.onDragStart?(down) == true)

            // The empty Tabs section: the line under New Tab.
            let newTab = try #require(targetList.debugRows().first { $0.0 == "newtab" }?.1)
            let targetWindow = try #require(target.window)
            let inTabs = NSPoint(x: newTab.midX, y: newTab.maxY + 4)
            let screen = targetWindow.convertPoint(toScreen: NSPoint(x: inTabs.x, y: targetWindow.frame.height - inTabs.y))
            finger.move(to: screen)
            #expect(targetList.externalDropTarget?.section == .tabs, "the target resolves the Tabs section")
            finger.release(at: screen)
            target.sidebar.layoutSubtreeIfNeeded()

            #expect(targetList.debugRows().contains { $0.0 == "tab:A" }, "A is a regular tab there")
            #expect(targetList.debugRows().contains { $0.0 == "tab:B" }, "B is a regular tab there")
            #expect(!targetList.debugRows().contains { $0.0.hasPrefix("pin:") }, "nothing is pinned there")
            #expect(Library.shared.bookmark(tree.a.id) == nil && Library.shared.bookmark(tree.b.id) == nil, "both left Pinned")
        }
    }
}

extension SidebarCardDragTests {
    /// A pinned page from another window over the gap below a shut folder slides right inside it, as a drag in one
    /// window does. Before, the cross-window hover had no pick-up point and only offered the row's level.
    @Test func aPinnedPageFromAnotherWindowBelowAShutFolderSetsIn() throws {
        try withLibrary {
            let tree = try makeTree()
            Library.shared.setFolderOpen(tree.docs.id, false)
            let other = Library.shared.addSpace(name: "Other carrying page").id
            let carried = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/carried")!,
                                                                  title: "Carried", to: other))
            let manager = TabManager(spaceID: tree.space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.window?.orderFront(nil)
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let frames = rows(list)
            let docs = try #require(frames["folder:Docs"])
            let window = try #require(controller.window)
            let inside = screenPoint(NSPoint(x: SidebarListView.indent(depth: 2) + 2, y: docs.maxY - 1), in: window)
            let drop = try #require(list.externalHover(at: inside, allowsPinned: true, carrying: .bookmark(carried.id)))
            #expect(drop.folder == tree.docs.id, "sliding right goes inside the shut Docs")
            guard case .gap(_, _, let depth) = drop.place else {
                Issue.record("a gap, not \(drop.place)")
                return
            }
            #expect(depth == 2)
            let line = try #require(list.debugInsertionLineInWindow())
            #expect(abs(line.minX - (docs.minX + SidebarListView.folderIndent)) <= 1, "the short line is one step in")
        }
    }
}


extension SidebarCardDragTests {
    /// Two windows side by side, far enough apart that a point over one is not over the other.
    private func crossWindow(_ manager: TabManager, at x: CGFloat) -> BrowserWindowController {
        let frame = NSRect(x: x, y: 0, width: 700, height: 700)
        let controller = BrowserWindowController(tabManager: manager, frame: frame)
        controller.window?.setFrame(frame, display: false)
        controller.window?.orderFront(nil)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
        return controller
    }

    private func middleOf(_ view: NSView, in window: NSWindow) -> NSPoint {
        window.convertPoint(toScreen: view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil))
    }

    private func profileSheets(_ controller: BrowserWindowController) -> [ConfirmSheet] {
        controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
    }

    private func tabRowName(_ list: SidebarListView) -> String? {
        rows(list).keys.first { $0.hasPrefix("tab:") }
    }

    /// A favorite card dragged to another profile's Favorites becomes that profile's favorite, where the card was.
    @Test func aFavoriteCardMovesToAnotherWindowsFavorites() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Other favorites")
            let other = Library.shared.addSpace(name: "Other favorites space", profile: profile.id).id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/fav")!, title: "Fav",
                                                      in: Library.shared.profileID(ofSpace: personal))
            let targetFav = Library.shared.addFavorite(url: URL(string: "https://example.com/target")!, title: "Target", in: profile.id)
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            let tile = try #require(target.sidebar.favorites.tile(for: targetFav.id))
            let point = middleOf(tile, in: try #require(target.window))
            _ = source.sidebar.favorites.onDragMove?(favorite, point)
            #expect(target.sidebar.favorites.isDropTarget, "the target grid takes the card")
            _ = source.sidebar.favorites.onDrop?(favorite, point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            #expect(Library.shared.favorites(in: profile.id).contains { $0.id == favorite.id }, "the favorite is the other profile's now")
            #expect(target.sidebar.favorites.tileIDs.contains(favorite.id), "its card is in the other grid")
        }
    }

    /// A tab that crosses another window's empty favorite slot and is let go among its tabs leaves no placeholder.
    @Test func aTabDroppedInAnotherWindowsTabsLeavesNoFavoritePlaceholder() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Other empty favorites").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            _ = try #require(sourceManager.newTab(url: URL(string: "https://example.com/one")!, spaceID: personal, select: false))
            let existing = try #require(targetManager.newTab(url: URL(string: "https://example.com/existing")!, spaceID: other, select: false))
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let favorites = target.sidebar.favorites
            favorites.layoutSubtreeIfNeeded()
            let slot = middleOf(favorites, in: try #require(target.window))
            let targetRow = try #require(target.sidebar.list.tabRow(existing.id))
            let tabs = middleOf(targetRow, in: try #require(target.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            let name = try #require(tabRowName(source.sidebar.list))
            #expect(source.sidebar.list.debugBeginDrag(name))
            finger.move(to: slot)
            #expect(favorites.hasReservedSlot, "the empty slot opened under the tab")
            finger.release(at: tabs)
            #expect(!favorites.hasReservedSlot, "the placeholder went with the drop")
            #expect(!favorites.isDropTarget, "the grid is not left lit")
        }
    }

    /// A pinned tile to another profile's pinned tiles asks the profile question once.
    @Test func aPinnedTileAcrossProfilesAsksOneProfileQuestion() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Tile other")
            let other = Library.shared.addSpace(name: "Tile other space", profile: profile.id).id
            let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: personal))
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g")!, title: "G", to: other))
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            source.reloadPinnedTiles()
            target.reloadPinnedTiles()
            source.sidebar.layoutSubtreeIfNeeded()
            target.sidebar.layoutSubtreeIfNeeded()
            let tile = try #require(target.sidebar.pinnedTiles.tile(for: g.id))
            let frame = tile.convert(tile.bounds, to: nil)
            // The tile's leading edge is the gap before it, not its middle: this is a move, not a split.
            let point = try #require(target.window).convertPoint(toScreen: NSPoint(x: frame.minX + 2, y: frame.midY))
            _ = source.sidebar.pinnedTiles.onDragMove?(f, point)
            #expect(target.sidebar.pinnedTiles.isDropTarget, "the target tiles take it")
            _ = source.sidebar.pinnedTiles.onDrop?(f, point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            #expect(profileSheets(target).allSatisfy { $0 === shown.first }, "no second question")
            #expect(Library.shared.spaceID(ofBookmark: f.id) == other, "F moved to the other space")
        }
    }

    /// A favourite card from this window onto a pinned tile offers the split and lands it as one, one undo.
    @Test func aFavoriteCardOntoASinglePinnedTileMakesASplitInItsOwnWindow() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/fav-tile")!, title: "Fav", in: profile)
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g-tile")!, title: "G", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let tile = try #require(controller.sidebar.pinnedTiles.tile(for: g.id))
            let point = middleOf(tile, in: try #require(controller.window))
            let grid = controller.sidebar.favorites
            _ = grid.onDragMove?(favorite, point)
            #expect(controller.sidebar.pinnedTiles.splitTarget?.id == g.id, "the tile offers the split")
            _ = grid.onDrop?(favorite, point)
            #expect(Library.shared.pinnedSplit(containing: g.id)?.ids.contains(favorite.id) == true,
                    "the favorite landed in the split")
            #expect(!Library.shared.isFavorite(favorite.id), "it was pinned into the space")
            controller.sidebarUndo.undo()
            #expect(Library.shared.isFavorite(favorite.id), "one undo puts the favorite back")
            #expect(Library.shared.pinnedSplit(containing: g.id)?.ids.contains(favorite.id) != true)
        }
    }

    /// A regular tab onto another window's pinned tile makes the split its ring offered.
    @Test func aTabOntoAnotherWindowsPinnedTileMakesASplit() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Split tile other")
            let other = Library.shared.addSpace(name: "Split tile other space", profile: profile.id).id
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g")!, title: "G", to: other))
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let tab = try #require(sourceManager.newTab(url: URL(string: "https://example.com/one")!, spaceID: personal, select: false))
            _ = Library.shared.addFavorite(url: URL(string: "https://example.com/fav")!, title: "Fav", in: profile.id)
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.reloadPinnedTiles()
            target.sidebar.layoutSubtreeIfNeeded()
            let tile = try #require(target.sidebar.pinnedTiles.tile(for: g.id))
            let point = middleOf(tile, in: try #require(target.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            let name = try #require(tabRowName(source.sidebar.list))
            #expect(source.sidebar.list.debugBeginDrag(name))
            finger.move(to: point)
            #expect(target.sidebar.pinnedTiles.splitTarget != nil, "the tile offers the split")
            finger.release(at: point)
            #expect(source.sidebar.list.marked.isEmpty, "the moved rows let their marks go")
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            let bookmarkID = try #require(tab.bookmarkID)
            #expect(Library.shared.pinnedSplit(containing: g.id)?.ids.contains(bookmarkID) == true,
                    "the tab landed in the split")
        }
    }

    /// A pinned row inside a folder, let go on another window's pinned tile, moves there and splits with it.
    @Test func aPinnedRowOntoAnotherWindowsPinnedTileMovesAndSplits() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Folder row other")
            let other = Library.shared.addSpace(name: "Folder row other space", profile: profile.id).id
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/a")!, title: "A", to: personal))
            _ = try #require(Library.shared.addFolder(named: "Work", with: [a.id], in: personal))
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g")!, title: "G", to: other))
            _ = Library.shared.addFavorite(url: URL(string: "https://example.com/fav")!, title: "Fav", in: profile.id)
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.reloadPinnedTiles()
            target.sidebar.layoutSubtreeIfNeeded()
            let tile = try #require(target.sidebar.pinnedTiles.tile(for: g.id))
            let point = middleOf(tile, in: try #require(target.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(source.sidebar.list.debugBeginDrag("pin:A"))
            finger.move(to: point)
            #expect(target.sidebar.pinnedTiles.splitTarget != nil, "the tile offers the split")
            finger.release(at: point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            #expect(Library.shared.spaceID(ofBookmark: a.id) == other, "A moved to the other space")
            #expect(Library.shared.pinnedSplit(containing: g.id)?.ids.contains(a.id) == true, "A landed in the split")
        }
    }

    /// A favorite card onto a single pinned tile offers the split and lands it as one.
    @Test func aFavoriteOntoASinglePinnedTileMakesASplit() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Fav tile other")
            let other = Library.shared.addSpace(name: "Fav tile other space", profile: profile.id).id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/fav")!, title: "Fav",
                                                      in: Library.shared.profileID(ofSpace: personal))
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g")!, title: "G", to: other))
            _ = Library.shared.addFavorite(url: URL(string: "https://example.com/target")!, title: "Target", in: profile.id)
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            target.reloadPinnedTiles()
            target.sidebar.layoutSubtreeIfNeeded()
            let tile = try #require(target.sidebar.pinnedTiles.tile(for: g.id))
            let point = middleOf(tile, in: try #require(target.window))
            _ = source.sidebar.favorites.onDragMove?(favorite, point)
            #expect(target.sidebar.pinnedTiles.splitTarget != nil, "the tile offers the split")
            _ = source.sidebar.favorites.onDrop?(favorite, point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            #expect(Library.shared.pinnedSplit(containing: g.id)?.ids.contains(favorite.id) == true,
                    "the favorite landed in the split")
            #expect(!Library.shared.isFavorite(favorite.id), "the favorite was pinned into the space")
        }
    }
}

extension SidebarCardDragTests {
    /// A selected tab from the right window, dropped on the left window's Favorites. It becomes a favorite there.
    @Test func aTabFromTheRightWindowBecomesAFavoriteOnTheLeft() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Right to left favorite")
            let other = Library.shared.addSpace(name: "Right to left source", profile: profile.id).id
            let targetProfile = Library.shared.profileID(ofSpace: personal)
            _ = Library.shared.addFavorite(url: URL(string: "https://example.com/target")!, title: "Target", in: targetProfile)
            let targetManager = TabManager(spaceID: personal)
            let sourceManager = TabManager(spaceID: other)
            defer { targetManager.invalidate(); sourceManager.invalidate() }
            let tab = try #require(sourceManager.newTab(url: URL(string: "https://example.com/x1")!,
                                                        spaceID: other, select: true))
            let target = crossWindow(targetManager, at: 0)
            let source = crossWindow(sourceManager, at: 720)
            defer { target.window?.close(); source.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.sidebar.layoutSubtreeIfNeeded()
            let favoriteTile = try #require(target.sidebar.favorites.tileIDs.first.flatMap { target.sidebar.favorites.tile(for: $0) })
            let targetPoint = middleOf(favoriteTile, in: try #require(target.window))
            let point = try #require(source.window).convertPoint(fromScreen: targetPoint)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            let name = try #require(tabRowName(source.sidebar.list))
            #expect(source.sidebar.list.debugBeginDrag(name))
            finger.move(to: point)
            #expect(target.sidebar.favorites.isDropTarget, "the favorites grid takes the tab")
            finger.release(at: point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            #expect(tab.bookmarkID.flatMap(Library.shared.isFavorite) == true, "the tab is a favorite")
            #expect(Library.shared.favorites(in: targetProfile).contains { $0.id == tab.bookmarkID })
            #expect(!targetManager.tabs(in: personal).contains { $0 === tab }, "not a regular tab")
        }
    }

    /// A selected tab from the right window, dropped on the left window's pinned tile. It becomes a tile there.
    @Test func aTabFromTheRightWindowBecomesATileOnTheLeft() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Right to left tile")
            let other = Library.shared.addSpace(name: "Right to left tile source", profile: profile.id).id
            let targetProfile = Library.shared.profileID(ofSpace: personal)
            _ = Library.shared.addFavorite(url: URL(string: "https://example.com/fav")!, title: "Fav", in: targetProfile)
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g")!, title: "G", to: personal))
            let targetManager = TabManager(spaceID: personal)
            let sourceManager = TabManager(spaceID: other)
            defer { targetManager.invalidate(); sourceManager.invalidate() }
            let tab = try #require(sourceManager.newTab(url: URL(string: "https://example.com/x1")!,
                                                        spaceID: other, select: true))
            let target = crossWindow(targetManager, at: 0)
            let source = crossWindow(sourceManager, at: 720)
            defer { target.window?.close(); source.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.reloadPinnedTiles()
            target.sidebar.layoutSubtreeIfNeeded()
            let tile = try #require(target.sidebar.pinnedTiles.tile(for: g.id))
            let targetPoint = middleOf(tile, in: try #require(target.window))
            let point = try #require(source.window).convertPoint(fromScreen: targetPoint)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            let name = try #require(tabRowName(source.sidebar.list))
            #expect(source.sidebar.list.debugBeginDrag(name))
            finger.move(to: point)
            #expect(target.sidebar.pinnedTiles.isDropTarget, "the pinned tiles take the tab")
            finger.release(at: point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            let bookmarkID = try #require(tab.bookmarkID)
            #expect(Library.shared.spaceID(ofBookmark: bookmarkID) == personal, "the tab is pinned in the target space")
            #expect(target.sidebar.pinnedTiles.tileIDs.contains(bookmarkID), "it is a tile there")
            #expect(!targetManager.tabs(in: personal).contains { $0 === tab }, "not a regular tab")
        }
    }
}

extension SidebarCardDragTests {
    /// A local file tab from the right window, dropped on the left window's Favorites. A local page is a page too.
    @Test func aFileTabFromTheRightWindowBecomesAFavoriteOnTheLeft() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Right to left file favorite")
            let other = Library.shared.addSpace(name: "Right to left file source", profile: profile.id).id
            let targetProfile = Library.shared.profileID(ofSpace: personal)
            _ = Library.shared.addFavorite(url: URL(string: "https://example.com/target")!, title: "Target", in: targetProfile)
            let page = FileManager.default.temporaryDirectory.appendingPathComponent("zz-right-left-x1.html")
            try "<!doctype html><html><head><title>X1</title></head><body>X1</body></html>".write(to: page, atomically: true, encoding: .utf8)
            defer { try? FileManager.default.removeItem(at: page) }
            let targetManager = TabManager(spaceID: personal)
            let sourceManager = TabManager(spaceID: other)
            defer { targetManager.invalidate(); sourceManager.invalidate() }
            let tab = try #require(sourceManager.newTab(url: page, spaceID: other, select: true))
            #expect(tab.url?.isFileURL == true)
            let target = crossWindow(targetManager, at: 0)
            let source = crossWindow(sourceManager, at: 720)
            defer { target.window?.close(); source.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.sidebar.layoutSubtreeIfNeeded()
            let favoriteTile = try #require(target.sidebar.favorites.tileIDs.first.flatMap { target.sidebar.favorites.tile(for: $0) })
            let targetPoint = middleOf(favoriteTile, in: try #require(target.window))
            let point = try #require(source.window).convertPoint(fromScreen: targetPoint)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            let name = try #require(tabRowName(source.sidebar.list))
            #expect(source.sidebar.list.debugBeginDrag(name))
            finger.move(to: point)
            #expect(target.sidebar.favorites.isDropTarget, "the favorites grid takes the tab")
            finger.release(at: point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            #expect(tab.bookmarkID.flatMap(Library.shared.isFavorite) == true, "the file tab is a favorite")
            #expect(!targetManager.tabs(in: personal).contains { $0 === tab }, "not a regular tab")
        }
    }
}

extension SidebarCardDragTests {
    /// A panel in front of the target, as the drag's carried copy is, must not hide the window behind it.
    @Test func aPanelBeforeTheTargetDoesNotHideIt() throws {
        let space = Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = crossWindow(manager, at: 0)
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        controller.sidebar.layoutSubtreeIfNeeded()
        let window = try #require(controller.window)
        let screen = window.convertPoint(toScreen: controller.sidebar.list.convert(NSPoint(x: 60, y: 60), to: nil))
        let panel = NSPanel(contentRect: NSRect(x: screen.x - 20, y: screen.y - 20, width: 40, height: 40),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .red
        panel.contentView = NSView()
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.orderFront(nil)
        defer { panel.orderOut(nil) }
        #expect(SidebarListView.list(at: screen, in: [panel, window])?.0 === controller)
    }
}

extension SidebarCardDragTests {
    /// The target's shape in the report: a folder at the top and tiles beside it. The source page is filed in another
    /// window's folder.
    private struct TileTarget {
        let space: UUID
        let a: Bookmark, b: Bookmark, f: Bookmark, g: Bookmark
        let work: BookmarkFolder
    }

    private func makeTileTarget() throws -> TileTarget {
        let space = Library.shared.spaces[0].id
        func page(_ title: String) throws -> Bookmark {
            try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/tiles/\(title)")!, title: title, to: space))
        }
        let a = try page("A"), b = try page("B"), f = try page("F"), g = try page("G")
        let work = try #require(Library.shared.addFolder(named: "Work", with: [a.id, b.id], in: space))
        return TileTarget(space: space, a: a, b: b, f: f, g: g, work: work)
    }

    private func makeAwayPage(in space: UUID, _ title: String) throws -> Bookmark {
        try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/away/\(title)")!, title: title, to: space))
    }

    /// The point at the leading edge of a tile, in screen points.
    private func leadingEdge(of tile: NSView, in window: NSWindow) -> NSPoint {
        window.convertPoint(toScreen: tile.convert(NSPoint(x: 2, y: tile.bounds.midY), to: nil))
    }

    /// The point at the lower right of a tile's row, after it, in screen points.
    private func lowerEdge(of tile: NSView, in window: NSWindow) -> NSPoint {
        window.convertPoint(toScreen: tile.convert(NSPoint(x: tile.bounds.maxX - 2, y: tile.bounds.maxY - 1), to: nil))
    }

    /// P1 from Other's Away folder, dropped at the gap before the second tile: it must become a tile at that slot.
    @Test func aPinnedPageFromAFolderLandsAtTheTileSlot() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let target = try makeTileTarget()
            let other = Library.shared.addSpace(name: "Other away").id
            let p1 = try makeAwayPage(in: other, "P1"), p2 = try makeAwayPage(in: other, "P2")
            _ = try #require(Library.shared.addFolder(named: "Away", with: [p1.id, p2.id], in: other))
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: target.space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let targetWindow = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); targetWindow.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            targetWindow.reloadPinnedTiles()
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            let grid = targetWindow.sidebar.pinnedTiles
            let second = try #require(grid.tile(for: target.g.id))
            let point = leadingEdge(of: second, in: try #require(targetWindow.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(source.sidebar.list.debugBeginDrag("pin:P1"))
            finger.move(to: point)
            #expect(grid.isDropTarget, "the tile row takes the point at the gap")
            #expect(grid.dropIndex == 1)
            finger.release(at: point)
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            #expect(Library.shared.spaceID(ofBookmark: p1.id) == target.space, "P1 moved to the target space")
            #expect(Library.shared.folderID(containing: p1.id) == nil, "P1 is in no folder")
            #expect(grid.tileIDs == [target.f.id, p1.id, target.g.id], "P1 is the tile at the gap, got \(grid.tileIDs)")
            #expect(Library.shared.folder(target.work.id)?.bookmarkIDs == [target.a.id, target.b.id], "Work keeps its pages")
        }
    }

    /// P2 dropped at the lower edge of the last tile still lands at the end of the tile row.
    @Test func aPinnedPageDroppedAtTheBottomOfTheTileRowStaysATile() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let target = try makeTileTarget()
            let other = Library.shared.addSpace(name: "Other bottom").id
            let p2 = try makeAwayPage(in: other, "P2")
            _ = try #require(Library.shared.addFolder(named: "Away", with: [p2.id], in: other))
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: target.space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let targetWindow = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); targetWindow.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            targetWindow.reloadPinnedTiles()
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            let grid = targetWindow.sidebar.pinnedTiles
            let last = try #require(grid.tile(for: target.g.id))
            let point = lowerEdge(of: last, in: try #require(targetWindow.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(source.sidebar.list.debugBeginDrag("pin:P2"))
            finger.move(to: point)
            #expect(grid.isDropTarget)
            #expect(grid.dropIndex == 2)
            finger.release(at: point)
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            #expect(Library.shared.spaceID(ofBookmark: p2.id) == target.space)
            #expect(Library.shared.folderID(containing: p2.id) == nil)
            #expect(grid.tileIDs == [target.f.id, target.g.id, p2.id], "P2 stays a tile at the end, got \(grid.tileIDs)")
        }
    }

    /// P3 dropped just below the tiles and above the space name still lands at the end of the tile row.
    @Test func aPinnedPageDroppedInTheGapBelowTheTilesStaysATile() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let target = try makeTileTarget()
            let other = Library.shared.addSpace(name: "Other below").id
            let p3 = try makeAwayPage(in: other, "P3")
            _ = try #require(Library.shared.addFolder(named: "Away", with: [p3.id], in: other))
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: target.space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let targetWindow = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); targetWindow.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            targetWindow.reloadPinnedTiles()
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            let grid = targetWindow.sidebar.pinnedTiles
            let window = try #require(targetWindow.window)
            let gridFrame = grid.convert(grid.bounds, to: nil)
            // Below the grid's old band by a few points, and still above the space's name.
            let lastTile = try #require(grid.tile(for: target.g.id))
            let x = lastTile.convert(NSPoint(x: lastTile.bounds.maxX - 2, y: 0), to: nil).x
            let point = window.convertPoint(toScreen: NSPoint(x: x, y: gridFrame.minY - 10))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(source.sidebar.list.debugBeginDrag("pin:P3"))
            finger.move(to: point)
            #expect(grid.isDropTarget, "the band reaches below the last tile")
            #expect(grid.dropIndex == 2)
            finger.release(at: point)
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            #expect(Library.shared.spaceID(ofBookmark: p3.id) == target.space)
            #expect(Library.shared.folderID(containing: p3.id) == nil, "P3 is in no folder")
            #expect(grid.tileIDs == [target.f.id, target.g.id, p3.id], "P3 stays a tile at the end, got \(grid.tileIDs)")
        }
    }
}

extension SidebarCardDragTests {
    /// A screen point below the tiles' last row, in the gap above the space's name.
    private func pointBelowTiles(_ controller: BrowserWindowController, after lastID: UUID) throws -> NSPoint {
        let grid = controller.sidebar.pinnedTiles
        let gridFrame = grid.convert(grid.bounds, to: nil)
        let name = try #require(controller.sidebar.list.headerView)
        let nameTop = name.convert(name.bounds, to: nil).maxY
        let last = try #require(grid.tile(for: lastID))
        let x = last.convert(NSPoint(x: last.bounds.maxX - 2, y: 0), to: nil).x
        return try #require(controller.window).convertPoint(toScreen: NSPoint(x: x, y: (gridFrame.minY + nameTop) / 2))
    }

    /// A regular tab dropped at the tile row's end becomes a top-level tile there, not a row in a folder.
    @Test func aTabAtATileSlotLandsAtTheTopLevel() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let target = try makeTileTarget()
            let other = Library.shared.addSpace(name: "Other tab to tiles").id
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: target.space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let tab = sourceManager.newTab(url: URL(string: "https://example.com/tab-to-tiles")!,
                                           spaceID: other, select: false)
            let source = crossWindow(sourceManager, at: 0)
            let targetWindow = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); targetWindow.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            targetWindow.reloadPinnedTiles()
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            let grid = targetWindow.sidebar.pinnedTiles
            let point = try pointBelowTiles(targetWindow, after: target.g.id)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            let name = try #require(tabRowName(source.sidebar.list))
            #expect(source.sidebar.list.debugBeginDrag(name))
            finger.move(to: point)
            #expect(grid.isDropTarget, "the tile row takes the tab")
            finger.release(at: point)
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            let bookmarkID = try #require(tab.bookmarkID)
            #expect(Library.shared.spaceID(ofBookmark: bookmarkID) == target.space)
            #expect(Library.shared.folderID(containing: bookmarkID) == nil, "the tab is in no folder")
            #expect(grid.tileIDs == [target.f.id, target.g.id, bookmarkID], "the tab is a tile at the end, got \(grid.tileIDs)")
            #expect(Library.shared.folder(target.work.id)?.bookmarkIDs == [target.a.id, target.b.id], "Work keeps its pages")
        }
    }

    /// A favorite dropped at the tile row's end becomes a top-level tile there and leaves Favorites.
    @Test func aFavoriteAtATileSlotLandsAtTheTopLevel() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let target = try makeTileTarget()
            let profile = Library.shared.profileID(ofSpace: target.space)
            let other = Library.shared.addSpace(name: "Other favorite to tiles").id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/favorite-to-tiles")!,
                                                      title: "Fav", in: profile)
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: target.space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let targetWindow = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); targetWindow.window?.close() }
            targetWindow.reloadPinnedTiles()
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            let grid = targetWindow.sidebar.pinnedTiles
            let point = try pointBelowTiles(targetWindow, after: target.g.id)
            _ = source.sidebar.favorites.onDragMove?(favorite, point)
            #expect(grid.isDropTarget, "the tile row takes the favorite")
            _ = source.sidebar.favorites.onDrop?(favorite, point)
            targetWindow.sidebar.layoutSubtreeIfNeeded()
            #expect(!Library.shared.isFavorite(favorite.id), "the favorite left Favorites")
            #expect(Library.shared.spaceID(ofBookmark: favorite.id) == target.space)
            #expect(Library.shared.folderID(containing: favorite.id) == nil, "the favorite is in no folder")
            #expect(grid.tileIDs == [target.f.id, target.g.id, favorite.id], "the favorite is a tile at the end, got \(grid.tileIDs)")
            #expect(Library.shared.folder(target.work.id)?.bookmarkIDs == [target.a.id, target.b.id], "Work keeps its pages")
        }
    }

    /// The slot after the last tile is the end of the tile row, not the end of every pinned page.
    @Test func aTileSlotAfterTheLastTileIsTheTileRowEnd() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            // The folder's pages come after the tiles in the page order.
            let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/end/F")!, title: "F", to: space))
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/end/G")!, title: "G", to: space))
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/end/A")!, title: "A", to: space))
            let b = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/end/B")!, title: "B", to: space))
            let work = try #require(Library.shared.addFolder(named: "Work", with: [a.id, b.id], in: space))
            let other = Library.shared.addSpace(name: "Other tile end").id
            let x = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/end/X")!, title: "X", to: other))
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            target.reloadPinnedTiles()
            target.sidebar.layoutSubtreeIfNeeded()
            let grid = target.sidebar.pinnedTiles
            let screen = try pointBelowTiles(target, after: g.id)
            let local = try #require(target.window).convertPoint(fromScreen: screen)
            #expect(target.dragOverPinnedTiles(at: local, carrying: nil))
            #expect(grid.dropIndex == 2)
            _ = target.takePinned(x.id, from: source, at: screen)
            target.sidebar.layoutSubtreeIfNeeded()
            #expect(Library.shared.spaceID(ofBookmark: x.id) == space)
            #expect(Library.shared.folderID(containing: x.id) == nil)
            #expect(grid.tileIDs == [f.id, g.id, x.id], "the page is the last tile, got \(grid.tileIDs)")
            // End of the tile row, before the folder's pages, not the end of every pinned page.
            #expect(Library.shared.bookmarks(in: space).map(\.id) == [f.id, g.id, x.id, a.id, b.id])
            #expect(Library.shared.folder(work.id)?.bookmarkIDs == [a.id, b.id])
        }
    }

    /// The band belongs to the whole visual tile row, and stops at the space's name.
    @Test func theTileBandReachesTheSpaceName() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let target = try makeTileTarget()
            let manager = TabManager(spaceID: target.space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.pinnedTiles
            let gridFrame = grid.convert(grid.bounds, to: nil)
            let name = try #require(controller.sidebar.list.headerView)
            let nameFrame = name.convert(name.bounds, to: nil)
            #expect(nameFrame.maxY < gridFrame.minY, "there is a gap between the tiles and the name")
            #expect(controller.dragOverPinnedTiles(at: NSPoint(x: gridFrame.midX,
                                                               y: (gridFrame.minY + nameFrame.maxY) / 2),
                                                   carrying: nil),
                    "the gap below the tiles is the tile row")
            #expect(!controller.dragOverPinnedTiles(at: NSPoint(x: nameFrame.midX, y: nameFrame.midY), carrying: nil),
                    "the name strip is not the tile row")
            #expect(!grid.isDropTarget)
        }
    }

    /// The space's name is still the top of Pinned, not a tile.
    @Test func theSpaceNameStillTakesADropAtTheTopOfPinned() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let target = try makeTileTarget()
            let other = Library.shared.addSpace(name: "Other name strip").id
            let carried = try makeAwayPage(in: other, "Carried")
            let manager = TabManager(spaceID: target.space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.layoutSubtreeIfNeeded()
            let name = try #require(controller.sidebar.list.headerView)
            let nameFrame = name.convert(name.bounds, to: nil)
            let screen = try #require(controller.window).convertPoint(toScreen: NSPoint(x: nameFrame.midX, y: nameFrame.midY))
            let drop = try #require(controller.sidebar.list.externalHover(at: screen, allowsPinned: true,
                                                                          carrying: .bookmark(carried.id)))
            #expect(drop.section == .bookmarks)
            #expect(drop.folder == nil)
            #expect(drop.index == 0, "the name is the top of Pinned")
        }
    }
}


extension SidebarCardDragTests {
    /// A pinned page inside a folder, from another window's profile, dropped on the middle of the second tile in the
    /// target's tile row, makes a split there.
    @Test func aPinnedRowFromAFolderSplitsAnotherWindowsSecondTile() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/split/a")!, title: "A", to: personal))
            let b = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/split/b")!, title: "B", to: personal))
            _ = try #require(Library.shared.addFolder(named: "Docs", with: [a.id, b.id], in: personal))
            let profile = Library.shared.addProfile(name: "Split second tile")
            let other = Library.shared.addSpace(name: "Split second tile space", profile: profile.id).id
            _ = Library.shared.addFavorite(url: URL(string: "https://example.com/split/fav")!, title: "Fav", in: profile.id)
            let live = try (1...10).map { n in
                try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/split/live/\(n)")!,
                                                         title: "Live \(n)", to: other))
            }
            _ = try #require(Library.shared.addFolder(named: "Daring Fireball", with: live.map(\.id), in: other))
            let q1 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/split/q1")!, title: "Q1", to: other))
            let q2 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/split/q2")!, title: "Q2", to: other))
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.reloadPinnedTiles()
            target.sidebar.layoutSubtreeIfNeeded()
            #expect(target.sidebar.pinnedTiles.tileIDs.count == 2)
            let tile = try #require(target.sidebar.pinnedTiles.tile(for: q2.id))
            let point = middleOf(tile, in: try #require(target.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(source.sidebar.list.debugBeginDrag("pin:B"))
            // The pointer passes over the target's pinned rows before it reaches the tiles, so the grid keeps a
            // stale gap slot. The split must still name the tile under the pointer.
            let liveRow = try #require(target.sidebar.list.bookmarkRow(live[0].id))
            finger.move(to: middleOf(liveRow, in: try #require(target.window)))
            finger.move(to: point)
            #expect(target.sidebar.pinnedTiles.splitTarget?.id == q2.id, "the second tile offers the split")
            finger.release(at: point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            #expect(Library.shared.spaceID(ofBookmark: b.id) == other, "B moved to the other space")
            #expect(Library.shared.pinnedSplit(containing: q2.id)?.ids.contains(b.id) == true,
                    "B joined the second tile's split")
            #expect(target.sidebar.pinnedTiles.tileIDs.count == 2, "the split stays one tile at Q2")
            #expect(target.sidebar.pinnedTiles.tileIDs.contains(q1.id))
            #expect(target.sidebar.pinnedTiles.tileIDs.contains { $0 == q2.id || $0 == b.id },
                    "the split's tile is at Q2's place")
        }
    }
}


extension SidebarCardDragTests {
    /// Three picked pinned pages dragged to another profile's Favorites become three favorites, not one.
    @Test func aPickedPinnedSetMakesEveryFavoriteInAnotherWindow() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/picked/a")!, title: "A", to: personal))
            let b = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/picked/b")!, title: "B", to: personal))
            let c = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/picked/c")!, title: "C", to: personal))
            let profile = Library.shared.addProfile(name: "Picked favorites")
            let other = Library.shared.addSpace(name: "Picked favorites space", profile: profile.id).id
            let targetFav = Library.shared.addFavorite(url: URL(string: "https://example.com/picked/target")!,
                                                       title: "Target", in: profile.id)
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.sidebar.favorites.layoutSubtreeIfNeeded()
            source.sidebar.list.mark(pins: [a.id, b.id, c.id])
            #expect(source.sidebar.list.marked.count == 3)
            let tile = try #require(target.sidebar.favorites.tile(for: targetFav.id))
            let point = leadingEdge(of: tile, in: try #require(target.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(source.sidebar.list.debugBeginDrag("pin:A"))
            finger.move(to: point)
            #expect(target.sidebar.favorites.isDropTarget, "the target favorites take the set")
            finger.release(at: point)
            let shown = profileSheets(target)
            #expect(shown.count == 1, "one profile question, got \(shown.count)")
            shown.first?.debugConfirm()
            let favorites = Library.shared.favorites(in: profile.id).map(\.id)
            #expect(favorites.contains(a.id))
            #expect(favorites.contains(b.id))
            #expect(favorites.contains(c.id))
            #expect(target.sidebar.favorites.tileIDs.contains(a.id))
            #expect(target.sidebar.favorites.tileIDs.contains(b.id))
            #expect(target.sidebar.favorites.tileIDs.contains(c.id))
        }
    }
}


extension SidebarCardDragTests {
    /// A tab with tabs nested under it moves to another window with the whole hierarchy, not alone.
    @Test func aNestedTabMovesWithItsWholeHierarchyToAnotherWindow() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Nested target").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            // New tabs go in at the top, so make them in reverse: the list ends K, N1, N2, then Keep. Keep holds
            // the source window open, so undo comes back to the same list.
            let keep = sourceManager.newTab(url: URL(string: "https://keep.example/")!, spaceID: personal, select: false)
            _ = keep
            let n2 = sourceManager.newTab(url: URL(string: "https://n2.example/")!, spaceID: personal, select: false)
            let n1 = sourceManager.newTab(url: URL(string: "https://n1.example/")!, spaceID: personal, select: false)
            let k = sourceManager.newTab(url: URL(string: "https://k.example/")!, spaceID: personal, select: false)
            n1.parentID = k.id
            n2.parentID = n1.id
            sourceManager.structureChanged()
            #expect(sourceManager.nestedTabs(under: k).count == 2)
            let existing = targetManager.newTab(url: URL(string: "https://example.com/nest/target")!, spaceID: other, select: false)
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let row = try #require(target.sidebar.list.tabRow(existing.id))
            let point = middleOf(row, in: try #require(target.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(source.sidebar.list.debugBeginDrag(k.displayTitle))
            finger.move(to: point)
            finger.release(at: point)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let moved = targetManager.tabs(in: other)
            #expect(moved.contains { $0 === k })
            #expect(moved.contains { $0 === n1 })
            #expect(moved.contains { $0 === n2 })
            #expect(targetManager.tab(with: n1.id)?.parentID == k.id, "N1 stays under K")
            #expect(targetManager.tab(with: n2.id)?.parentID == n1.id, "N2 stays under N1")
            #expect(!sourceManager.tabs(in: personal).contains { $0 === k })
            #expect(target.sidebarUndo.canUndo)
            target.sidebarUndo.undo()
            // The source window is still open, so the run comes back to it.
            #expect(sourceManager.tab(with: k.id) === k)
            #expect(sourceManager.tab(with: n1.id)?.parentID == k.id, "undo puts N1 back under K")
            #expect(sourceManager.tab(with: n2.id)?.parentID == n1.id, "undo puts N2 back under N1")
        }
    }
}


extension SidebarCardDragTests {
    /// Two parents with every child picked move to another window with both hierarchies intact.
    @Test func pickedNestedTabsMoveWithEveryHierarchy() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Picked nested target").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            _ = sourceManager.newTab(url: URL(string: "https://keep.example/")!, spaceID: personal, select: false)
            let n4 = sourceManager.newTab(url: URL(string: "https://n4.example/")!, spaceID: personal, select: false)
            let n3 = sourceManager.newTab(url: URL(string: "https://n3.example/")!, spaceID: personal, select: false)
            let l = sourceManager.newTab(url: URL(string: "https://l.example/")!, spaceID: personal, select: false)
            let n2 = sourceManager.newTab(url: URL(string: "https://n2.example/")!, spaceID: personal, select: false)
            let n1 = sourceManager.newTab(url: URL(string: "https://n1.example/")!, spaceID: personal, select: false)
            let k = sourceManager.newTab(url: URL(string: "https://k.example/")!, spaceID: personal, select: false)
            n1.parentID = k.id
            n2.parentID = n1.id
            n3.parentID = l.id
            n4.parentID = n3.id
            sourceManager.structureChanged()
            let existing = targetManager.newTab(url: URL(string: "https://target.example/")!, spaceID: other, select: false)
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()
            source.sidebar.list.mark(pages: [k, l, n1, n2, n3, n4])
            #expect(source.sidebar.list.marked.count == 6)
            let row = try #require(target.sidebar.list.tabRow(existing.id))
            let point = middleOf(row, in: try #require(target.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(source.sidebar.list.debugBeginDrag(k.displayTitle))
            finger.move(to: point)
            finger.release(at: point)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let moved = targetManager.tabs(in: other)
            for tab in [k, n1, n2, l, n3, n4] { #expect(moved.contains { $0 === tab }) }
            #expect(targetManager.tab(with: n1.id)?.parentID == k.id)
            #expect(targetManager.tab(with: n2.id)?.parentID == n1.id)
            #expect(targetManager.tab(with: n3.id)?.parentID == l.id)
            #expect(targetManager.tab(with: n4.id)?.parentID == n3.id)
        }
    }
}


extension SidebarCardDragTests {
    /// A source window with `titles` in list order, each tab's parent set by the pairs given, and a target window
    /// on another space with one tab to aim at. Both are drawn before `body` runs.
    private func nestedPair(_ titles: [String], parents: [Int: Int],
                            _ body: (BrowserWindowController, [Tab], BrowserWindowController, Tab) throws -> Void) throws {
        let personal = Library.shared.spaces[0].id
        let other = Library.shared.addSpace(name: "Nested pick target").id
        let sourceManager = TabManager(spaceID: personal)
        let targetManager = TabManager(spaceID: other)
        defer { sourceManager.invalidate(); targetManager.invalidate() }
        _ = sourceManager.newTab(url: URL(string: "https://keep.example/")!, spaceID: personal, select: false)
        // New tabs go in at the top, so make them in reverse: the list ends in `titles` order.
        let tabs: [Tab] = Array(titles.reversed().map {
            sourceManager.newTab(url: URL(string: "https://example.com/pick/\($0.lowercased())")!,
                                 spaceID: personal, select: false, title: $0)
        }.reversed())
        for (child, parent) in parents { tabs[child].parentID = tabs[parent].id }
        sourceManager.structureChanged()
        let existing = targetManager.newTab(url: URL(string: "https://example.com/pick/target")!, spaceID: other, select: false)
        let source = crossWindow(sourceManager, at: 0)
        let target = crossWindow(targetManager, at: 720)
        defer { source.window?.close(); target.window?.close() }
        source.sidebar.list.reload(animated: false)
        source.sidebar.list.layoutSubtreeIfNeeded()
        target.sidebar.list.reload(animated: false)
        target.sidebar.list.layoutSubtreeIfNeeded()
        try body(source, tabs, target, existing)
    }

    /// Carries the row named `title` from `source` and lets go on the row of `existing` in `target`.
    private func drag(_ title: String, from source: BrowserWindowController,
                      onto existing: Tab, in target: BrowserWindowController) throws {
        let row = try #require(target.sidebar.list.tabRow(existing.id))
        let point = middleOf(row, in: try #require(target.window))
        let finger = TouchCarry()
        TouchCarry.starting = finger
        #expect(source.sidebar.list.debugBeginDrag(title))
        finger.move(to: point)
        finger.release(at: point)
        target.sidebar.list.layoutSubtreeIfNeeded()
    }

    /// Every visible child is marked, and the whole run still crosses: a pick built row by row is still the run.
    @Test func aFullNestedPickMovesEveryChildAsBefore() throws {
        try withLibrary {
            try nestedPair(["P", "C", "G"], parents: [1: 0, 2: 1]) { source, tabs, target, existing in
                let targetManager = target.tabManager, sourceManager = source.tabManager
                source.sidebar.list.mark(pages: tabs)
                #expect(source.sidebar.list.marked.count == 3)
                try drag("P", from: source, onto: existing, in: target)
                let moved = targetManager.tabs(in: targetManager.currentSpaceID)
                for tab in tabs { #expect(moved.contains { $0 === tab }) }
                #expect(targetManager.tab(with: tabs[1].id)?.parentID == tabs[0].id)
                #expect(targetManager.tab(with: tabs[2].id)?.parentID == tabs[1].id)
                #expect(sourceManager.tabs(in: sourceManager.currentSpaceID).count == 1, "only the tab keeping the window open stays")
            }
        }
    }

    /// A parent and its last child picked: only those two cross. The children left behind stay, one level up, even
    /// a grandchild under the picked child.
    @Test func aPickedParentAndLastChildMoveOnlyThePickedSubsetToAnotherWindow() throws {
        try withLibrary {
            try nestedPair(["P", "A", "B", "C", "G"], parents: [1: 0, 2: 0, 3: 0, 4: 3]) { source, tabs, target, existing in
                let targetManager = target.tabManager, sourceManager = source.tabManager
                source.sidebar.list.mark(pages: [tabs[0], tabs[3]])
                #expect(source.sidebar.list.marked.count == 2)
                try drag("P", from: source, onto: existing, in: target)
                let space = targetManager.currentSpaceID
                let moved = targetManager.tabs(in: space)
                #expect(moved.contains { $0 === tabs[0] })
                #expect(moved.contains { $0 === tabs[3] }, "the picked child crosses with its parent")
                #expect(targetManager.tab(with: tabs[3].id)?.parentID == tabs[0].id, "it keeps its parent")
                #expect(!moved.contains { $0 === tabs[1] }, "an unmarked child stays behind")
                #expect(!moved.contains { $0 === tabs[2] }, "an unmarked child stays behind")
                #expect(!moved.contains { $0 === tabs[4] }, "the unmarked grandchild stays behind")
                let left = sourceManager.tabs(in: sourceManager.currentSpaceID)
                #expect(left.contains { $0 === tabs[1] }, "left: \(left.map(\.displayTitle))")
                #expect(left.contains { $0 === tabs[2] }, "left: \(left.map(\.displayTitle))")
                #expect(left.contains { $0 === tabs[4] }, "left: \(left.map(\.displayTitle))")
                #expect(sourceManager.tab(with: tabs[1].id)?.parentID == nil, "left behind, one level up")
                #expect(sourceManager.tab(with: tabs[2].id)?.parentID == nil, "left behind, one level up")
                #expect(sourceManager.tab(with: tabs[4].id)?.parentID == nil, "left behind, one level up")
            }
        }
    }

    /// The unmarked child of a moving parent stays in its old place and is no longer under a tab that has gone.
    @Test func anUnpickedNestedChildStaysBehindAndLosesItsParent() throws {
        try withLibrary {
            try nestedPair(["P", "B", "C"], parents: [1: 0, 2: 0]) { source, tabs, target, existing in
                let targetManager = target.tabManager, sourceManager = source.tabManager
                source.sidebar.list.mark(pages: [tabs[0], tabs[2]])
                try drag("P", from: source, onto: existing, in: target)
                let space = sourceManager.currentSpaceID
                let left = sourceManager.tabs(in: space)
                #expect(left.contains { $0 === tabs[1] })
                #expect(!left.contains { $0 === tabs[0] })
                #expect(sourceManager.tab(with: tabs[1].id)?.parentID == nil, "it loses the parent that moved")
                #expect(targetManager.tab(with: tabs[2].id)?.parentID == tabs[0].id)
            }
        }
    }

    /// A parent picked on its own, its children folded away: none is visible to pick or unmark, so its whole hidden
    /// run goes with it.
    @Test func aParentPickedWithoutChildrenStillMovesItsWholeRun() throws {
        try withLibrary {
            try nestedPair(["P", "C", "G"], parents: [1: 0, 2: 1]) { source, tabs, target, existing in
                let targetManager = target.tabManager, sourceManager = source.tabManager
                let list = source.sidebar.list
                sourceManager.setNestedTabsCollapsed(tabs[0], true)
                list.reload(animated: false)
                list.layoutSubtreeIfNeeded()
                commandClick(tabs[0], in: list)
                #expect(list.marked == [.tab(tabs[0].id)], "the folded row is the only visible pick")
                try drag("P", from: source, onto: existing, in: target)
                let moved = targetManager.tabs(in: targetManager.currentSpaceID)
                for tab in tabs { #expect(moved.contains { $0 === tab }) }
                #expect(targetManager.tab(with: tabs[1].id)?.parentID == tabs[0].id)
                #expect(targetManager.tab(with: tabs[2].id)?.parentID == tabs[1].id)
                #expect(sourceManager.tabs(in: sourceManager.currentSpaceID).count == 1)
            }
        }
    }

    /// The same subset dropped among its own window's tabs: the picked rows land together and the rest stay behind.
    @Test func aPickedParentAndLastChildMoveOnlyThePickedSubsetWithinTheWindow() throws {
        try withLibrary {
            try nestedPair(["P", "A", "B", "C"], parents: [1: 0, 2: 0, 3: 0]) { source, tabs, _, _ in
                let manager = source.tabManager, list = source.sidebar.list
                list.mark(pages: [tabs[0], tabs[3]])
                let last = try #require(list.debugRows().first { $0.0 == "tab:C" }?.1)
                let point = screenPoint(NSPoint(x: last.midX, y: last.maxY + 1), in: try #require(source.window))
                let finger = TouchCarry()
                TouchCarry.starting = finger
                #expect(list.debugBeginDrag("P"))
                finger.move(to: point)
                finger.release(at: point)
                let order = manager.tabs(in: manager.currentSpaceID).map(\.displayTitle)
                #expect(order == ["A", "B", "keep.example", "P", "C"], "actual \(order)")
                #expect(manager.tab(with: tabs[3].id)?.parentID == tabs[0].id, "the picked child keeps its parent")
                #expect(manager.tab(with: tabs[1].id)?.parentID == nil, "left behind, one level up")
                #expect(manager.tab(with: tabs[2].id)?.parentID == nil, "left behind, one level up")
                source.sidebarUndo.undo()
                let back = manager.tabs(in: manager.currentSpaceID).map(\.displayTitle)
                #expect(back == ["P", "A", "B", "C", "keep.example"], "undo puts the run back, actual \(back)")
                #expect(manager.tab(with: tabs[1].id)?.parentID == tabs[0].id)
                #expect(manager.tab(with: tabs[3].id)?.parentID == tabs[0].id)
            }
        }
    }

    /// ⌘-clicks a row as the sidebar does, so the pick it starts is one the user built.
    private func commandClick(_ tab: Tab, in list: SidebarListView) {
        let pickable = list.debugItems.filter(\.isPickable)
        guard let index = pickable.firstIndex(of: .tab(tab.id)) else { return }
        list.debugMark(index, shift: false)
    }

    /// Picks `tab` up and lets it go below the last tab row, so it lands at the end of the list.
    private func dragToEndInSource(_ tab: Tab, in source: BrowserWindowController) throws {
        let list = source.sidebar.list
        let frames = rows(list).filter { $0.key.hasPrefix("tab:") }
        let last = try #require(frames.max { $0.value.maxY < $1.value.maxY }?.value)
        let point = screenPoint(NSPoint(x: last.midX, y: last.maxY + 4), in: try #require(source.window))
        let finger = TouchCarry()
        TouchCarry.starting = finger
        #expect(list.debugBeginDrag("tab:\(tab.displayTitle)"))
        finger.move(to: point)
        finger.release(at: point)
        list.layoutSubtreeIfNeeded()
    }

    /// J picked, T1 and T2 unmarked: only J moves, and the children stay behind one level up.
    @Test func aPickedParentWithUnmarkedChildrenMovesAlone() throws {
        try withLibrary {
            try nestedPair(["J", "T1", "T2"], parents: [1: 0, 2: 1]) { source, tabs, _, _ in
                let manager = source.tabManager, list = source.sidebar.list
                commandClick(tabs[0], in: list)
                commandClick(tabs[1], in: list)
                commandClick(tabs[2], in: list)
                #expect(list.marked == [.tab(tabs[0].id)], "only J is marked, actual \(list.marked)")
                try dragToEndInSource(tabs[0], in: source)
                let order = manager.tabs(in: manager.currentSpaceID)
                let run = order.map(\.id).filter { [tabs[0].id, tabs[1].id, tabs[2].id].contains($0) }
                #expect(run == [tabs[1].id, tabs[2].id, tabs[0].id], "actual \(order.map(\.displayTitle))")
                #expect(manager.tab(with: tabs[1].id)?.parentID == nil, "T1 stays, one level up")
                #expect(manager.tab(with: tabs[2].id)?.parentID == tabs[1].id, "T2 stays under T1")
            }
        }
    }

    /// A plain drag with no pick still takes the whole run, as it always did.
    @Test func aPlainDragOfAnUnmarkedParentStillMovesItsRun() throws {
        try withLibrary {
            try nestedPair(["P", "C", "G"], parents: [1: 0, 2: 1]) { source, tabs, target, existing in
                let targetManager = target.tabManager, sourceManager = source.tabManager
                #expect(source.sidebar.list.marked.isEmpty)
                try drag("P", from: source, onto: existing, in: target)
                let moved = targetManager.tabs(in: targetManager.currentSpaceID)
                for tab in tabs { #expect(moved.contains { $0 === tab }) }
                #expect(targetManager.tab(with: tabs[1].id)?.parentID == tabs[0].id)
                #expect(targetManager.tab(with: tabs[2].id)?.parentID == tabs[1].id)
                #expect(sourceManager.tabs(in: sourceManager.currentSpaceID).count == 1, "only the keep tab stays")
            }
        }
    }

    /// The badge counts the picked parent alone, and only that one tab crosses.
    @Test func theDragBadgeMatchesAPickedParentMovedAlone() throws {
        try withLibrary {
            try nestedPair(["J", "T1", "T2"], parents: [1: 0, 2: 1]) { source, tabs, target, existing in
                let list = source.sidebar.list, targetManager = target.tabManager
                commandClick(tabs[0], in: list)
                commandClick(tabs[1], in: list)
                commandClick(tabs[2], in: list)
                #expect(list.marked == [.tab(tabs[0].id)], "only J is marked, actual \(list.marked)")
                let row = try #require(target.sidebar.list.tabRow(existing.id))
                let point = middleOf(row, in: try #require(target.window))
                let finger = TouchCarry()
                TouchCarry.starting = finger
                #expect(list.debugBeginDrag("tab:J"))
                #expect(list.debugDragBadgeTotal() == 1, "the badge counts the marked tab, actual \(list.debugDragBadgeTotal() ?? -1)")
                finger.move(to: point)
                finger.release(at: point)
                target.sidebar.list.layoutSubtreeIfNeeded()
                #expect(list.debugDragBadgeTotal() == nil, "the badge goes with the drag")
                let moved = targetManager.tabs(in: targetManager.currentSpaceID)
                #expect(moved.count == 2, "the target gains exactly the picked tab, actual \(moved.map(\.displayTitle))")
                #expect(moved.contains { $0 === tabs[0] })
                #expect(!moved.contains { $0 === tabs[1] })
                #expect(!moved.contains { $0 === tabs[2] })
            }
        }
    }

    /// A picked group is one row, like a picked folder, so the badge counts 1, not its tabs.
    @Test func theDragBadgeCountsAPickedGroupAsOneRow() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            let group = try titledGroup(manager, in: space, name: "Reading", open: false)
            let list = controller.sidebar.list
            redraw(controller)
            list.mark(groups: [group])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("group:Reading"))
            #expect(list.debugDragBadgeTotal() == 1,
                    "the group is one picked row, actual \(list.debugDragBadgeTotal() ?? -1)")
        }
    }

    /// A plain drag of one tab shows "1" without a ⌘-click.
    @Test func aPlainDragOfOneTabShowsOne() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            _ = manager.newTab(url: URL(string: "https://example.com/only")!, spaceID: space, select: false, title: "Only")
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("tab:Only"))
            #expect(list.debugDragBadgeTotal() == 1, "one plain tab is one row, actual \(list.debugDragBadgeTotal() ?? -1)")
        }
    }

    /// A plain drag of one pinned row shows "1" without a ⌘-click.
    @Test func aPlainDragOfOnePinnedRowShowsOne() throws {
        try withLibrary {
            let tree = try makeTree()
            let manager = TabManager(spaceID: tree.space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:A"))
            #expect(list.debugDragBadgeTotal() == 1, "one plain pin is one row, actual \(list.debugDragBadgeTotal() ?? -1)")
        }
    }

    /// A plain drag of one folder shows "1" for the folder row, though its pages still travel with it.
    @Test func aPlainDragOfOneFolderShowsOne() throws {
        try withLibrary {
            let tree = try makeTree()
            let manager = TabManager(spaceID: tree.space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("folder:Work"))
            #expect(list.debugDragBadgeTotal() == 1, "one plain folder is one row, actual \(list.debugDragBadgeTotal() ?? -1)")
        }
    }

    /// A plain drag of one tab group shows "1" without a ⌘-click.
    @Test func aPlainDragOfOneGroupShowsOne() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            _ = try titledGroup(manager, in: space, name: "Reading", open: false)
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            redraw(controller)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("group:Reading"))
            #expect(list.debugDragBadgeTotal() == 1, "one plain group is one row, actual \(list.debugDragBadgeTotal() ?? -1)")
        }
    }

    /// The picked parent into another window: only J crosses, and its children stay in the source, one level up.
    @Test func aPickedParentMovesAloneToAnotherWindow() throws {
        try withLibrary {
            try nestedPair(["J", "T1", "T2", "T3"], parents: [1: 0, 2: 1, 3: 2]) { source, tabs, target, existing in
                let sourceManager = source.tabManager, targetManager = target.tabManager
                let list = source.sidebar.list
                commandClick(tabs[0], in: list)
                commandClick(tabs[1], in: list)
                commandClick(tabs[2], in: list)
                commandClick(tabs[3], in: list)
                #expect(list.marked == [.tab(tabs[0].id)], "only J is marked, actual \(list.marked)")
                try drag("J", from: source, onto: existing, in: target)
                let moved = targetManager.tabs(in: targetManager.currentSpaceID)
                #expect(moved.map(\.id) == [tabs[0].id, existing.id],
                        "actual \(moved.map(\.displayTitle))")
                #expect(targetManager.tab(with: tabs[0].id)?.parentID == nil)
                let left = sourceManager.tabs(in: sourceManager.currentSpaceID)
                let run = left.map(\.id).filter { [tabs[1].id, tabs[2].id, tabs[3].id].contains($0) }
                #expect(run == [tabs[1].id, tabs[2].id, tabs[3].id], "actual \(left.map(\.displayTitle))")
                #expect(sourceManager.tab(with: tabs[1].id)?.parentID == nil, "T1 stays, one level up")
                #expect(sourceManager.tab(with: tabs[2].id)?.parentID == tabs[1].id)
                #expect(sourceManager.tab(with: tabs[3].id)?.parentID == tabs[2].id)
                target.sidebarUndo.undo()
                let back = sourceManager.tabs(in: sourceManager.currentSpaceID)
                let restored = back.map(\.id).filter { [tabs[0].id, tabs[1].id, tabs[2].id, tabs[3].id].contains($0) }
                #expect(restored == [tabs[0].id, tabs[1].id, tabs[2].id, tabs[3].id],
                        "undo restores the whole tree, actual \(back.map(\.displayTitle))")
                #expect(sourceManager.tab(with: tabs[1].id)?.parentID == tabs[0].id)
                #expect(sourceManager.tab(with: tabs[2].id)?.parentID == tabs[1].id)
                #expect(sourceManager.tab(with: tabs[3].id)?.parentID == tabs[2].id)
                #expect(targetManager.tabs(in: targetManager.currentSpaceID).map(\.id) == [existing.id])
            }
        }
    }

    /// One undo puts four levels back in the source window, parents and order, after J and T2 crossed.
    @Test func undoRestoresThreeLevelsAfterASubsetCrossesWindows() throws {
        try withLibrary {
            try nestedPair(["J", "T1", "T2", "T3"], parents: [1: 0, 2: 1, 3: 2]) { source, tabs, target, existing in
                let targetManager = target.tabManager, sourceManager = source.tabManager
                let keep = try #require(sourceManager.tabs(in: sourceManager.currentSpaceID).last)
                source.sidebar.list.mark(pages: [tabs[0], tabs[2]])
                try drag("J", from: source, onto: existing, in: target)
                let space = targetManager.currentSpaceID
                #expect(targetManager.tabs(in: space).map(\.id) == [tabs[0].id, tabs[2].id, existing.id],
                        "actual \(targetManager.tabs(in: space).map(\.displayTitle))")
                #expect(parents(targetManager, in: space) == [tabs[2].id: tabs[0].id])
                let left = sourceManager.tabs(in: sourceManager.currentSpaceID)
                #expect(left.map(\.id) == [tabs[1].id, tabs[3].id, keep.id],
                        "actual \(left.map(\.displayTitle))")
                target.sidebarUndo.undo()
                let back = sourceManager.tabs(in: sourceManager.currentSpaceID)
                #expect(back.map(\.displayTitle) == ["J", "T1", "T2", "T3", "keep.example"],
                        "actual \(back.map(\.displayTitle))")
                #expect(parents(sourceManager, in: sourceManager.currentSpaceID)
                        == [tabs[1].id: tabs[0].id, tabs[2].id: tabs[1].id, tabs[3].id: tabs[2].id])
                #expect(targetManager.tabs(in: space).map(\.id) == [existing.id])
            }
        }
    }

    /// Which tab each tab in a space is under, by id.
    private func parents(_ manager: TabManager, in space: UUID) -> [UUID: UUID] {
        Dictionary(manager.tabs(in: space).compactMap { tab in tab.parentID.map { (tab.id, $0) } },
                   uniquingKeysWith: { first, _ in first })
    }
}


extension SidebarCardDragTests {
    /// A live folder and its pages, newest first, in a space.
    private func liveFolder(in space: UUID, titles: [String]) throws -> (folder: BookmarkFolder, pages: [Bookmark]) {
        let folder = try #require(Library.shared.addLiveFolder(named: "Feed", source: .feed(URL(string: "https://example.com/feed")!),
                                                              limit: 25, namedByFeed: false, in: space))
        let items = titles.enumerated().map { index, title in
            LiveItem(key: "p\(index)", url: URL(string: "https://example.com/live/\(index)")!, title: title, bookmarkID: UUID())
        }
        Library.shared.setLiveItems(items, ofFolder: folder.id)
        let pages = Library.shared.allBookmarkIDs(inFolder: folder.id).compactMap { Library.shared.bookmark($0) }
        return (folder, pages)
    }

    /// One, Two and Three, with Two under One and One and Two in a group.
    private func titledGroup(_ manager: TabManager, in space: UUID, name: String, open: Bool) throws -> UUID {
        let titles = ["One", "Two", "Three"]
        let tabs = titles.map { Tab(url: URL(string: "https://example.com/\($0.lowercased())")!, title: $0, spaceID: space) }
        manager.adopt(tabs, in: space)
        let group = try #require(manager.makeGroup(with: [tabs[0], tabs[1]], name: name))
        manager.move(tabs[1], to: 1, nesting: .under(tabs[0].id))
        manager.setGroupOpen(group, open)
        return group
    }

    /// A row's middle as a screen point.
    private func middle(_ name: String, in list: SidebarListView, window: NSWindow) -> NSPoint {
        let frame = rows(list)[name]!
        return window.convertPoint(toScreen: NSPoint(x: frame.midX, y: window.frame.height - frame.midY))
    }

    /// Draws the spaces and the list, for the window on its current space.
    private func redraw(_ controller: BrowserWindowController) {
        controller.sidebar.reloadSpaces(current: controller.tabManager.currentSpaceID)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
    }

    /// A live page let go on a closed group's row after the dot switched the space: it lands inside, last, and the
    /// group stays closed. One undo puts the page and the group back.
    @Test func aLivePageDroppedOnAGroupByTheDotLandsInside() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Live page dot group").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let group = try titledGroup(manager, in: other, name: "Reading", open: false)
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: other).map(\.id)
            let live = try liveFolder(in: personal, titles: ["L1", "L2"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let dotPoint = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            finger.move(to: dotPoint)
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other, "the dot switches before the release")
            redraw(controller)
            controller.sidebar.list.refreshDuringDrag()
            let point = middle("group:Reading", in: controller.sidebar.list, window: window)
            finger.move(to: point)
            finger.release(at: point)

            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + ["L1"],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(manager.group(group)?.isOpen == false, "the closed group stays closed")
            #expect(manager.tabs(in: other).map(\.displayTitle) == ["One", "Two", "L1", "Three"])

            controller.sidebarUndo.undo()
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore)
            #expect(manager.tabs(in: other).map(\.id) == tabsBefore)
            #expect(manager.group(group)?.isOpen == false)
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id) == feedBefore)
        }
    }

    /// A live page let go above its feed, in the pinned area: it stays the feed's page, so a later unrelated change
    /// cannot take a pin away that the feed still owns.
    @Test func aLivePageDroppedInThePinnedAreaKeepsItsFeedPlace() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let live = try liveFolder(in: personal, titles: ["L1", "L2"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let window = try #require(controller.window)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            let feedPoint = middle("folder:Feed", in: controller.sidebar.list, window: window)
            let above = NSPoint(x: feedPoint.x, y: feedPoint.y + 44)
            finger.move(to: above)
            finger.release(at: above)

            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id) == feedBefore,
                    "the feed keeps its own page, actual \(Library.shared.allBookmarkIDs(inFolder: live.folder.id))")
            #expect(Library.shared.folderID(containing: live.pages[0].id) == live.folder.id,
                    "L1 stays in its feed, actual folder \(String(describing: Library.shared.folderID(containing: live.pages[0].id)))")
            let copy = try #require(Library.shared.bookmarks(in: personal).first {
                $0.url == live.pages[0].url && $0.id != live.pages[0].id
            }, "the drop pins a copy")
            #expect(Library.shared.folderID(containing: copy.id) == nil, "the copy is a pin outside the feed")

            // The user's next change: a tab pinned into a folder. The feed's own change must leave the copy alone.
            let work = try #require(Library.shared.addFolder(named: "Work", with: [], in: personal))
            let m = try #require(manager.newTab(url: URL(string: "https://example.com/m")!, spaceID: personal, select: false))
            let drop = SidebarDrop(section: .bookmarks, index: 0, folder: work.id,
                                   place: .gap(above: nil, below: nil, depth: 0))
            controller.listPinTab(m, at: drop, in: personal)
            #expect(Library.shared.bookmark(copy.id) != nil, "the pinned copy is still there")
            #expect(Library.shared.pinnedTiles(in: personal, byDefault: true).contains { $0.0.id == copy.id },
                    "the pinned copy is still a tile")
        }
    }

    /// A live page let go after a page of a regular folder lands after that page: the live page stays in its feed,
    /// so it is not gone from the page line the drop counts on.
    @Test func aLivePageDroppedAfterAPageLandsAfterIt() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let live = try liveFolder(in: space, titles: ["L1", "L2"])
            let pages = (1...4).map { i in
                try! Library.shared.addBookmark(url: URL(string: "https://example.com/reading/\(i)")!,
                                                title: "R\(i)", to: space)!
            }
            let reading = try #require(Library.shared.addFolder(named: "Reading", with: pages.map(\.id), in: space))
            Library.shared.setFolderOpen(reading.id, true)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let r3 = try #require(rows(list)["pin:R3"])
            let gap = screenPoint(NSPoint(x: r3.midX, y: r3.maxY + 1), in: window)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            finger.move(to: gap)
            finger.release(at: gap)
            #expect(list.row(forBookmark: live.pages[0].id)?.alphaValue == 1,
                    "the feed's own row stays as it was")

            let copy = try #require(Library.shared.bookmarks(in: space).first {
                $0.url == live.pages[0].url && $0.id != live.pages[0].id
            }, "the drop pins a copy")
            let titles = Library.shared.bookmarks(in: space).map(\.title)
            let at = try #require(Library.shared.bookmarks(in: space).firstIndex { $0.id == copy.id })
            #expect(at > 0 && titles[at - 1] == "R3", "the copy lands after R3, actual \(titles)")
            #expect(Library.shared.folderID(containing: copy.id) == reading.id)
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id).contains(live.pages[0].id),
                    "the feed keeps its own page")
        }
    }

    /// Three picked live pages dropped after R3 pin three copies after R3, in picked order, and the feed keeps
    /// its own pages. A picked set is not a reason to move the feed's pages.
    @Test func pickedLivePagesLandAsCopiesAfterTheSeam() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let live = try liveFolder(in: space, titles: ["L1", "L2", "L3"])
            let before = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let pages = (1...4).map { i in
                try! Library.shared.addBookmark(url: URL(string: "https://example.com/reading/\(i)")!,
                                                title: "R\(i)", to: space)!
            }
            let reading = try #require(Library.shared.addFolder(named: "Reading", with: pages.map(\.id), in: space))
            Library.shared.setFolderOpen(reading.id, true)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            list.mark(pins: live.pages.map(\.id))
            #expect(list.marked.count == 3)
            let r3 = try #require(rows(list)["pin:R3"])
            let gap = screenPoint(NSPoint(x: r3.midX, y: r3.maxY + 1), in: window)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:L1"), "the picked live pages start their drag")
            finger.move(to: gap)
            finger.release(at: gap)

            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id) == before,
                    "the feed keeps all three of its own pages")
            let liveIDs = Set(before)
            let all = Library.shared.bookmarks(in: space)
            let made = all.filter { page in live.pages.contains { $0.url == page.url } && !liveIDs.contains(page.id) }
            #expect(made.map(\.title) == ["L1", "L2", "L3"], "three copies, actual \(made.map(\.title))")
            let titles = all.map(\.title)
            let r3At = try #require(titles.firstIndex(of: "R3"))
            #expect(Array(titles[(r3At + 1)...(r3At + 3)]) == ["L1", "L2", "L3"],
                    "the copies land right after R3, actual \(Array(titles[(r3At + 1)...(min(r3At + 4, titles.count - 1))]))")
            #expect(made.allSatisfy { Library.shared.folderID(containing: $0.id) == reading.id })

            controller.sidebarUndo.undo()
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id) == before)
            let madeIDs = Set(made.map(\.id))
            #expect(!Library.shared.bookmarks(in: space).contains { madeIDs.contains($0.id) })
            #expect(list.debugLastReloadAnimated == false, "the all-live picked undo applies in place")
        }
    }

    /// Undoing the live page's copy leaves the feed's own row alone: the same view, in the same place, still shown.
    @Test func undoingALivePageDropLeavesTheFeedRowInPlace() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let live = try liveFolder(in: space, titles: ["L1", "L2"])
            let pages = (1...4).map { i in
                try! Library.shared.addBookmark(url: URL(string: "https://example.com/reading/\(i)")!,
                                                title: "R\(i)", to: space)!
            }
            let reading = try #require(Library.shared.addFolder(named: "Reading", with: pages.map(\.id), in: space))
            Library.shared.setFolderOpen(reading.id, true)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let before = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let r3 = try #require(rows(list)["pin:R3"])
            let gap = screenPoint(NSPoint(x: r3.midX, y: r3.maxY + 1), in: window)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            finger.move(to: gap)
            finger.release(at: gap)
            let original = try #require(list.row(forBookmark: live.pages[0].id))
            let frame = original.frame
            let onScreen = original.convert(original.bounds, to: nil)
            let clip = try #require(list.enclosingScrollView?.contentView)
            let offset = clip.bounds.origin
            let reloads = list.debugReloads
            #expect(controller.sidebarUndo.canUndo)

            controller.sidebarUndo.undo()
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id) == before,
                    "the feed keeps the same page ids")
            #expect(list.row(forBookmark: live.pages[0].id) === original,
                    "the feed's row is the same view")
            #expect(original.frame == frame, "the feed's row did not move")
            #expect(original.convert(original.bounds, to: nil) == onScreen, "the feed's row did not move on screen")
            #expect(clip.bounds.origin == offset, "the list did not scroll")
            #expect(list.debugReloads - reloads <= 1, "one reload for the undo, actual \(list.debugReloads - reloads)")
            #expect(original.alphaValue == 1, "the feed's row is still shown")
            let keys = original.layer?.animationKeys() ?? []
            #expect(keys.isEmpty, "no animation on the feed's row, actual \(keys)")
            #expect(list.debugLastReloadAnimated == false, "undo applies in place, without a glide")
        }
    }

    /// A regular pinned page's undo is not the live page's: it keeps the list's glide, as it always had.
    @Test func undoingARegularPinnedMoveKeepsItsGlide() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/regular/a")!,
                                                            title: "A", to: space))
            let c = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/regular/c")!,
                                                            title: "C", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let list = controller.sidebar.list
            let drop = SidebarDrop(section: .bookmarks, index: 0, folder: nil,
                                   place: .gap(above: nil, below: .bookmark(a.id), depth: 0))
            _ = controller.listMovePinned(.bookmark(c.id), to: drop, in: space)
            #expect(controller.sidebarUndo.canUndo)

            controller.sidebarUndo.undo()
            #expect(list.debugLastReloadAnimated, "a regular pinned undo keeps its glide")
        }
    }

    /// A live page let go on a regular folder lands as that folder's last page.
    @Test func aLivePageDroppedOnAFolderLandsLastInIt() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let live = try liveFolder(in: space, titles: ["L1", "L2"])
            let pages = (1...4).map { i in
                try! Library.shared.addBookmark(url: URL(string: "https://example.com/reading/\(i)")!,
                                                title: "R\(i)", to: space)!
            }
            let reading = try #require(Library.shared.addFolder(named: "Reading", with: pages.map(\.id), in: space))
            Library.shared.setFolderOpen(reading.id, true)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let target = middle("folder:Reading", in: list, window: window)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:L2"), "the live page starts its drag")
            finger.move(to: target)
            finger.release(at: target)

            let copy = try #require(Library.shared.bookmarks(in: space).first {
                $0.url == live.pages[1].url && $0.id != live.pages[1].id
            }, "the drop pins a copy")
            let inside = Library.shared.allBookmarkIDs(inFolder: reading.id)
            #expect(inside.last == copy.id, "the copy is the folder's last page, actual \(inside)")
        }
    }

    /// The same drop after a space swipe: the live page joins the open group last, the group stays open, and one undo
    /// takes the page and the group back.
    @Test func aLivePageDroppedOnAGroupByTheSwipeLandsInside() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Live page swipe group").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let group = try titledGroup(manager, in: other, name: "Reading", open: true)
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: other).map(\.id)
            let live = try liveFolder(in: personal, titles: ["L1", "L2"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let window = try #require(controller.window)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            #expect(controller.sidebar.onSwipeSpace?(1) == true, "the swipe changes the space")
            #expect(manager.currentSpaceID == other)
            redraw(controller)
            controller.sidebar.list.refreshDuringDrag()
            let point = middle("group:Reading", in: controller.sidebar.list, window: window)
            finger.move(to: point)
            finger.release(at: point)

            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + ["L1"],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(manager.group(group)?.isOpen == true, "the open group stays open")
            #expect(manager.tabs(in: other).map(\.displayTitle) == ["One", "Two", "L1", "Three"])

            controller.sidebarUndo.undo()
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore)
            #expect(manager.tabs(in: other).map(\.id) == tabsBefore)
            #expect(manager.group(group)?.isOpen == true)
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id) == feedBefore)
        }
    }
}

extension SidebarCardDragTests {
    /// A space with One, Two in a flat group and Three outside, plus a live feed of `titles`.
    private struct LiveGroupFixture {
        let space: UUID
        let manager: TabManager
        let controller: BrowserWindowController
        let group: UUID
        let folder: BookmarkFolder
        let pages: [Bookmark]

        var window: NSWindow { controller.window! }
        var list: SidebarListView { controller.sidebar.list }
    }

    private func liveGroup(in space: UUID? = nil, name: String, open: Bool, at x: CGFloat = 0,
                           titles: [String] = ["L1", "L2", "L3"]) throws -> LiveGroupFixture {
        let space = space ?? Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        let tabs = ["One", "Two", "Three"].map {
            Tab(url: URL(string: "https://example.com/\($0.lowercased())")!, title: $0, spaceID: space)
        }
        manager.adopt(tabs, in: space)
        let group = try #require(manager.makeGroup(with: [tabs[0], tabs[1]], name: name))
        manager.setGroupOpen(group, open)
        let live = try liveFolder(in: space, titles: titles)
        let controller = crossWindow(manager, at: x)
        return LiveGroupFixture(space: space, manager: manager, controller: controller, group: group,
                                folder: live.folder, pages: live.pages)
    }

    /// Holds the live page `name` and lets go at a window point.
    private func dropLivePage(_ name: String, at point: NSPoint, in list: SidebarListView) {
        let finger = TouchCarry()
        TouchCarry.starting = finger
        defer { finger.cancel() }
        #expect(list.debugBeginDrag("pin:\(name)"), "the live page starts its drag")
        finger.move(to: point)
        finger.release(at: point)
    }

    /// The titles a live folder shows.
    private func feedTitles(_ folder: BookmarkFolder) -> [String] {
        Library.shared.allBookmarkIDs(inFolder: folder.id).compactMap { Library.shared.bookmark($0)?.title }
    }

    /// The live page's own pick-up x, so a sideways move is measured from the row, not from the list's edge.
    private func pickedUpX(_ title: String, in list: SidebarListView) throws -> CGFloat {
        try #require(rows(list)["pin:\(title)"]).midX
    }

    /// Above the first tab: the page lands first in the group, stays in its feed, and one undo takes it back.
    @Test func aLivePageDroppedAboveAGroupsFirstTabLandsFirst() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let frames = rows(f.list)
            let first = try #require(frames["tab:One"])
            let x = try pickedUpX("L1", in: f.list) + 2
            dropLivePage("L1", at: screenPoint(NSPoint(x: x, y: first.minY + 2), in: f.window), in: f.list)

            #expect(f.manager.tabs(inGroup: f.group).map(\.displayTitle) == ["L1", "One", "Two"],
                    "group \(f.manager.tabs(inGroup: f.group).map(\.displayTitle))")
            #expect(f.manager.tabs(in: f.space).map(\.displayTitle) == ["L1", "One", "Two", "Three"],
                    "tabs \(f.manager.tabs(in: f.space).map(\.displayTitle))")
            #expect(feedTitles(f.folder) == ["L1", "L2", "L3"], "feed \(feedTitles(f.folder))")

            f.controller.sidebarUndo.undo()
            #expect(!f.manager.tabs(in: f.space).contains { $0.displayTitle == "L1" })
            #expect(feedTitles(f.folder) == ["L1", "L2", "L3"])
        }
    }

    /// Between the group's two tabs: it joins them there.
    @Test func aLivePageDroppedBetweenAGroupsTabsJoinsItThere() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let frames = rows(f.list)
            let second = try #require(frames["tab:Two"])
            let x = try pickedUpX("L1", in: f.list) + 2
            dropLivePage("L1", at: screenPoint(NSPoint(x: x, y: second.minY + 2), in: f.window), in: f.list)

            #expect(f.manager.tabs(inGroup: f.group).map(\.displayTitle) == ["One", "L1", "Two"],
                    "group \(f.manager.tabs(inGroup: f.group).map(\.displayTitle))")
            #expect(f.manager.tabs(in: f.space).map(\.displayTitle) == ["One", "L1", "Two", "Three"],
                    "tabs \(f.manager.tabs(in: f.space).map(\.displayTitle))")
            let landed = try #require(f.manager.tabs(in: f.space).first { $0.displayTitle == "L1" })
            #expect(landed.parentID == nil, "the line at the group's level never nests, parent \(String(describing: landed.parentID))")
        }
    }

    /// A live page held over a group's gap shows the line it will land at: above the first tab, between its tabs, and
    /// below its last. The group row's own middle is the exception: it takes the page last and lights the row.
    @Test func aLivePageHeldOverAGroupGapShowsTheLine() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let frames = rows(f.list)
            let first = try #require(frames["tab:One"])
            let second = try #require(frames["tab:Two"])
            let after = try #require(frames["tab:Three"])
            let x = try pickedUpX("L1", in: f.list) + 2
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(f.list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            for (name, frame) in [("above the first tab", first), ("between the group's tabs", second),
                                  ("below the group's last tab", after)] {
                finger.move(to: screenPoint(NSPoint(x: x, y: frame.minY + 2), in: f.window))
                let line = try #require(f.list.debugInsertionLine, "the line shows \(name)")
                #expect(line.width > 0, "the line shows \(name)")
                #expect(f.list.debugDragLine()?.y == 1, "the line is at the group's level \(name)")
            }
        }
    }

    /// Below the group's last tab: it joins the group last.
    @Test func aLivePageDroppedBelowAGroupsLastTabJoinsItLast() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let frames = rows(f.list)
            let after = try #require(frames["tab:Three"])
            let x = try pickedUpX("L1", in: f.list) + 2
            dropLivePage("L1", at: screenPoint(NSPoint(x: x, y: after.minY + 2), in: f.window), in: f.list)

            #expect(f.manager.tabs(inGroup: f.group).map(\.displayTitle) == ["One", "Two", "L1"],
                    "group \(f.manager.tabs(inGroup: f.group).map(\.displayTitle))")
            #expect(f.manager.tabs(in: f.space).map(\.displayTitle) == ["One", "Two", "L1", "Three"],
                    "tabs \(f.manager.tabs(in: f.space).map(\.displayTitle))")
            let landed = try #require(f.manager.tabs(in: f.space).first { $0.displayTitle == "L1" })
            #expect(landed.parentID == nil, "the group's own level, parent \(String(describing: landed.parentID))")
        }
    }

    /// Below the last tab and one step right: the page nests under that member.
    @Test func aLivePageDroppedBelowAGroupsLastTabPastAStepNestsUnderIt() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let frames = rows(f.list)
            let after = try #require(frames["tab:Three"])
            let groupTab = try #require(f.manager.tabs(inGroup: f.group).last)
            let x = try pickedUpX("L1", in: f.list) + SidebarListView.indent(depth: 2) + 2
            dropLivePage("L1", at: screenPoint(NSPoint(x: x, y: after.minY + 2), in: f.window), in: f.list)

            let landed = try #require(f.manager.tabs(in: f.space).first { $0.displayTitle == "L1" })
            #expect(landed.parentID == groupTab.id, "parent \(String(describing: landed.parentID))")
            #expect(landed.groupID == f.group, "group \(String(describing: landed.groupID))")
            #expect(f.manager.tabs(inGroup: f.group).map(\.displayTitle) == ["One", "Two", "L1"],
                    "group \(f.manager.tabs(inGroup: f.group).map(\.displayTitle))")
        }
    }

    /// A tab carried above a shut group shows the line at the group's own level on both halves of its bottom edge:
    /// a shut group's gap takes nothing.
    @Test func aTabHeldAtAShutGroupsBottomEdgeStaysOutsideIt() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let tabs = ["Top", "One", "Two", "J", "T1", "T2"].map {
                Tab(url: URL(string: "https://example.com/\($0.lowercased())")!, title: $0, spaceID: space)
            }
            manager.adopt(tabs, in: space)
            let group = try #require(manager.makeGroup(with: [tabs[1], tabs[2]], name: "Closed"))
            manager.setGroupOpen(group, false)
            manager.move(tabs[4], to: 4, nesting: .under(tabs[3].id))
            manager.move(tabs[5], to: 5, nesting: .under(tabs[4].id))
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let groupRow = try #require(rows(list)["group:Closed"])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("tab:Top"), "Top starts its drag")
            let bottom = groupRow.maxY + 2

            finger.move(to: screenPoint(NSPoint(x: 2, y: bottom), in: window))
            #expect(list.debugInsertionLine != nil, "the left line shows")
            #expect(list.debugDragLine()?.y == 0, "the left line is at the group's level")

            finger.move(to: screenPoint(NSPoint(x: groupRow.width - 40, y: bottom), in: window))
            #expect(list.debugInsertionLine != nil, "the right line shows")
            #expect(list.debugDragLine()?.y == 0, "a shut group's bottom line stays at its level")
        }
    }

    /// A pinned page from Pinned over a shut group's bottom edge shows the group's level on either side, and lands
    /// outside the group: a shut group's gap takes nothing.
    @Test func aPinnedPageHeldAtAShutGroupsBottomEdgeStaysOutsideIt() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let tabs = ["One", "Two", "Three"].map {
                Tab(url: URL(string: "https://example.com/\($0.lowercased())")!, title: $0, spaceID: space)
            }
            manager.adopt(tabs, in: space)
            let group = try #require(manager.makeGroup(with: [tabs[0], tabs[1]], name: "Closed"))
            manager.setGroupOpen(group, false)
            _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "P1", to: space))
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let groupRow = try #require(rows(list)["group:Closed"])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:P1"), "the pinned page starts its drag")
            let bottom = groupRow.maxY + 2

            finger.move(to: screenPoint(NSPoint(x: groupRow.midX, y: groupRow.midY), in: window))
            #expect(list.debugInsertionLine == nil, "the row's middle takes the page whole, with no line")

            finger.move(to: screenPoint(NSPoint(x: 2, y: bottom), in: window))
            #expect(list.debugInsertionLine != nil, "the left line shows")
            #expect(list.debugDragLine()?.y == 0, "the left line is at the group's level")

            let right = screenPoint(NSPoint(x: groupRow.width - 40, y: bottom), in: window)
            finger.move(to: right)
            #expect(list.debugInsertionLine != nil, "the right line shows")
            #expect(list.debugDragLine()?.y == 0, "a shut group's bottom line stays at its level")

            finger.release(at: right)
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == ["One", "Two"],
                    "it stays outside the group, actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
        }
    }
    /// A pinned page rested on the gap under a shut group lights the row and springs the group open, with the line
    /// still showing inside it.
    @Test func aPinnedPageRestedUnderAShutGroupOpensIt() async throws {
        let saved = Library.shared.snapshot
        defer { Library.shared.restore(saved) }
        let space = Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let tabs = ["One", "Two", "Three"].map {
            Tab(url: URL(string: "https://example.com/\($0.lowercased())")!, title: $0, spaceID: space)
        }
        manager.adopt(tabs, in: space)
        let group = try #require(manager.makeGroup(with: [tabs[0], tabs[1]], name: "Closed"))
        manager.setGroupOpen(group, false)
        _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "P1", to: space))
        let controller = crossWindow(manager, at: 0)
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        let list = controller.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let window = try #require(controller.window)
        let groupRow = try #require(rows(list)["group:Closed"])
        let right = screenPoint(NSPoint(x: groupRow.width - 40, y: groupRow.maxY + 2), in: window)
        let finger = TouchCarry()
        TouchCarry.starting = finger
        defer { finger.cancel() }
        #expect(list.debugBeginDrag("pin:P1"), "the pinned page starts its drag")
        finger.move(to: right)
        #expect(list.debugInsertionLine != nil, "the line shows")

        var opened = false
        for _ in 0..<30 {
            if manager.group(group)?.isOpen == true { opened = true; break }
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(opened, "the group springs open")
        #expect(list.debugInsertionLine != nil, "the line stays inside")
    }

    /// The same spring from another window's card: the gap under a shut group lights it, opens it, and keeps the line.
    @Test func aCardFromAnotherWindowRestedUnderAShutGroupOpensIt() async throws {
        let saved = Library.shared.snapshot
        defer { Library.shared.restore(saved) }
        let space = Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let tabs = ["One", "Two", "Three"].map {
            Tab(url: URL(string: "https://example.com/\($0.lowercased())")!, title: $0, spaceID: space)
        }
        manager.adopt(tabs, in: space)
        let group = try #require(manager.makeGroup(with: [tabs[0], tabs[1]], name: "Closed"))
        manager.setGroupOpen(group, false)
        _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "P1", to: space))
        let controller = crossWindow(manager, at: 0)
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        let list = controller.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let window = try #require(controller.window)
        let groupRow = try #require(rows(list)["group:Closed"])
        let right = screenPoint(NSPoint(x: groupRow.width - 40, y: groupRow.maxY + 2), in: window)
        let pin = try #require(Library.shared.bookmarks(in: space).first { $0.title == "P1" })
        _ = list.externalHover(at: right, allowsPinned: true, carrying: .bookmark(pin.id))
        #expect(list.debugInsertionLine != nil, "the line shows")

        var opened = false
        for _ in 0..<30 {
            if manager.group(group)?.isOpen == true { opened = true; break }
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(opened, "the group springs open")
    }
    /// Above the first tab, Personal and Other give the same result for a group of the same shape.
    @Test func aLivePageDroppedAboveAGroupLandsTheSameInPersonalAndOther() throws {
        try withLibrary {
            @MainActor func landed(_ space: UUID?, titles: [String]) throws -> [String] {
                let f = try liveGroup(in: space, name: "Reading", open: true, titles: titles)
                defer { f.manager.invalidate(); f.controller.window?.close() }
                let first = try #require(rows(f.list)["tab:One"])
                let x = try pickedUpX(titles[0], in: f.list) + 2
                dropLivePage(titles[0], at: screenPoint(NSPoint(x: x, y: first.minY + 2), in: f.window), in: f.list)
                #expect(f.manager.tabs(inGroup: f.group).count == 3,
                        "\(f.space) group \(f.manager.tabs(inGroup: f.group).map(\.displayTitle))")
                return f.manager.tabs(in: f.space).map(\.displayTitle)
            }
            let personal = try landed(nil, titles: ["L1", "L2", "L3"])
            let otherSpace = Library.shared.addSpace(name: "Live page other").id
            let other = try landed(otherSpace, titles: ["O1", "O2", "O3"])
            #expect(personal == ["L1", "One", "Two", "Three"], "Personal \(personal)")
            #expect(other == ["O1", "One", "Two", "Three"], "Other \(other)")
        }
    }

    /// Between the group's tabs, Personal and Other give the same result for a group of the same shape.
    @Test func aLivePageDroppedBetweenAGroupsTabsLandsTheSameInPersonalAndOther() throws {
        try withLibrary {
            @MainActor func landed(_ space: UUID?, titles: [String]) throws -> [String] {
                let f = try liveGroup(in: space, name: "Reading", open: true, titles: titles)
                defer { f.manager.invalidate(); f.controller.window?.close() }
                let second = try #require(rows(f.list)["tab:Two"])
                let x = try pickedUpX(titles[0], in: f.list) + 2
                dropLivePage(titles[0], at: screenPoint(NSPoint(x: x, y: second.minY + 2), in: f.window), in: f.list)
                #expect(f.manager.tabs(inGroup: f.group).count == 3,
                        "\(f.space) group \(f.manager.tabs(inGroup: f.group).map(\.displayTitle))")
                return f.manager.tabs(in: f.space).map(\.displayTitle)
            }
            let personal = try landed(nil, titles: ["L1", "L2", "L3"])
            let otherSpace = Library.shared.addSpace(name: "Live page other between").id
            let other = try landed(otherSpace, titles: ["O1", "O2", "O3"])
            #expect(personal == ["One", "L1", "Two", "Three"], "Personal \(personal)")
            #expect(other == ["One", "O1", "Two", "Three"], "Other \(other)")
        }
    }

    /// After the dot switches the space, the same gap lands the live page in the group.
    @Test func aLivePageDroppedOnAGroupByTheDotLandsAtTheSameGap() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Live page dot gap").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let probe = try liveGroupForManager(manager, in: other, name: "Reading", open: true)
            let live = try liveFolder(in: personal, titles: ["L1", "L2"])
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let dotPoint = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grabX = try pickedUpX("L1", in: controller.sidebar.list)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            finger.move(to: dotPoint)
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other, "the dot switches before the release")
            redraw(controller)
            controller.sidebar.list.refreshDuringDrag()
            let first = try #require(rows(controller.sidebar.list)["tab:One"])
            let x = grabX + 2
            let point = screenPoint(NSPoint(x: x, y: first.minY + 2), in: window)
            finger.move(to: point)
            let shownSection = controller.sidebar.list.debugDragSection()
            let shownIndex = controller.sidebar.list.debugDragDropIndex()
            finger.release(at: point)

            #expect(manager.tabs(inGroup: probe.group).map(\.displayTitle) == ["L1", "One", "Two"],
                    "group \(manager.tabs(inGroup: probe.group).map(\.displayTitle)) section \(shownSection ?? "nil") index \(String(describing: shownIndex))")
            #expect(manager.tabs(in: other).map(\.displayTitle) == ["L1", "One", "Two", "Three"],
                    "tabs \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id).count == 2, "the feed keeps its pages")
        }
    }

    /// After the swipe switches the space, the same gap lands the live page in the group.
    @Test func aLivePageDroppedOnAGroupByASwipeLandsAtTheSameGap() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Live page swipe gap").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let probe = try liveGroupForManager(manager, in: other, name: "Reading", open: true)
            let live = try liveFolder(in: personal, titles: ["L1", "L2"])
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            let window = try #require(controller.window)
            let grabX = try pickedUpX("L1", in: controller.sidebar.list)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            #expect(controller.sidebar.onSwipeSpace?(1) == true, "the swipe changes the space")
            #expect(manager.currentSpaceID == other)
            redraw(controller)
            controller.sidebar.list.refreshDuringDrag()
            let second = try #require(rows(controller.sidebar.list)["tab:Two"])
            let x = grabX + 2
            let point = screenPoint(NSPoint(x: x, y: second.minY + 2), in: window)
            finger.move(to: point)
            let shownSection = controller.sidebar.list.debugDragSection()
            let shownIndex = controller.sidebar.list.debugDragDropIndex()
            finger.release(at: point)

            #expect(manager.tabs(inGroup: probe.group).map(\.displayTitle) == ["One", "L1", "Two"],
                    "group \(manager.tabs(inGroup: probe.group).map(\.displayTitle)) section \(shownSection ?? "nil") index \(String(describing: shownIndex))")
            #expect(manager.tabs(in: other).map(\.displayTitle) == ["One", "L1", "Two", "Three"],
                    "tabs \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id).count == 2, "the feed keeps its pages")
        }
    }

    /// A picked set of live pages dropped by the dot lands at the same gap, in order, in one undo.
    @Test func aPickedSetOfLivePagesDroppedByTheDotLandsAtTheSameGap() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Live page picked dot gap").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let probe = try liveGroupForManager(manager, in: other, name: "Reading", open: true)
            let live = try liveFolder(in: personal, titles: ["L1", "L2", "L3"])
            let controller = crossWindow(manager, at: 0)
            defer { controller.window?.close() }
            redraw(controller)
            controller.sidebar.list.mark(pins: [live.pages[0].id, live.pages[1].id])
            #expect(controller.sidebar.list.marked.count == 2)
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let dotPoint = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grabX = try pickedUpX("L1", in: controller.sidebar.list)
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:L1"), "the picked set starts its drag")
            finger.move(to: dotPoint)
            controller.listSwitchSpaceDuringDrag(other)
            redraw(controller)
            controller.sidebar.list.refreshDuringDrag()
            let first = try #require(rows(controller.sidebar.list)["tab:One"])
            let point = screenPoint(NSPoint(x: grabX + 2, y: first.minY + 2), in: window)
            finger.move(to: point)
            finger.release(at: point)

            #expect(manager.tabs(inGroup: probe.group).map(\.displayTitle) == ["L1", "L2", "One", "Two"],
                    "group \(manager.tabs(inGroup: probe.group).map(\.displayTitle))")
            #expect(manager.tabs(in: other).map(\.displayTitle) == ["L1", "L2", "One", "Two", "Three"],
                    "tabs \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id).count == 3, "the feed keeps its pages")

            controller.sidebarUndo.undo()
            #expect(manager.tabs(in: other).map(\.displayTitle) == ["One", "Two", "Three"],
                    "tabs \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id).count == 3, "the feed keeps its pages")
        }
    }

    /// A live page dropped on a group keeps its feed page after the tab opens.
    @Test func aLivePageDroppedOnAGroupKeepsItsFeedPage() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let original = feedTitles(f.folder)
            let second = try #require(rows(f.list)["tab:Two"])
            let x = try pickedUpX("L1", in: f.list) + 2
            dropLivePage("L1", at: screenPoint(NSPoint(x: x, y: second.minY + 2), in: f.window), in: f.list)

            #expect(feedTitles(f.folder) == original, "feed \(feedTitles(f.folder))")
            #expect(f.manager.tabs(in: f.space).contains { $0.displayTitle == "L1" }, "the tab opened")
            let landed = try #require(f.manager.tabs(in: f.space).first { $0.displayTitle == "L1" })
            #expect(landed.bookmarkID == nil, "the tab is not still the pin")
        }
    }

    /// One undo removes the new tab and leaves the feed page.
    @Test func undoAfterALivePageJoinsAGroupRemovesTheTabAndKeepsTheFeed() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let originalTabs = f.manager.tabs(in: f.space).map(\.id)
            let second = try #require(rows(f.list)["tab:Two"])
            let x = try pickedUpX("L1", in: f.list) + 2
            dropLivePage("L1", at: screenPoint(NSPoint(x: x, y: second.minY + 2), in: f.window), in: f.list)
            #expect(f.manager.tabs(in: f.space).count == originalTabs.count + 1, "the tab opened")

            f.controller.sidebarUndo.undo()
            #expect(f.manager.tabs(in: f.space).map(\.id) == originalTabs, "the one undo removes the tab")
            #expect(feedTitles(f.folder) == ["L1", "L2", "L3"], "the feed keeps its page")
        }
    }

    /// A pinned page at the same gap follows the same path as a live page: the group, not a nest.
    @Test func aPinnedPageUsesTheSameGapPathAsALivePage() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let pinned = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pinned")!,
                                                                title: "Pinned", to: f.space))
            f.list.reload(animated: false)
            f.list.layoutSubtreeIfNeeded()
            let frames = rows(f.list)
            let second = try #require(frames["tab:Two"])
            let pinnedX = try #require(frames["pin:Pinned"]).midX + 2
            dropLivePage("Pinned", at: screenPoint(NSPoint(x: pinnedX, y: second.minY + 2), in: f.window), in: f.list)
            let afterPinned = f.manager.tabs(in: f.space).map(\.displayTitle)
            let pinnedTab = try #require(f.manager.tabs(in: f.space).first { $0.displayTitle == "Pinned" })
            #expect(afterPinned == ["One", "Pinned", "Two", "Three"], "pinned actual \(afterPinned)")
            #expect(pinnedTab.groupID == f.group && pinnedTab.parentID == nil,
                    "pinned group \(String(describing: pinnedTab.groupID)) parent \(String(describing: pinnedTab.parentID))")

            f.list.reload(animated: false)
            f.list.layoutSubtreeIfNeeded()
            let secondAgain = try #require(rows(f.list)["tab:Two"])
            let liveX = try pickedUpX("L1", in: f.list) + 2
            dropLivePage("L1", at: screenPoint(NSPoint(x: liveX, y: secondAgain.minY + 2), in: f.window), in: f.list)
            let liveTab = try #require(f.manager.tabs(in: f.space).first { $0.displayTitle == "L1" })
            #expect(liveTab.groupID == f.group && liveTab.parentID == nil,
                    "live group \(String(describing: liveTab.groupID)) parent \(String(describing: liveTab.parentID))")
        }
    }

    /// Left of the step below the group's last tab, the live page stays outside the group.
    @Test func aLivePageDroppedOutsideTheGroupStaysOutside() throws {
        try withLibrary {
            let f = try liveGroup(name: "Reading", open: true)
            defer { f.manager.invalidate(); f.controller.window?.close() }
            let after = try #require(rows(f.list)["tab:Three"])
            // One whole step left of the pick-up point: the page is carried out of the folder's level.
            let x = try pickedUpX("L1", in: f.list) - SidebarListView.folderIndent
            dropLivePage("L1", at: screenPoint(NSPoint(x: x, y: after.minY + 2), in: f.window), in: f.list)

            let landed = try #require(f.manager.tabs(in: f.space).first { $0.displayTitle == "L1" })
            #expect(landed.groupID == nil, "group \(String(describing: landed.groupID))")
            #expect(landed.parentID == nil, "parent \(String(describing: landed.parentID))")
            #expect(f.manager.tabs(inGroup: f.group).map(\.displayTitle) == ["One", "Two"],
                    "group \(f.manager.tabs(inGroup: f.group).map(\.displayTitle))")
            #expect(f.manager.tabs(in: f.space).map(\.displayTitle) == ["One", "Two", "L1", "Three"],
                    "tabs \(f.manager.tabs(in: f.space).map(\.displayTitle))")
        }
    }

    /// Another window makes the same group at the same gap, and the live page's feed stays.
    @Test func aLivePageDroppedIntoAnotherWindowsGroupGapLandsAtTheSameGap() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Live page other window").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            let group = try groupForManager(targetManager, in: other, name: "Reading", open: true)
            let live = try liveFolder(in: personal, titles: ["L1", "L2"])
            source.sidebar.list.reload(animated: false)
            source.sidebar.list.layoutSubtreeIfNeeded()
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()

            let second = try #require(rows(target.sidebar.list)["tab:Two"])
            let point = screenPoint(NSPoint(x: second.minX + 2, y: second.minY + 2), in: try #require(target.window))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(source.sidebar.list.debugBeginDrag("pin:L1"), "the live page starts its drag")
            finger.move(to: point)
            finger.release(at: point)

            #expect(targetManager.tabs(inGroup: group).map(\.displayTitle) == ["One", "L1", "Two"],
                    "group \(targetManager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(targetManager.tabs(in: other).map(\.displayTitle) == ["One", "L1", "Two", "Three"],
                    "tabs \(targetManager.tabs(in: other).map(\.displayTitle))")
            #expect(feedTitles(live.folder) == ["L1", "L2"], "feed \(feedTitles(live.folder))")
        }
    }

    /// A pinned page moved between two windows, then an unrelated bookmark added through another window: ⌘Z must
    /// not take the later bookmark with the move. It refuses the move and says why.
    @Test func undoingACrossWindowPinnedMoveKeepsALaterBookmark() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Undo elsewhere").id
            let moved = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/moved")!,
                                                                title: "Moved", to: personal))
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            let drop = SidebarDrop(section: .bookmarks, index: 0, folder: nil,
                                   place: .gap(above: nil, below: nil, depth: 0))
            _ = target.takePinned(moved.id, from: source, to: drop, at: .zero)
            #expect(Library.shared.spaceID(ofBookmark: moved.id) == other, "the page moved to the other window's space")
            // A change made from the other window after the move: it must survive the move's undo.
            var later: Bookmark?
            source.pageChange("Add Later") {
                later = Library.shared.addBookmark(url: URL(string: "https://example.com/later")!,
                                                   title: "Later", to: personal, at: 0)
            }
            let added = try #require(later)
            target.sidebarUndo.undo()
            #expect(Library.shared.bookmark(added.id) != nil, "the later bookmark survives")
            #expect(Library.shared.spaceID(ofBookmark: moved.id) == other,
                    "the refused undo leaves the moved page where it went")
            let toast = target.root.overlay.subviews.compactMap { $0 as? ToastView }.first
            #expect(toast?.label.stringValue == "Can’t undo: spaces or pinned tabs have changed since then",
                    "the undo says why it refused: \(toast?.label.stringValue ?? "no toast")")
        }
    }

    /// A pinned card carried to another window's tiles, then an unrelated bookmark added here: the move's undo
    /// must not take the later bookmark with it either.
    @Test func undoingACrossWindowCardSetKeepsALaterBookmark() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Card set elsewhere").id
            let moved = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/set-moved")!,
                                                                title: "Set Moved", to: personal))
            let anchor = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/set-anchor")!,
                                                                 title: "Set Anchor", to: other))
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = crossWindow(sourceManager, at: 0)
            let target = crossWindow(targetManager, at: 720)
            defer { source.window?.close(); target.window?.close() }
            target.sidebar.pinnedTiles.isDropTarget = true
            target.sidebar.pinnedTiles.debugSetDrop(1)
            _ = target.takeCardSet([.bookmark(moved.id)], from: source, at: .zero)
            #expect(Library.shared.spaceID(ofBookmark: moved.id) == other, "the card moved to the other window's space")
            #expect(Library.shared.bookmarks(in: other).map(\.id) == [anchor.id, moved.id])
            var later: Bookmark?
            source.pageChange("Add Later") {
                later = Library.shared.addBookmark(url: URL(string: "https://example.com/set-later")!,
                                                   title: "Set Later", to: personal, at: 0)
            }
            let added = try #require(later)
            target.sidebarUndo.undo()
            #expect(Library.shared.bookmark(added.id) != nil, "the later bookmark survives")
            #expect(Library.shared.spaceID(ofBookmark: moved.id) == other,
                    "the refused undo leaves the moved card where it went")
            let toast = target.root.overlay.subviews.compactMap { $0 as? ToastView }.first
            #expect(toast?.label.stringValue == "Can’t undo: spaces or pinned tabs have changed since then",
                    "the undo says why it refused: \(toast?.label.stringValue ?? "no toast")")
        }
    }

    // MARK: The line above the carried copy

    /// Three tabs in a window laid out and on screen, with the first selected.
    private func withFlatTabs(_ body: (BrowserWindowController, [Tab]) throws -> Void) throws {
        let space = Library.shared.spaces[0].id
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let tabs = (0..<3).map {
            Tab(url: URL(string: "https://example.com/drop-line/\($0)")!, title: "L\($0)", spaceID: space)
        }
        manager.adopt(tabs, in: space)
        manager.select(tabs[0])
        let controller = window(manager)
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
        try body(controller, tabs)
    }

    /// Carries the row named `title` to the gap above or below `anchor`, moved `dx` across. Returns the finger, held.
    private func hold(_ title: String, above: Bool, of anchor: String, dx: CGFloat = 0,
                      in controller: BrowserWindowController) throws -> (finger: TouchCarry, point: NSPoint) {
        let list = controller.sidebar.list
        let window = try #require(controller.window)
        let grabbed = try #require(rows(list)["tab:\(title)"])
        let row = try #require(rows(list)["tab:\(anchor)"])
        let y = above ? row.minY - 1 : row.maxY + 1
        let finger = TouchCarry()
        TouchCarry.starting = finger
        #expect(list.debugBeginDrag("tab:\(title)"), "the row starts its drag")
        let point = NSPoint(x: grabbed.midX + dx, y: window.frame.height - y)
        finger.move(to: point)
        return (finger, point)
    }

    /// Carries the row named `title`, moved `dx` across and to the gap under the last tab.
    private func holdLine(_ title: String, dx: CGFloat = 0,
                          in controller: BrowserWindowController) throws -> (finger: TouchCarry, point: NSPoint) {
        try hold(title, above: false, of: "L2", dx: dx, in: controller)
    }

    /// A top-level line starts at the list's left edge, on screen as in the list.
    @Test func aTopLevelLineStartsAtTheListsLeftEdge() throws {
        try withFlatTabs { controller, _ in
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let held = try holdLine("L0", in: controller)
            defer { held.finger.cancel() }
            let inList = try #require(list.debugInsertionLine)
            #expect(inList.minX == 0, "a top-level line starts at the list's left edge")
            let line = try #require(list.lineScreenRect)
            let leftEdge = window.convertPoint(toScreen: list.convert(NSPoint.zero, to: nil)).x
            #expect(abs(line.minX - leftEdge) <= 1)
        }
    }

    /// A line set in a level keeps the list's own indent on screen, whatever the window's origin.
    @Test func aLineDeeperThanTheListStillShows() throws {
        try withFlatTabs { controller, _ in
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let held = try holdLine("L0", dx: SidebarListView.folderIndent, in: controller)
            defer { held.finger.cancel() }
            let inList = try #require(list.debugInsertionLine)
            #expect(inList.minX > 0, "the line is set in a level: \(inList)")
            let onScreen = window.convertToScreen(list.convert(inList, to: nil))
            let line = try #require(list.lineScreenRect)
            #expect(abs(line.minX - onScreen.minX) <= 1)
        }
    }

    /// The card's top sits at the cursor from the first frame, before any line shows.
    @Test func theCardTopSitsAtTheCursor() throws {
        try withFlatTabs { controller, _ in
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let row = try #require(rows(list)["tab:L0"])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            #expect(list.debugBeginDrag("tab:L0"), "the row starts its drag")
            defer { finger.cancel() }
            let card = try #require(list.debugCarriedCardFrame)
            let pointer = window.convertPoint(toScreen: NSPoint(x: row.midX, y: window.frame.height - row.midY))
            #expect(abs(card.maxY - pointer.y) <= 2, "the card's top is at the cursor, card \(card) pointer \(pointer)")
        }
    }

    /// The line's left edge shows at the top level and one level in, with the card to its right.
    @Test func theLineLeftEdgeShowsAtEveryLevel() throws {
        try withFlatTabs { controller, _ in
            let list = controller.sidebar.list
            let top = try holdLine("L0", in: controller)
            let topLine = try #require(list.lineScreenRect, "the top-level line shows")
            let topCard = try #require(list.debugCarriedCardFrame)
            #expect(topCard.minX - topLine.minX >= 40, "top: card \(topCard) line \(topLine)")
            top.finger.cancel()
            let nested = try holdLine("L0", dx: SidebarListView.folderIndent, in: controller)
            defer { nested.finger.cancel() }
            let nestedLine = try #require(list.lineScreenRect, "the set-in line shows")
            let nestedCard = try #require(list.debugCarriedCardFrame)
            #expect(nestedCard.minX - nestedLine.minX >= 40, "nested: card \(nestedCard) line \(nestedLine)")
        }
    }

    /// The lead never changes as the line moves, so the card moves at the pointer's own step with no side switch.
    @Test func theLeadNeverChangesDuringTheDrag() throws {
        try withFlatTabs { controller, _ in
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let held = try holdLine("L0", in: controller)
            defer { held.finger.cancel() }
            let first = try #require(list.debugLead)
            let before = try #require(list.debugCarriedCardFrame)
            let aboveL1 = try #require(rows(list)["tab:L1"])
            let point = NSPoint(x: aboveL1.midX, y: window.frame.height - (aboveL1.maxY + 1))
            held.finger.move(to: point)
            let second = try #require(list.debugLead)
            #expect(abs(second - first) <= 0.5, "the lead stays put, was \(first) now \(second)")
            let pointer = window.convertPoint(toScreen: point)
            let after = try #require(list.debugCarriedCardFrame)
            let moved = window.convertPoint(toScreen: held.point).y - pointer.y
            #expect(abs((before.midY - after.midY) - moved) <= 1, "the card moved with the pointer")
        }
    }

    /// A group in a manager the test is already holding.
    private func liveGroupForManager(_ manager: TabManager, in space: UUID, name: String,
                                     open: Bool) throws -> (group: UUID, tabs: [Tab]) {
        let tabs = ["One", "Two", "Three"].map {
            Tab(url: URL(string: "https://example.com/\($0.lowercased())")!, title: $0, spaceID: space)
        }
        manager.adopt(tabs, in: space)
        let group = try #require(manager.makeGroup(with: [tabs[0], tabs[1]], name: name))
        manager.setGroupOpen(group, open)
        return (group, tabs)
    }

    private func groupForManager(_ manager: TabManager, in space: UUID, name: String,
                                 open: Bool) throws -> UUID {
        try liveGroupForManager(manager, in: space, name: name, open: open).group
    }
}


extension SidebarCardDragTests {
    /// Pinned pages and tabs in one window, laid out and on screen, for the split-offer cases.
    private func mixedWindow(pins titles: [String], tabs tabTitles: [String])
        throws -> (controller: BrowserWindowController, pins: [Bookmark], tabs: [Tab]) {
        let space = Library.shared.spaces[0].id
        let pins = try titles.map {
            try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/split-set/\($0)")!, title: $0, to: space))
        }
        let manager = TabManager(spaceID: space)
        let tabs = tabTitles.map {
            Tab(url: URL(string: "https://example.com/split-set/tab/\($0)")!, title: $0, spaceID: space)
        }
        manager.adopt(tabs, in: space)
        if let first = tabs.first { manager.select(first) }
        let controller = window(manager)
        controller.window?.orderFront(nil)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
        return (controller, pins, tabs)
    }

    /// Whether the split offer is `id` (nil: nothing) for `seconds`, looking every 20 ms. The offer waits 80 ms
    /// before it shows, so a set's absence is checked over a moment, not once.
    private func splitOffer(_ list: SidebarListView, is id: UUID?, for seconds: Double) async -> Bool {
        for _ in 0..<Int(seconds / 0.02) {
            if list.debugSplitTarget() == id { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return list.debugSplitTarget() == id
    }

    /// The point on a role's row that is its middle, as the finger takes it.
    private func middlePoint(_ row: String, in list: SidebarListView, window: NSWindow) throws -> NSPoint {
        let frame = try #require(rows(list)[row])
        return NSPoint(x: frame.midX, y: window.frame.height - frame.midY)
    }

    /// A picked set of tabs over another tab's middle: no split ring, and no split on release.
    @Test func aPickedSetOfTabsOverATabRowsMiddleOffersNoSplit() async throws {
        let before = Library.shared.snapshot
        let (controller, _, tabs) = try mixedWindow(pins: [], tabs: ["L0", "L1", "L2"])
        defer { controller.tabManager.invalidate(); controller.window?.close(); Library.shared.restore(before) }
        let list = controller.sidebar.list
        let window = try #require(controller.window)
        let middle = try middlePoint("tab:L1", in: list, window: window)
        list.mark(pages: [tabs[0], tabs[2]])
        let finger = TouchCarry()
        TouchCarry.starting = finger
        defer { finger.cancel() }
        #expect(list.debugBeginDrag("tab:L0"), "the marked row starts the set's drag")
        #expect(list.debugDragTogether().count == 2, "actual \(list.debugDragTogether())")
        finger.move(to: middle)
        #expect(list.debugSplitTarget() == nil, "a set never offers the split")
        #expect(await splitOffer(list, is: nil, for: 0.4), "the offer never arrives for a set")
        finger.release(at: middle)
        #expect(controller.tabManager.split(for: tabs[0]) == nil, "no split was made")
        #expect(controller.tabManager.tabs(in: controller.tabManager.currentSpaceID).count == 3)
    }

    /// A picked set of pinned pages over a tab row's middle: no split ring, and the pages become tabs there.
    @Test func aPickedSetOfPinnedPagesOverATabRowsMiddleOffersNoSplit() async throws {
        let before = Library.shared.snapshot
        let (controller, pins, tabs) = try mixedWindow(pins: ["P0", "P1"], tabs: ["L0", "L1"])
        defer { controller.tabManager.invalidate(); controller.window?.close(); Library.shared.restore(before) }
        let list = controller.sidebar.list
        let window = try #require(controller.window)
        let middle = try middlePoint("tab:L1", in: list, window: window)
        list.mark(pins: [pins[0].id, pins[1].id])
        let finger = TouchCarry()
        TouchCarry.starting = finger
        defer { finger.cancel() }
        #expect(list.debugBeginDrag("pin:P0"), "the marked row starts the set's drag")
        #expect(list.debugDragTogether().count == 2, "actual \(list.debugDragTogether())")
        finger.move(to: middle)
        #expect(list.debugSplitTarget() == nil, "a set never offers the split")
        #expect(await splitOffer(list, is: nil, for: 0.4), "the offer never arrives for a set")
        finger.release(at: middle)
        #expect(controller.tabManager.split(for: tabs[1]) == nil, "no split was made")
        #expect(controller.tabManager.tabs(in: controller.tabManager.currentSpaceID).count == 4,
                "both pages became tabs: \(controller.tabManager.tabs(in: controller.tabManager.currentSpaceID).map(\.displayTitle))")
    }

    /// A picked set of pinned pages over a pinned page's middle: no split ring, and the set lands at that row.
    @Test func aPickedSetOfPinnedPagesOverAPinnedRowsMiddleOffersNoSplit() async throws {
        let before = Library.shared.snapshot
        let (controller, pins, _) = try mixedWindow(pins: ["P0", "P1", "P2"], tabs: [])
        defer { controller.tabManager.invalidate(); controller.window?.close(); Library.shared.restore(before) }
        let list = controller.sidebar.list
        let window = try #require(controller.window)
        let middle = try middlePoint("pin:P2", in: list, window: window)
        list.mark(pins: [pins[0].id, pins[1].id])
        let finger = TouchCarry()
        TouchCarry.starting = finger
        defer { finger.cancel() }
        #expect(list.debugBeginDrag("pin:P0"), "the marked row starts the set's drag")
        finger.move(to: middle)
        #expect(list.debugSplitTarget() == nil, "a set never offers the split")
        #expect(await splitOffer(list, is: nil, for: 0.4), "the offer never arrives for a set")
        // The rows can settle while the pointer rests, so the release aims at P2's middle as it is now.
        let settled = try middlePoint("pin:P2", in: list, window: window)
        finger.move(to: settled)
        #expect(list.debugSplitTarget() == nil, "a set still offers nothing after the rest")
        finger.release(at: settled)
        #expect(Library.shared.pinnedSplit(containing: pins[0].id) == nil, "no pinned split was made")
        for pin in pins {
            #expect(Library.shared.bookmark(pin.id) != nil, "\(pin.title) stays pinned")
        }
    }

    /// One tab over another's middle: the offer still arrives.
    @Test func oneTabStillOffersTheSplitOnATabRowsMiddle() async throws {
        let before = Library.shared.snapshot
        let (controller, _, tabs) = try mixedWindow(pins: [], tabs: ["L0", "L1"])
        defer { controller.tabManager.invalidate(); controller.window?.close(); Library.shared.restore(before) }
        let list = controller.sidebar.list
        let window = try #require(controller.window)
        let finger = TouchCarry()
        TouchCarry.starting = finger
        defer { finger.cancel() }
        #expect(list.debugBeginDrag("tab:L0"), "the row starts its drag")
        finger.move(to: try middlePoint("tab:L1", in: list, window: window))
        #expect(await splitOffer(list, is: tabs[1].id, for: 2), "one tab still offers the split")
    }

    /// One pinned page over another's middle: the offer still arrives.
    @Test func onePinnedPageStillOffersTheSplitOnAPinnedRowsMiddle() async throws {
        let before = Library.shared.snapshot
        let (controller, pins, _) = try mixedWindow(pins: ["P0", "P1"], tabs: ["L0"])
        defer { controller.tabManager.invalidate(); controller.window?.close(); Library.shared.restore(before) }
        let list = controller.sidebar.list
        let window = try #require(controller.window)
        let finger = TouchCarry()
        TouchCarry.starting = finger
        defer { finger.cancel() }
        #expect(list.debugBeginDrag("pin:P1"), "the row starts its drag")
        finger.move(to: try middlePoint("pin:P0", in: list, window: window))
        #expect(await splitOffer(list, is: pins[0].id, for: 2), "one pinned page still offers the split")
    }
}
