import AppKit
import Testing
@testable import Zigzag

/// The sidebar failures the user found after testing the all-six tip. Each one is reproduced here before the fix:
/// the tab group's boundaries, the pinned tile with no favorites, a tab carried into the Tabs section, the undo after
/// a folder move, the sibling level below a folder block, and where a quick pin or a drag lands in Pinned.
@MainActor
struct SidebarPostTestFixTests {
    /// The space starts as the test expects: no pins, no folders and no favorites left by another suite.
    private func clearPinned(in space: UUID) {
        let profile = Library.shared.profileID(ofSpace: space)
        for favorite in Library.shared.favorites(in: profile) { Library.shared.removeBookmark(favorite.id) }
        for bookmark in Library.shared.bookmarks(in: space) { Library.shared.removeBookmark(bookmark.id) }
        for folder in Library.shared.folders(in: space) { Library.shared.removeFolder(folder.id) }
    }

    /// Both card grids read the library now, not what another test left on screen.
    private func refreshCards(_ controller: BrowserWindowController) {
        let profile = controller.tabManager.profile.id
        controller.sidebar.favorites.reload(favorites: Library.shared.favoriteTiles(in: profile), selectedID: nil, tabs: [:])
        controller.reloadPinnedTiles()
        controller.sidebar.layoutSubtreeIfNeeded()
    }
    // MARK: 1. Tab group boundaries

    /// g, then New Group holding h and i, then j, k, l and m.
    private func groupTree() -> TabDropFixture {
        var tree = TabDropFixture()
        tree.tab("g")
        let group = tree.group("New Group", open: true)
        tree.tab("h", group: group)
        tree.tab("i", group: group)
        for title in ["j", "k", "l", "m"] { tree.tab(title) }
        return tree
    }

    /// The group's own row is drawn one step in; a gap after its last tab is at the group's tab level.
    @Test func theGroupTreeDrawsItsRowAndTabsOneStepIn() throws {
        let tree = groupTree()
        let group = SidebarItem.tabGroup(try tree.groupID("New Group"))
        let h = SidebarItem.tab(try tree.tabID("h"))
        #expect(try tree.row(group).depth == 0)
        #expect(try tree.row(h).depth == 1)
    }

    /// i dragged to the far left at its own row leaves the group and becomes a top-level tab right after it.
    /// Before the fix the middle of its own row took nothing, so it stayed in the group and did not move.
    @Test func aGroupTabDraggedLeftAtItsOwnRowLeavesTheGroup() throws {
        let tree = groupTree()
        let i = SidebarItem.tab(try tree.tabID("i"))
        let h = SidebarItem.tab(try tree.tabID("h"))
        let j = SidebarItem.tab(try tree.tabID("j"))
        let grabbed = SidebarListView.indent(depth: 1)
        let snapshot = tree.snapshot(carrying: i)
        let point = try tree.point(in: i, .onto, x: grabbed)
        let drop = try #require(snapshot.drop(at: NSPoint(x: 0, y: point.y), grabbedAt: grabbed, grabDepth: 1),
                                "the far left at its own row takes the drop")
        #expect(drop.place == .gap(above: h, below: j, depth: 0))
        #expect(drop.folder == nil)
        #expect(drop.group == nil)
        #expect(drop.index == 2)
        let line = try #require(snapshot.line(for: drop, rowGap: Tokens.Sidebar.rowGap))
        #expect(line.depth == 0)
    }

    /// j dropped below i, the group's last tab, with the line at the group's tab level, joins New Group after i.
    @Test func aTabBelowTheGroupsLastTabJoinsIt() throws {
        let tree = groupTree()
        let j = SidebarItem.tab(try tree.tabID("j"))
        let groupID = try tree.groupID("New Group")
        let i = SidebarItem.tab(try tree.tabID("i"))
        let point = try tree.point(in: i, .below, x: SidebarListView.indent(depth: 1))
        let snapshot = tree.snapshot(carrying: j)
        let drop = try #require(snapshot.drop(at: point, grabbedAt: 0, grabDepth: 0))
        #expect(drop.place == .gap(above: i, below: .tab(try tree.tabID("k")), depth: 1))
        #expect(drop.index == 3)
        #expect(drop.folder == nil)
        // The landing reads the group the line showed: not a second reading of the pointer at release.
        let landing = snapshot.landing(for: drop)
        #expect(landing.group == groupID)
        #expect(landing.parent == nil)
    }

    /// k dropped in the same place lands after i, not above j.
    @Test func anotherTabDroppedInTheSamePlaceAlsoJoinsAfterTheLastTab() throws {
        let tree = groupTree()
        let k = SidebarItem.tab(try tree.tabID("k"))
        let groupID = try tree.groupID("New Group")
        let i = SidebarItem.tab(try tree.tabID("i"))
        let point = try tree.point(in: i, .below, x: SidebarListView.indent(depth: 1))
        let drop = try #require(tree.snapshot(carrying: k).drop(at: point, grabbedAt: 0, grabDepth: 0))
        #expect(drop.index == 3)
        #expect(drop.group == groupID)
    }

    /// A tab outside the group dropped below the group's block, out at the left edge, stays outside it.
    @Test func aTabBelowTheGroupsBlockStaysOutsideIt() throws {
        let tree = groupTree()
        let j = SidebarItem.tab(try tree.tabID("j"))
        let i = SidebarItem.tab(try tree.tabID("i"))
        let point = try tree.point(in: i, .below, x: 0)
        let drop = try #require(tree.snapshot(carrying: j).drop(at: point, grabbedAt: 0, grabDepth: 0))
        #expect(drop.place == .gap(above: i, below: .tab(try tree.tabID("k")), depth: 0))
        #expect(drop.group == nil)
    }

    /// h dragged out above j, and below the group's last tab, leaves the group at the top level.
    @Test func aGroupTabDraggedOutLeavesTheGroup() throws {
        let tree = groupTree()
        let h = SidebarItem.tab(try tree.tabID("h"))
        let i = SidebarItem.tab(try tree.tabID("i"))
        let j = SidebarItem.tab(try tree.tabID("j"))
        let grabbed = SidebarListView.indent(depth: 1)
        let snapshot = tree.snapshot(carrying: h)
        let aboveJ = try tree.point(in: j, .above, x: 0)
        let upper = try #require(snapshot.drop(at: aboveJ, grabbedAt: grabbed, grabDepth: 1))
        #expect(upper.place == .gap(above: i, below: j, depth: 0))
        #expect(upper.folder == nil)
        #expect(upper.group == nil)
        let belowI = try tree.point(in: i, .below, x: 0)
        let lower = try #require(snapshot.drop(at: belowI, grabbedAt: grabbed, grabDepth: 1))
        #expect(lower.place == .gap(above: i, below: j, depth: 0))
        #expect(lower.group == nil)
    }

    /// An ordinary gap keeps the row's level: moving right at the group's last tab does not nest the tab under it.
    @Test func anOrdinaryGapKeepsTheRowLevel() throws {
        let tree = groupTree()
        let j = SidebarItem.tab(try tree.tabID("j"))
        let i = SidebarItem.tab(try tree.tabID("i"))
        let point = try tree.point(in: i, .below, x: SidebarListView.indent(depth: 1))
        let drop = try #require(tree.snapshot(carrying: j).drop(at: point, grabbedAt: 0, grabDepth: 0))
        #expect(drop.folder == nil, "the tab stays in the group; it does not go under the last tab")
        #expect(drop.place == .gap(above: i, below: .tab(try tree.tabID("k")), depth: 1))
    }

    // MARK: 2. A pinned tile with no favorites

    /// With tiles on, no favorites and one pinned tile, a point on the tile is the tile's, not the empty favorites'.
    @Test func withNoFavoritesATabOverAPinnedTileTakesTheTile() throws {
        let before = Library.shared.snapshot
        let tiles = SidebarView.pinnedTabsAsTiles
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        defer {
            SidebarView.pinnedTabsAsTiles = tiles
            Library.shared.restore(before)
        }
        let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: space))
        SidebarView.pinnedTabsAsTiles = true
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        refreshCards(controller)
        controller.sidebar.layoutSubtreeIfNeeded()
        let grid = controller.sidebar.pinnedTiles
        #expect(!grid.isHidden)
        #expect(grid.tileIDs == [f.id])
        #expect(controller.sidebar.favorites.tileIDs.isEmpty)
        let tile = try #require(grid.tile(for: f.id))
        let point = tile.convert(NSPoint(x: tile.bounds.midX, y: tile.bounds.midY), to: nil)
        let over = controller.listDragOverFavorites(at: point, carrying: TabManager.SplitSide(kind: .tab, inSplit: false))
        #expect(over)
        #expect(grid.isDropTarget, "the pinned tile takes the point")
        #expect(!controller.sidebar.favorites.isDropTarget, "the empty favorites grid does not")
    }

    // MARK: 3. A tab carried into the Tabs section

    /// A tab from another window over a Tabs section with no tab rows is a tab there, not the top of Pinned.
    @Test func aCarriedTabOverAnEmptyTabsSectionIsATab() throws {
        let before = Library.shared.snapshot
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        defer { Library.shared.restore(before) }
        let other = Library.shared.addSpace(name: "Carried tab target").id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let tab = manager.newTab(url: URL(string: "https://example.com/m")!, spaceID: space, select: false)
        let controller = BrowserWindowController(tabManager: TabManager(spaceID: other),
                                                  frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        let list = controller.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let newTab = try #require(list.debugRows().first { $0.0 == "newtab" }?.1)
        let window = try #require(controller.window)
        let screen = window.convertPoint(toScreen: NSPoint(x: newTab.midX, y: window.frame.height - (newTab.maxY + 8)))
        let drop = try #require(list.externalHover(at: screen, allowsPinned: true, carrying: .tab(tab.id)))
        #expect(drop.section == .tabs, "a tab dropped in the Tabs section stays a tab")
        #expect(drop.index == 0)
    }

    // MARK: 4. Undo after a folder move

    /// A folder moved into a shut folder, which the drag opened and then closed again, still undoes in one step.
    @Test func aFolderMoveUndoesAfterTheDragClosesTheFolderItOpened() throws {
        let before = Library.shared.snapshot
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        defer { Library.shared.restore(before) }
        func page(_ title: String) throws -> Bookmark {
            try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/\(title)")!, title: title, to: space))
        }
        let a = try page("A"), b = try page("B")
        let work = try #require(Library.shared.addFolder(named: "Work", with: [a.id], in: space))
        let reading = try #require(Library.shared.addFolder(named: "Reading", with: [b.id], in: space))
        Library.shared.setFolderOpen(reading.id, false)
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        // The drag rests on the shut folder, opening it, then lets go inside it.
        controller.listSetFolderOpen(reading.id, true)
        let drop = SidebarDrop(section: .bookmarks, index: Library.shared.bookmarks(in: space).count,
                               folder: reading.id, place: .onto(.folder(reading.id)))
        controller.listMovePinned(.folder(work.id), to: drop, in: space)
        let after = Library.shared.snapshot
        #expect(Library.shared.folder(work.id)?.parentID == reading.id)
        // The drag ends and closes the folder it opened, after the move's undo step was recorded.
        controller.listSetFolderOpen(reading.id, false)
        #expect(controller.libraryUnchanged(since: after), "only the folder's open state changed, not what ⌘Z puts back")
        controller.sidebarUndo.undo()
        #expect(Library.shared.folder(work.id)?.parentID == nil, "one ⌘Z puts the folder back")
    }

    // MARK: 5. The sibling level below a folder block

    /// Work holds A, E and Docs; Docs holds B, C and the shut Old (D); E sits after the Docs block. Reading is shut
    /// after Work. The page order is A, B, C, D, E so the folders draw between A and E, as the user's tree does.
    private func folderLevels(oldOpen: Bool = false) -> PinnedDropFixture {
        var tree = PinnedDropFixture()
        let a = tree.page("A"), b = tree.page("B"), c = tree.page("C"), d = tree.page("D"), e = tree.page("E")
        let work = tree.folder("Work", holding: [a, e])
        let docs = tree.folder("Docs", parent: work, holding: [b, c])
        tree.folder("Old", parent: docs, open: oldOpen, holding: [d])
        let reading = (1...3).map { tree.page("R\($0)") }
        tree.folder("Reading", open: false, holding: reading)
        return tree
    }

    /// E dragged below the Docs block lands inside Work at Work's child level, the level Docs sits at. Before the
    /// fix the only choices were inside the shut folder at the block's end or after Work at the top level.
    @Test func belowAFolderBlockOffersTheFoldersSiblingLevel() throws {
        let tree = folderLevels()
        let e = SidebarItem.bookmark(try tree.pageID("E"))
        let old = SidebarItem.folder(try tree.folderID("Old"))
        let workID = try tree.folderID("Work")
        let point = try tree.point(in: old, .below, x: SidebarListView.indent(depth: 1))
        let drop = try #require(tree.drop(point, carrying: e, grabbedAt: 0, grabDepth: 0))
        #expect(drop.folder == workID, "the gap is inside Work, at its child level")
        guard case .gap(_, _, let depth) = drop.place else {
            Issue.record("a gap, not \(drop.place)")
            return
        }
        #expect(depth == 1)
        let line = try #require(tree.snapshot(carrying: e).line(for: drop, rowGap: Tokens.Sidebar.rowGap))
        #expect(line.depth == 1)
    }

    /// New Folder dragged below E at the left edge lands after Work; past half a step it lands inside Work as its
    /// last child. Both are the row's level, and the line follows each.
    @Test func belowTheLastPageOfAFolderPicksAfterItOrInsideIt() throws {
        let tree = folderLevels()
        let e = SidebarItem.bookmark(try tree.pageID("E"))
        let workID = try tree.folderID("Work")
        let newFolder = SidebarItem.folder(UUID())
        let out = try #require(tree.drop(try tree.point(in: e, .below, x: 0), carrying: newFolder,
                                         grabbedAt: 0, grabDepth: 0))
        #expect(out.folder == nil)
        #expect(out.place == .gap(above: e, below: .folder(try tree.folderID("Reading")), depth: 0))
        let inside = try #require(tree.drop(try tree.point(in: e, .below, x: SidebarListView.indent(depth: 1) + 1),
                                            carrying: newFolder, grabbedAt: 0, grabDepth: 0))
        #expect(inside.folder == workID)
        #expect(inside.place == .gap(above: e, below: .folder(try tree.folderID("Reading")), depth: 1))
        let line = try #require(tree.snapshot(carrying: newFolder).line(for: inside, rowGap: Tokens.Sidebar.rowGap))
        #expect(line.depth == 1)
    }

    // MARK: 6. Pinned order

    /// A quick pin goes to the end of Pinned, below the folders and the pages that were there.
    @Test func aQuickPinGoesToTheEndOfPinned() throws {
        let before = Library.shared.snapshot
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        defer { Library.shared.restore(before) }
        let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/a")!, title: "A", to: space))
        let work = try #require(Library.shared.addFolder(named: "Work", with: [a.id], in: space))
        let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: space))
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        let tab = manager.newTab(url: URL(string: "https://example.com/new")!, spaceID: space, select: false)
        controller.bookmarkWithUndo(tab, at: nil, in: space, keepingGroup: false)
        let order = Library.shared.bookmarks(in: space).map(\.id)
        let pinned = try #require(tab.bookmarkID)
        #expect(order.last == pinned)
        #expect(order.firstIndex(of: f.id)! < order.firstIndex(of: pinned)!)
    }

    /// A page dragged to the strip under the space's name lands at the top of Pinned, in the gap above its first row.
    @Test func aDragToTheStripUnderTheNameGoesToTheTopOfPinned() throws {
        let tree = PinnedDropFixture.standard()
        let carried = SidebarItem.bookmark(UUID())
        let first = try #require(tree.rows.first)
        let point = NSPoint(x: 10, y: first.frame.minY - 4)
        let drop = try #require(tree.drop(point, carrying: carried))
        #expect(drop.section == .bookmarks)
        #expect(drop.index == 0)
        #expect(drop.place == .gap(above: nil, below: first.item, depth: 0))
    }

    // MARK: The favorites row

    /// With one favorite and one pinned tile, the favorites row is above the tiles, and the tiles' own rect no
    /// longer reaches over it. Before the fix the pinned grid's visible rect was the whole scroll area, so every
    /// point in the favorites row read as the tiles.
    @Test func aFavoriteRowAboveTheTilesTakesThePoint() throws {
        let before = Library.shared.snapshot
        let tiles = SidebarView.pinnedTabsAsTiles
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        let profile = Library.shared.profileID(ofSpace: space)
        defer { SidebarView.pinnedTabsAsTiles = tiles; Library.shared.restore(before) }
        _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: space))
        let first = Library.shared.addFavorite(url: URL(string: "https://example.com/fav1")!, title: "Fav 1", in: profile)
        SidebarView.pinnedTabsAsTiles = true
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        refreshCards(controller)
        let sidebar = controller.sidebar
        sidebar.layoutSubtreeIfNeeded()
        let favorites = sidebar.favorites
        let tile = try #require(favorites.tile(for: first.id))
        let point = tile.convert(NSPoint(x: tile.bounds.midX, y: tile.bounds.midY), to: nil)
        let over = controller.listDragOverFavorites(at: point, carrying: TabManager.SplitSide(kind: .tab, inSplit: false))
        #expect(over)
        #expect(favorites.isDropTarget, "the favorites row takes its own point")
        #expect(!sidebar.pinnedTiles.isDropTarget, "the pinned tiles do not reach over it")
        sidebar.layoutSubtreeIfNeeded()
        #expect(controller.listDragOverFavorites(at: point, carrying: TabManager.SplitSide(kind: .tab, inSplit: false)))
        #expect(favorites.isDropTarget, "the same point keeps the favorites row")
        #expect(!sidebar.pinnedTiles.isDropTarget)
        let tab = manager.newTab(url: URL(string: "https://example.com/fav2")!, spaceID: space, select: false)
        controller.listDropOnFavorites([.tab(tab.id)], dragged: .tab(tab.id))
        #expect(Library.shared.favorites(in: profile).count == 2, "a second tab joins by dragging")
    }

    /// With no favorites and tiles on, the top quarter of the pinned row opens the first favorite slot and the
    /// tile's middle still pins there.
    @Test func theEmptyFavoriteSlotSitsAboveThePinnedTile() throws {
        let before = Library.shared.snapshot
        let tiles = SidebarView.pinnedTabsAsTiles
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        let profile = Library.shared.profileID(ofSpace: space)
        defer { SidebarView.pinnedTabsAsTiles = tiles; Library.shared.restore(before) }
        let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: space))
        SidebarView.pinnedTabsAsTiles = true
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        refreshCards(controller)
        let sidebar = controller.sidebar
        sidebar.layoutSubtreeIfNeeded()
        let grid = sidebar.pinnedTiles
        let tile = try #require(grid.tile(for: f.id))
        let frame = tile.convert(tile.bounds, to: nil)
        let side = TabManager.SplitSide(kind: .tab, inSplit: false)
        let top = NSPoint(x: frame.midX, y: frame.maxY - 2)
        #expect(controller.listDragOverFavorites(at: top, carrying: side))
        #expect(sidebar.favorites.isDropTarget, "above the tile is the first favorite's slot")
        #expect(!grid.isDropTarget)
        // The phantom opens the row, and the same point stays the slot: no flicker as the grid grows under it.
        sidebar.layoutSubtreeIfNeeded()
        #expect(controller.listDragOverFavorites(at: top, carrying: side))
        #expect(sidebar.favorites.isDropTarget, "the same point stays the slot once the row is open")
        #expect(!grid.isDropTarget)
        // The tiles are below the open row now: aim at the tile where it is on screen.
        let moved = try #require(grid.tile(for: f.id))
        let movedFrame = moved.convert(moved.bounds, to: nil)
        let middle = NSPoint(x: movedFrame.midX, y: movedFrame.minY + movedFrame.height * 0.4)
        #expect(controller.listDragOverFavorites(at: middle, carrying: side))
        #expect(grid.isDropTarget, "the tile's own middle still pins there")
        #expect(!sidebar.favorites.isDropTarget)
    }

    /// With no favorites and tiles off, the strip between the address and the space's name opens the first favorite
    /// slot. Before the fix a hidden grid took no point at all.
    @Test func withNoFavoritesTheStripAboveTheNameTakesTheFirstFavorite() throws {
        let before = Library.shared.snapshot
        let tiles = SidebarView.pinnedTabsAsTiles
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        defer { SidebarView.pinnedTabsAsTiles = tiles; Library.shared.restore(before) }
        _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: space))
        SidebarView.pinnedTabsAsTiles = false
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        refreshCards(controller)
        let sidebar = controller.sidebar
        sidebar.layoutSubtreeIfNeeded()
        #expect(sidebar.favorites.isHidden)
        let address = sidebar.address.convert(sidebar.address.bounds, to: nil)
        let point = NSPoint(x: address.midX, y: address.minY - 4)
        let over = controller.listDragOverFavorites(at: point, carrying: TabManager.SplitSide(kind: .tab, inSplit: false))
        #expect(over)
        #expect(sidebar.favorites.isDropTarget, "the strip above the space's name takes the first favorite")
        #expect(!sidebar.pinnedTiles.isDropTarget)
        let profile = Library.shared.profileID(ofSpace: space)
        let tab = manager.newTab(url: URL(string: "https://example.com/new")!, spaceID: space, select: false)
        controller.listDropOnFavorites([.tab(tab.id)], dragged: .tab(tab.id))
        #expect(Library.shared.favorites(in: profile).count == 1, "the first favorite lands by dragging")
    }

    // MARK: The insertion lines

    /// A tab from another window set in below an empty folder goes inside it, from the pointer's own place, as the
    /// window the drag started in does (#R11).
    @Test func anExternalTabBelowAnEmptyFolderGoesInsideAtThePointer() throws {
        var tree = PinnedDropFixture()
        let a = tree.page("A")
        let newFolder = tree.folder("New Folder")
        let work = tree.folder("Work", holding: [a])
        let point = try tree.point(in: .folder(newFolder), .below, x: SidebarListView.indent(depth: 1) + 2)
        let carried = SidebarItem.tab(UUID())
        let inside = try #require(tree.snapshot(carrying: carried).drop(at: point, grabbedAt: 0, grabDepth: 0))
        #expect(inside.folder == newFolder)
        #expect(inside.place == .gap(above: .folder(newFolder), below: .folder(work), depth: 1))
        let out = try #require(tree.snapshot(carrying: carried).drop(at: try tree.point(in: .folder(newFolder), .below, x: 0),
                                                                   grabbedAt: 0, grabDepth: 0))
        #expect(out.folder == nil)
    }

    /// A pinned tile carried into a space with no pinned rows draws its line under the space's name (#R20).
    @Test func anEmptyPinnedSectionDrawsItsLineUnderTheName() throws {
        let before = Library.shared.snapshot
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        defer { Library.shared.restore(before) }
        let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: space))
        let empty = Library.shared.addSpace(name: "Line target").id
        let source = TabManager(spaceID: space)
        defer { source.invalidate() }
        let targetManager = TabManager(spaceID: empty)
        defer { targetManager.invalidate() }
        let controller = BrowserWindowController(tabManager: targetManager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        let list = controller.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let window = try #require(controller.window)
        let header = try #require(list.debugRows().first { $0.0 == "header" }?.1)
        let point = NSPoint(x: header.midX, y: header.maxY + 4)
        let screen = window.convertPoint(toScreen: NSPoint(x: point.x, y: window.frame.height - point.y))
        #expect(list.externalHover(at: screen, allowsPinned: true, carrying: .bookmark(f.id)) != nil)
        let line = try #require(list.debugInsertionLineInWindow())
        #expect(abs(line.midY - (header.maxY + Tokens.Sidebar.rowGap / 2)) <= 1.5, "the line sits under the name")
    }

    /// A pinned page set in under D, inside Old, whose faint row still sits after D's block, draws its line above
    /// that faint row, not below it.
    @Test func aLinePastACarriedRowSitsAboveIt() throws {
        let tree = folderLevels(oldOpen: true)
        let e = SidebarItem.bookmark(try tree.pageID("E"))
        let d = SidebarItem.bookmark(try tree.pageID("D"))
        let carriedRow = try tree.row(e)
        let x = SidebarListView.indent(depth: 3) + 1
        let drop = try #require(tree.drop(try tree.point(in: d, .below, x: x), carrying: e, grabbedAt: 0, grabDepth: 0))
        #expect(drop.folder == (try tree.folderID("Old")))
        let line = try #require(tree.snapshot(carrying: e).line(for: drop, rowGap: Tokens.Sidebar.rowGap))
        #expect(line.y < carriedRow.frame.minY, "the line is above the carried row")
        #expect(abs(line.y - (carriedRow.frame.minY - Tokens.Sidebar.rowGap / 2)) <= 0.5)
    }


    // MARK: The favorites row, steady

    /// The row's bar shows entering from the right without crossing the card, and again on the next drag: a stale gap
    /// from the drag before does not swallow it (#R7, #R12).
    @Test func theFavoritesBarShowsBeforeThePointerCrossesTheCard() throws {
        let before = Library.shared.snapshot
        let tiles = SidebarView.pinnedTabsAsTiles
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        let profile = Library.shared.profileID(ofSpace: space)
        defer { SidebarView.pinnedTabsAsTiles = tiles; Library.shared.restore(before) }
        SidebarView.pinnedTabsAsTiles = false
        _ = Library.shared.addFavorite(url: URL(string: "https://example.com/fav1")!, title: "Fav 1", in: profile)
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        refreshCards(controller)
        let sidebar = controller.sidebar
        sidebar.layoutSubtreeIfNeeded()
        let favorites = sidebar.favorites
        let card = try #require(favorites.tileIDs.first.flatMap { favorites.tile(for: $0) })
        let frame = card.convert(card.bounds, to: nil)
        let grid = favorites.convert(favorites.bounds, to: nil)
        let side = TabManager.SplitSide(kind: .tab, inSplit: false)
        let right = NSPoint(x: grid.maxX - 4, y: frame.midY)
        controller.listDragOverFavorites(at: nil, carrying: nil)
        sidebar.layoutSubtreeIfNeeded()
        #expect(controller.listDragOverFavorites(at: right, carrying: side))
        #expect(favorites.isDropTarget)
        #expect(favorites.dropIndex == 1, "entering from the right is the gap after the only card")
        #expect(favorites.debugDropState().contains("barHidden=false"), "the bar shows without touching the card")
        // The next drag entering at the same gap must show it again.
        controller.listDragOverFavorites(at: nil, carrying: nil)
        sidebar.layoutSubtreeIfNeeded()
        #expect(controller.listDragOverFavorites(at: right, carrying: side))
        #expect(favorites.dropIndex == 1)
        #expect(favorites.debugDropState().contains("barHidden=false"))
    }

    /// The empty first-favorite row stays open once entered, so crossing the pinned tiles on the way to it does not
    /// open and shut it under the pointer (#R7).
    @Test func theEmptyFavoriteRowStaysOpenAcrossTheTiles() throws {
        let before = Library.shared.snapshot
        let tiles = SidebarView.pinnedTabsAsTiles
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        defer { SidebarView.pinnedTabsAsTiles = tiles; Library.shared.restore(before) }
        let f = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/f")!, title: "F", to: space))
        SidebarView.pinnedTabsAsTiles = true
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        defer { controller.window?.close() }
        controller.window?.orderFront(nil)
        refreshCards(controller)
        let sidebar = controller.sidebar
        sidebar.layoutSubtreeIfNeeded()
        let grid = sidebar.pinnedTiles
        let favorites = sidebar.favorites
        let tile = try #require(grid.tile(for: f.id))
        let frame = tile.convert(tile.bounds, to: nil)
        let side = TabManager.SplitSide(kind: .tab, inSplit: false)
        let slot = NSPoint(x: frame.midX, y: frame.maxY - 2)
        #expect(controller.listDragOverFavorites(at: slot, carrying: side))
        #expect(favorites.isDropTarget)
        sidebar.layoutSubtreeIfNeeded()
        let openHeight = favorites.frame.height
        #expect(openHeight > FavoritesView.tileHeight)
        // Over the tile, at the place it has moved to: the tile takes the point, and the row stays open so nothing jumps.
        let moved = try #require(grid.tile(for: f.id))
        let movedFrame = moved.convert(moved.bounds, to: nil)
        let middle = NSPoint(x: movedFrame.midX, y: movedFrame.minY + movedFrame.height * 0.4)
        #expect(controller.listDragOverFavorites(at: middle, carrying: side))
        #expect(grid.isDropTarget)
        sidebar.layoutSubtreeIfNeeded()
        #expect(favorites.frame.height == openHeight, "the row does not fold away under the pointer")
        #expect(controller.listDragOverFavorites(at: slot, carrying: side))
        #expect(favorites.isDropTarget)
        sidebar.layoutSubtreeIfNeeded()
        #expect(favorites.frame.height == openHeight)
    }

    /// A tab from the tab list set in below the last child of an open folder goes inside it as its last child,
    /// without a sideways move first. The tab's own indent says nothing about the pinned levels.
    @Test func aTabBelowTheLastChildGoesInsideWithoutCrossing() throws {
        var tree = PinnedDropFixture()
        let a = tree.page("A"), b = tree.page("B"), c = tree.page("C")
        let newFolder = tree.folder("New Folder", holding: [a, b])
        tree.folder("Work", holding: [c])
        let bRow = try tree.row(.bookmark(b))
        let x = SidebarListView.indent(depth: 1)
        let point = NSPoint(x: x, y: bRow.frame.maxY + 1)
        let carried = SidebarItem.tab(UUID())
        let drop = try #require(tree.snapshot(carrying: carried).drop(at: point, grabbedAt: 20, grabDepth: 0,
                                                                pointerLevel: true))
        #expect(drop.folder == newFolder)
        #expect(drop.place == .gap(above: .bookmark(b), below: .folder(try tree.folderID("Work")), depth: 1))
    }

    // MARK: A picked set across windows

    /// Two picked pinned pages dropped in another window's Tabs section become regular tabs there, and their open
    /// pages leave the first window, so no page ends up as a tab in both (#R20 uncovered).
    @Test func pickedPinnedPagesBecomeTabsInAnotherWindowWithoutCopies() throws {
        let before = Library.shared.snapshot
        let space = Library.shared.spaces[0].id
        clearPinned(in: space)
        defer { Library.shared.restore(before) }
        func page(_ title: String) throws -> Bookmark {
            try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/\(title.lowercased())")!, title: title, to: space))
        }
        let l = try page("L"), k = try page("K")
        _ = try #require(Library.shared.addFolder(named: "New Folder", with: [l.id, k.id], in: space))
        let a = TabManager(spaceID: space)
        let b = TabManager(spaceID: space)
        defer { a.invalidate(); b.invalidate() }
        let aw = BrowserWindowController(tabManager: a, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        let bw = BrowserWindowController(tabManager: b, frame: NSRect(x: 900, y: 0, width: 900, height: 700))
        defer { aw.window?.close(); bw.window?.close() }
        aw.window?.orderFront(nil)
        bw.window?.orderFront(nil)
        // Both pinned pages open in the first window.
        for bookmark in [l, k] {
            let tab = Tab(url: bookmark.url, title: bookmark.title, spaceID: space)
            a.adoptBookmarkTab(tab, bookmarkID: bookmark.id)
        }
        #expect(a.tabs(in: space).isEmpty)
        #expect(a.bookmarkTab(for: l.id) != nil)
        let drop = SidebarDrop(section: .tabs, index: 0, folder: nil, place: .gap(above: nil, below: nil, depth: 0))
        _ = bw.listMovePickedToWindow([.bookmark(l.id), .bookmark(k.id)], around: .bookmark(l.id), to: drop, from: aw)
        #expect(Library.shared.bookmark(l.id) == nil)
        #expect(Library.shared.bookmark(k.id) == nil)
        #expect(b.tabs(in: space).map(\.displayTitle) == ["L", "K"])
        #expect(a.tabs(in: space).isEmpty, "the open pages move over; none is left as a tab behind")
        #expect(a.bookmarkTab(for: l.id) == nil)
    }

    /// A folder from another window set in below a shut folder goes inside it at the pointer's level, without the
    /// folder being opened first.
    @Test func anExternalFolderBelowAShutFolderGoesInsideAtThePointer() throws {
        var tree = PinnedDropFixture()
        let a = tree.page("A")
        let newFolder = tree.folder("New Folder", open: false, holding: [])
        let docs = tree.folder("Docs", holding: [a])
        let point = try tree.point(in: .folder(newFolder), .below, x: SidebarListView.indent(depth: 1) + 2)
        let drop = try #require(tree.snapshot(carrying: .folder(docs)).drop(at: point, pointerLevel: true))
        #expect(drop.folder == newFolder)
        #expect(drop.place == .gap(above: .folder(newFolder), below: nil, depth: 1))
    }

    /// A folder dropped in another window's Tabs section opens its pages as regular tabs there and leaves Pinned.
    @Test func aFolderDroppedInAnotherWindowsTabsBecomesTabs() throws {
        let before = Library.shared.snapshot
        let space = Library.shared.spaces[0].id
        defer { Library.shared.restore(before) }
        func page(_ title: String) throws -> Bookmark {
            try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/\(title.lowercased())")!, title: title, to: space))
        }
        let p1 = try page("P1"), p2 = try page("P2")
        let docs = try #require(Library.shared.addFolder(named: "Docs", with: [p1.id, p2.id], in: space))
        let target = Library.shared.addSpace(name: "Folder tab target").id
        let a = TabManager(spaceID: space)
        let b = TabManager(spaceID: target)
        defer { a.invalidate(); b.invalidate() }
        let aw = BrowserWindowController(tabManager: a, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        let bw = BrowserWindowController(tabManager: b, frame: NSRect(x: 900, y: 0, width: 900, height: 700))
        defer { aw.window?.close(); bw.window?.close() }
        aw.window?.orderFront(nil)
        bw.window?.orderFront(nil)
        _ = b.newTab(url: URL(string: "https://example.com/s2")!, spaceID: target, select: false)
        let list = bw.sidebar.list
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let window = try #require(bw.window)
        let newTab = try #require(list.debugRows().first { $0.0 == "newtab" }?.1)
        let screen = window.convertPoint(toScreen: NSPoint(x: newTab.midX, y: window.frame.height - (newTab.maxY + 8)))
        let drop = try #require(list.externalHover(at: screen, allowsPinned: true, carrying: .folder(docs.id)))
        #expect(drop.section == .tabs, "a folder over the Tabs section is a tabs drop")
        #expect(list.debugInsertionLineInWindow() != nil, "the line shows in the Tabs section")
        _ = bw.listMovePickedToWindow([.folder(docs.id)], around: .folder(docs.id), to: drop, from: aw)
        #expect(Library.shared.folder(docs.id) == nil, "the folder leaves Pinned")
        let titles = b.tabs(in: target).map(\.displayTitle)
        #expect(titles.contains("P1") && titles.contains("P2"))
        #expect(titles.firstIndex(of: "P1")! < titles.firstIndex(of: "P2")!, "the pages keep the folder's order")
        #expect(Library.shared.bookmarks(in: target).isEmpty, "nothing is left pinned in the target space")
        #expect(a.tabs(in: space).isEmpty)
    }

}

extension SidebarPostTestFixTests {
    /// At the gap below Docs' block, sliding right past half a step goes inside Docs, after its last child Old.
    @Test func belowTheDocsBlockPastHalfAStepGoesInsideDocs() throws {
        let tree = folderLevels()
        let e = SidebarItem.bookmark(try tree.pageID("E"))
        let old = SidebarItem.folder(try tree.folderID("Old"))
        let docsID = try tree.folderID("Docs")
        let point = try tree.point(in: old, .below, x: SidebarListView.indent(depth: 2) + 2)
        let drop = try #require(tree.drop(point, carrying: e, grabbedAt: 0, grabDepth: 0))
        #expect(drop.folder == docsID, "the gap is inside Docs at its child level")
        guard case .gap(_, _, let depth) = drop.place else {
            Issue.record("a gap, not \(drop.place)")
            return
        }
        #expect(depth == 2)
        let line = try #require(tree.snapshot(carrying: e).line(for: drop, rowGap: Tokens.Sidebar.rowGap))
        #expect(line.depth == 2, "the short line is at Docs' child level")
    }
}

extension SidebarPostTestFixTests {
    /// At the gap below the shut Old, sliding right goes inside Old, above its first child.
    @Test func belowOldPastHalfAStepGoesInsideOld() throws {
        let tree = folderLevels()
        let e = SidebarItem.bookmark(try tree.pageID("E"))
        let old = SidebarItem.folder(try tree.folderID("Old"))
        let oldID = try tree.folderID("Old")
        let point = try tree.point(in: old, .below, x: SidebarListView.indent(depth: 3) + 2)
        let drop = try #require(tree.drop(point, carrying: e, grabbedAt: 0, grabDepth: 0))
        #expect(drop.folder == oldID, "the gap is inside Old at its child level")
        guard case .gap(_, _, let depth) = drop.place else {
            Issue.record("a gap, not \(drop.place)")
            return
        }
        #expect(depth == 3)
        let line = try #require(tree.snapshot(carrying: e).line(for: drop, rowGap: Tokens.Sidebar.rowGap))
        #expect(line.depth == 3)
    }
}

extension SidebarPostTestFixTests {
    /// A tab or a folder dragged below the shut Old slides right inside Old too, not only after Docs.
    @Test func belowOldTheShortLineTakesATabOrFolderInsideOld() throws {
        let tree = folderLevels()
        let old = SidebarItem.folder(try tree.folderID("Old"))
        let oldID = try tree.folderID("Old")
        let point = try tree.point(in: old, .below, x: SidebarListView.indent(depth: 3) + 2)
        let tab = SidebarItem.tab(UUID())
        let byTab = try #require(tree.snapshot(carrying: tab).drop(at: point, pointerLevel: true))
        #expect(byTab.folder == oldID)
        #expect(byTab.place == .gap(above: old, below: .bookmark(try tree.pageID("E")), depth: 3))
        let folder = SidebarItem.folder(UUID())
        let byFolder = try #require(tree.drop(point, carrying: folder, grabbedAt: 0, grabDepth: 0))
        #expect(byFolder.folder == oldID)
        #expect(byFolder.place == .gap(above: old, below: .bookmark(try tree.pageID("E")), depth: 3))
    }
}
