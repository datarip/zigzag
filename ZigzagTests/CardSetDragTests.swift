import AppKit
import Testing
@testable import Zigzag

/// A picked card set drags as one stack, lands whole on the tiles, the pinned rows, the tabs and another
/// window's grids, and takes one undo. PR 11, option A.
@MainActor
struct CardSetDragTests {
    private func withLibrary(_ body: () throws -> Void) rethrows {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        try body()
    }

    private func click(_ flags: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: flags, timestamp: 0,
                           windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func window(_ manager: TabManager, at x: CGFloat = 0) -> BrowserWindowController {
        let frame = NSRect(x: x, y: 0, width: 640, height: 620)
        let controller = BrowserWindowController(tabManager: manager, frame: frame)
        controller.window?.setFrame(frame, display: false)
        controller.window?.orderFront(nil)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
        return controller
    }

    private func screenPoint(_ topLeft: NSPoint, in window: NSWindow) -> NSPoint {
        window.convertPoint(toScreen: NSPoint(x: topLeft.x, y: window.frame.height - topLeft.y))
    }

    private func rows(_ list: SidebarListView) -> [String: NSRect] {
        Dictionary(uniqueKeysWithValues: list.debugRows().map { ($0.0, $0.1) })
    }

    private func favorite(_ title: String, in profile: UUID) -> Bookmark {
        Library.shared.addFavorite(url: URL(string: "https://example.com/\(title.lowercased())")!, title: title, in: profile)
    }

    private func tab(_ title: String, _ path: String, in space: UUID, of manager: TabManager) -> Tab {
        let tab = Tab(url: URL(string: "https://example.com/\(path)")!, title: title, spaceID: space)
        manager.adopt([tab], in: space)
        return tab
    }

    private func pick(_ grid: FavoritesView, _ ids: [UUID]) throws {
        for (i, id) in ids.enumerated() {
            let tile = try #require(grid.tile(for: id) as? FavoriteTile)
            tile.onClick?(click(i == 0 ? .command : .command.union(.shift)))
        }
        grid.draggingIDs = grid.markedIDs
    }

    /// Waits for `condition` on the main actor, then returns whether it held. Fixed sleeps hide a moving window. This
    /// waits for the state the test needs and reports the state it found.
    private func until(_ seconds: Double = 6, _ condition: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }

    @Test func aPickedFavoriteSetDragsAsOneStack() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<3).map { favorite("F\($0)", in: profile) }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let grid = controller.sidebar.favorites
            try pick(grid, favorites.map(\.id))
            #expect(grid.markedIDs == favorites.map(\.id))
            #expect(grid.draggingIDs == favorites.map(\.id))
            let stack = try #require(FavoritesView.carriedStack(count: grid.draggingIDs.count))
            #expect(stack.total == 3)
        }
    }

    @Test func aPickedPinnedTileSetDragsAsOneStack() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let pins = (0..<3).map {
                Library.shared.addBookmark(url: URL(string: "https://example.com/p\($0)")!, title: "P\($0)", to: space)!
            }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.pinnedTiles
            try pick(grid, pins.map(\.id))
            #expect(grid.markedIDs == pins.map(\.id))
            let stack = try #require(FavoritesView.carriedStack(count: grid.draggingIDs.count))
            #expect(stack.total == 3)
        }
    }

    /// One favorite is one picked row: its carried copy shows "1", not no badge at all.
    @Test func aSingleFavoriteCardShowsOne() throws {
        let stack = try #require(FavoritesView.carriedStack(count: 1), "a single favorite still carries a stack")
        #expect(stack.total == 1)
        #expect(CarriedCopy.stackText(for: stack) == "1")
    }

    /// One pinned tile is one picked row: its carried copy shows "1", not no badge at all.
    @Test func aSinglePinnedTileShowsOne() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/p0")!, title: "P0", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.pinnedTiles
            #expect(grid.tileIDs.count == 1, "the one pin is the grid's one tile")
            let stack = try #require(FavoritesView.carriedStack(count: grid.tileIDs.count), "a single tile still carries a stack")
            #expect(stack.total == 1)
            #expect(CarriedCopy.stackText(for: stack) == "1")
        }
    }

    /// The badge is a count and nothing else: the total of every carried item, no noun, no breakdown and no "+".
    @Test func aCarriedSetsBadgeSaysHowManyAreInIt() {
        func text(_ total: Int) -> String {
            CarriedCopy.stackText(for: .init(total: total))
        }
        #expect(text(1) == "1")
        #expect(text(2) == "2", "two items read as their number")
        #expect(text(5) == "5", "five items read as their number")
        #expect(text(6) == "6", "six items read as their number")
        // Two folders and fourteen tabs: the badge counts every item and says only "16".
        #expect(text(16) == "16")
        for total in [1, 2, 5, 6, 16, 128] {
            let shown = text(total)
            #expect(shown.allSatisfy { !$0.isLetter }, "the badge says no noun, actual \(shown)")
            #expect(!shown.contains("+"), "the badge has no breakdown, actual \(shown)")
        }
    }

    /// The badge keeps one width on a row and a card, fits three digits, and does not grow when the copy changes shape.
    @Test func aCarriedCountKeepsOneSizeOnRowsAndCards() throws {
        let appearance = try #require(NSAppearance(named: .aqua))
        func copy(of size: NSSize, total: Int, alternate: NSSize? = nil) -> CarriedCopy {
            let alt: (view: NSView, size: NSSize, grab: NSPoint, radius: CGFloat)? = alternate.map {
                (view: NSView(), size: $0, grab: .zero, radius: 6)
            }
            return CarriedCopy(picture: nil, size: size, grab: .zero, at: .zero, appearance: appearance, ground: nil,
                               radius: 6, stack: .init(total: total), alternate: alt)
        }
        let row = copy(of: NSSize(width: 400, height: 34), total: 1, alternate: NSSize(width: 240, height: 90))
        let card = copy(of: NSSize(width: 240, height: 90), total: 1, alternate: NSSize(width: 400, height: 34))
        let rowWidth = try #require(row.debugStackBadgeFrame).width
        let cardWidth = try #require(card.debugStackBadgeFrame).width
        #expect(rowWidth == cardWidth, "a row and a card show the same width")
        #expect(rowWidth >= 40, "room for three digits")
        let three = copy(of: NSSize(width: 240, height: 90), total: 128)
        let threeWidth = try #require(three.debugStackBadgeFrame).width
        #expect(threeWidth <= rowWidth, "three digits fit the same pill")
        row.showsAlternate = true
        let rowShaped = try #require(row.debugStackBadgeFrame).width
        row.showsAlternate = false
        let cardShaped = try #require(row.debugStackBadgeFrame).width
        #expect(rowShaped == rowWidth && cardShaped == rowWidth, "changing shape does not grow the pill")
    }

    @Test func pickedFavoriteCardsReorderAsOneSet() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<3).map { favorite("F\($0)", in: profile) }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let grid = controller.sidebar.favorites
            try pick(grid, [favorites[1].id, favorites[2].id])
            grid.onReorderSet?([favorites[1].id, favorites[2].id], 0)
            #expect(Library.shared.favoriteTiles(in: profile).map(\.0.id) == [favorites[1].id, favorites[2].id, favorites[0].id])
            controller.sidebarUndo.undo()
            #expect(Library.shared.favoriteTiles(in: profile).map(\.0.id) == favorites.map(\.id))
            #expect(controller.cardPick.ids.isEmpty, "undo lets the card marks go")
            #expect(grid.markedIDs.isEmpty)
        }
    }

    @Test func aCardSetShowsItsLineOnAnotherWindowsList() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = favorite("F", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "Pin", to: space))
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let row = try #require(target.sidebar.list.debugRows().first { $0.0.hasPrefix("pin:") }?.1)
            let point = screenPoint(NSPoint(x: row.midX, y: row.midY), in: try #require(target.window))
            let grid = source.sidebar.favorites
            grid.draggingIDs = [favorite.id]
            _ = grid.onDragMove?(favorite, point)
            #expect(target.sidebar.list.externalDropTarget != nil, "the target list resolves a place")
            #expect(target.sidebar.list.debugInsertionLineInWindow() != nil, "the line shows in the target list")
            _ = pin
        }
    }

    @Test func aCarriedFavoriteShowsItsLineOnAnotherWindowsList() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = favorite("F", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "Pin", to: space))
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let row = try #require(target.sidebar.list.debugRows().first { $0.0.hasPrefix("pin:") }?.1)
            let targetPoint = screenPoint(NSPoint(x: row.midX, y: row.midY), in: try #require(target.window))
            let card = try #require(source.sidebar.favorites.tile(for: favorite.id) as? FavoriteTile)
            let sourceWindow = try #require(source.window)
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown,
                                                      location: card.convert(NSPoint(x: card.bounds.midX, y: card.bounds.midY), to: nil),
                                                      modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                      windowNumber: sourceWindow.windowNumber,
                                                      context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(card.onDragStart?(down) == true)
            finger.move(to: targetPoint)
            #expect(target.sidebar.list.externalDropTarget != nil, "the target list resolves a place for a carried card")
            #expect(target.sidebar.list.debugInsertionLineInWindow() != nil, "the line shows for a carried card")
            finger.release(at: targetPoint)
            #expect(Library.shared.spaceID(ofBookmark: favorite.id) == space)
            _ = pin
        }
    }

    @Test func aCarriedFavoriteSetShowsItsLineOnAnotherWindowsList() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<2).map { favorite("F\($0)", in: profile) }
            _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "Pin", to: space))
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let row = try #require(target.sidebar.list.debugRows().first { $0.0.hasPrefix("pin:") }?.1)
            let targetPoint = screenPoint(NSPoint(x: row.midX, y: row.midY), in: try #require(target.window))
            for favorite in favorites {
                let card = try #require(source.sidebar.favorites.tile(for: favorite.id) as? FavoriteTile)
                card.onClick?(click(.command))
            }
            let card = try #require(source.sidebar.favorites.tile(for: favorites[0].id) as? FavoriteTile)
            let sourceWindow = try #require(source.window)
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown,
                                                      location: card.convert(NSPoint(x: card.bounds.midX, y: card.bounds.midY), to: nil),
                                                      modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                      windowNumber: sourceWindow.windowNumber,
                                                      context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(card.onDragStart?(down) == true)
            finger.move(to: targetPoint)
            #expect(target.sidebar.list.externalDropTarget != nil, "the target list resolves a place for a carried set")
            #expect(target.sidebar.list.debugInsertionLineInWindow() != nil, "the line shows for a carried set")
            finger.release(at: targetPoint)
        }
    }

    @Test func aCardSetShowsItsBarOnPinnedTiles() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<2).map { favorite("F\($0)", in: profile) }
            _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "Pin", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let tiles = controller.sidebar.pinnedTiles
            let pin = try #require(tiles.tileIDs.first)
            let tile = try #require(tiles.tile(for: pin))
            let point = controller.window!.convertPoint(toScreen: tile.convert(NSPoint(x: 2, y: tile.bounds.midY), to: nil))
            let grid = controller.sidebar.favorites
            grid.draggingIDs = favorites.map(\.id)
            _ = grid.onDragMove?(favorites[0], point)
            #expect(tiles.isDropTarget, "the tile row takes the set")
            #expect(!tiles.debugDropState().contains("barHidden=true"), "the tile bar shows: \(tiles.debugDropState())")
        }
    }

    @Test func aPickedCardSetLandsBetweenWideColumns() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<12).map { favorite("Wide \($0)", in: profile) }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let grid = controller.sidebar.favorites
            grid.columnsOverride = 6
            controller.sidebar.layoutSubtreeIfNeeded()
            try pick(grid, Array(favorites.prefix(2)).map(\.id))
            let tiles = try favorites.map { try #require(grid.tile(for: $0.id) as? FavoriteTile) }
            // Six to a row: the fifth and sixth cards share the first row, and the seventh starts the second.
            let firstRow = tiles.filter { $0.frame.minY == tiles[0].frame.minY }
            #expect(firstRow.count == 6)
            #expect(tiles[6].frame.minY > tiles[0].frame.minY)
            // Carried over the gap before the sixth card, the set lands between columns five and six.
            let point = NSPoint(x: tiles[5].frame.minX - Tokens.Sidebar.favoriteGap / 2, y: tiles[5].frame.midY)
            grid.debugAim(at: point, carrying: nil, moving: nil, multiple: true)
            #expect(grid.dropIndex == 5)
            #expect(!grid.debugDropState().contains("barHidden=true"), "the wide grid shows the bar: \(grid.debugDropState())")
        }
    }

    @Test func aMixedCardSetLandsOnAnotherWindowsPins() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = favorite("F", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "Pin", to: space))
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            _ = targetManager.newTab(url: URL(string: "https://example.com/target-tab")!, spaceID: space, select: false)
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let row = try #require(target.sidebar.list.debugRows().first { $0.0.hasPrefix("tab:") }?.1)
            let targetPoint = screenPoint(NSPoint(x: row.midX, y: row.midY), in: try #require(target.window))
            let fCard = try #require(source.sidebar.favorites.tile(for: favorite.id) as? FavoriteTile)
            let pCard = try #require(source.sidebar.pinnedTiles.tile(for: pin.id) as? FavoriteTile)
            fCard.onClick?(click(.command))
            pCard.onClick?(click(.command))
            let sourceWindow = try #require(source.window)
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown,
                                                      location: fCard.convert(NSPoint(x: fCard.bounds.midX, y: fCard.bounds.midY), to: nil),
                                                      modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                      windowNumber: sourceWindow.windowNumber,
                                                      context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(fCard.onDragStart?(down) == true)
            finger.move(to: targetPoint)
            #expect(target.sidebar.list.externalDropTarget != nil, "a mixed set resolves a place")
            #expect(target.sidebar.list.debugInsertionLineInWindow() != nil, "a mixed set shows its line")
            finger.release(at: targetPoint)
            #expect(!Library.shared.isFavorite(favorite.id), "the favourite lands as a tab")
            #expect(targetManager.tabs(in: space).contains { $0.displayTitle == "F" })
        }
    }

    @Test func aCardSetMovesToAnotherWindowsSpace() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let targetProfile = Library.shared.addProfile(name: "Card space target profile")
            let other = Library.shared.addSpace(name: "Card space target", profile: targetProfile.id).id
            let profile = Library.shared.profileID(ofSpace: personal)
            let favorite = favorite("F", in: profile)
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            target.moveCardSet([.bookmark(favorite.id)], toSpace: other, from: source)
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            sheets.first?.debugConfirm()
            #expect(Library.shared.profileID(ofFavorite: favorite.id) == targetProfile.id)
            #expect(Library.shared.favoriteTiles(in: targetProfile.id).contains { $0.0.id == favorite.id })
            #expect(targetManager.tabs(in: other).isEmpty, "a favorite is not turned into a tab")
            target.sidebarUndo.undo()
            #expect(Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.profileID(ofFavorite: favorite.id) == profile)
        }
    }

    @Test func aCarriedFavoriteSetLandsOnAnotherProfilesFavorites() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let personalProfile = Library.shared.profileID(ofSpace: personal)
            let profile = Library.shared.addProfile(name: "Card target")
            let other = Library.shared.addSpace(name: "Card target space", profile: profile.id).id
            let favorites = (0..<2).map { favorite("F\($0)", in: personalProfile) }
            let targetFav = try #require(Library.shared.addFavorite(url: URL(string: "https://example.com/target")!, title: "Target", in: profile.id) as Bookmark?)
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            for favorite in favorites {
                let card = try #require(source.sidebar.favorites.tile(for: favorite.id) as? FavoriteTile)
                card.onClick?(click(.command))
            }
            let card = try #require(source.sidebar.favorites.tile(for: favorites[0].id) as? FavoriteTile)
            let sourceWindow = try #require(source.window)
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown,
                                                      location: card.convert(NSPoint(x: card.bounds.midX, y: card.bounds.midY), to: nil),
                                                      modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                      windowNumber: sourceWindow.windowNumber,
                                                      context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            let targetCard = try #require(target.sidebar.favorites.tile(for: targetFav.id))
            let targetPoint = try #require(target.window).convertPoint(toScreen: targetCard.convert(
                NSPoint(x: 2, y: targetCard.bounds.midY), to: nil))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(card.onDragStart?(down) == true)
            finger.move(to: targetPoint)
            #expect(target.sidebar.favorites.isDropTarget, "the target favourites grid takes the set")
            #expect(target.sidebar.list.debugInsertionLine == nil,
                    "no list line beside the favourites bar: \(String(describing: target.sidebar.list.debugInsertionLine))")
            #expect(!target.sidebar.favorites.debugDropState().contains("barHidden=true"),
                    "the favourites bar shows: \(target.sidebar.favorites.debugDropState())")
            finger.release(at: targetPoint)
            #expect(target.sidebar.favorites.debugDropState().contains("barHidden=true"), "the bar goes on release")
            #expect(target.sidebar.list.debugInsertionLine == nil, "the list line goes on release")
            #expect(source.cardPick.ids.isEmpty, "the moved cards let their marks go")
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            sheets.first?.debugConfirm()
            #expect(favorites.allSatisfy { Library.shared.profileID(ofFavorite: $0.id) == profile.id })
        }
    }

    @Test func aCarriedPinnedSetLandsOnAnotherSpaceTiles() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Tile space target").id
            let pins = (0..<2).map {
                Library.shared.addBookmark(url: URL(string: "https://example.com/from\($0)")!, title: "From\($0)", to: personal)!
            }
            let targetPin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/to")!, title: "To", to: other))
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            source.reloadPinnedTiles(); target.reloadPinnedTiles()
            source.sidebar.layoutSubtreeIfNeeded(); target.sidebar.layoutSubtreeIfNeeded()
            for pin in pins {
                let card = try #require(source.sidebar.pinnedTiles.tile(for: pin.id) as? FavoriteTile)
                card.onClick?(click(.command))
            }
            let card = try #require(source.sidebar.pinnedTiles.tile(for: pins[0].id) as? FavoriteTile)
            let sourceWindow = try #require(source.window)
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown,
                                                      location: card.convert(NSPoint(x: card.bounds.midX, y: card.bounds.midY), to: nil),
                                                      modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                      windowNumber: sourceWindow.windowNumber,
                                                      context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            let targetCard = try #require(target.sidebar.pinnedTiles.tile(for: targetPin.id))
            let targetPoint = try #require(target.window).convertPoint(toScreen: targetCard.convert(
                NSPoint(x: 2, y: targetCard.bounds.midY), to: nil))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(card.onDragStart?(down) == true)
            finger.move(to: targetPoint)
            #expect(target.sidebar.pinnedTiles.isDropTarget, "the target tile row takes the set")
            #expect(target.sidebar.list.debugInsertionLine == nil,
                    "no list line beside the tile bar: \(String(describing: target.sidebar.list.debugInsertionLine))")
            #expect(!target.sidebar.pinnedTiles.debugDropState().contains("barHidden=true"),
                    "the tile bar shows: \(target.sidebar.pinnedTiles.debugDropState())")
            let listPoint = try #require(target.window).convertPoint(toScreen: target.sidebar.list.convert(
                NSPoint(x: 30, y: target.sidebar.list.bounds.midY), to: nil))
            finger.move(to: listPoint)
            #expect(target.sidebar.pinnedTiles.debugDropState().contains("barHidden=true"),
                    "the tile bar goes when the list takes the pointer: \(target.sidebar.pinnedTiles.debugDropState())")
            #expect(target.sidebar.list.debugInsertionLine != nil, "the list line shows")
            finger.move(to: targetPoint)
            #expect(target.sidebar.list.debugInsertionLine == nil, "the list line goes when the tiles take the pointer")
            #expect(!target.sidebar.pinnedTiles.debugDropState().contains("barHidden=true"),
                    "the tile bar returns: \(target.sidebar.pinnedTiles.debugDropState())")
            finger.release(at: targetPoint)
            #expect(target.sidebar.pinnedTiles.debugDropState().contains("barHidden=true"), "the tile bar goes on release")
            #expect(target.sidebar.list.debugInsertionLine == nil, "the list line goes on release")
            #expect(pins.allSatisfy { Library.shared.spaceID(ofBookmark: $0.id) == other })
        }
    }

    @Test func aPickedPinnedTileSetNeverOffersASplit() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let pins = (0..<3).map {
                Library.shared.addBookmark(url: URL(string: "https://example.com/p\($0)")!, title: "P\($0)", to: space)!
            }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.pinnedTiles
            let a = try #require(grid.tile(for: pins[0].id) as? FavoriteTile)
            let b = try #require(grid.tile(for: pins[1].id) as? FavoriteTile)
            let middle = b.convert(NSPoint(x: b.bounds.midX, y: b.bounds.midY), to: grid)
            let carried = TabManager.SplitSide(kind: .pinned, inSplit: false)
            // One card still offers the split on the tile's middle.
            grid.debugAim(at: middle, carrying: carried, moving: a, multiple: false)
            #expect(grid.splitTarget?.id == pins[1].id)
            // A picked set never does: it takes the gap on the tile's near side instead.
            grid.debugSetDrop(nil)
            grid.debugAim(at: middle, carrying: carried, moving: a, multiple: true)
            #expect(grid.splitTarget == nil, "a set never shows a split ring")
            #expect(grid.dropIndex == 1)
        }
    }

    @Test func aMultiFavoriteSetShowsNoSplitOnATile() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<2).map { favorite("F\($0)", in: profile) }
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g")!, title: "G", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let tile = try #require(controller.sidebar.pinnedTiles.tile(for: g.id))
            let point = controller.window!.convertPoint(toScreen: tile.convert(NSPoint(x: tile.bounds.midX, y: tile.bounds.midY), to: nil))
            let grid = controller.sidebar.favorites
            grid.draggingIDs = favorites.map(\.id)
            _ = grid.onDragMove?(favorites[0], point)
            #expect(controller.sidebar.pinnedTiles.splitTarget == nil, "two cards never offer a split")
            // One card still does.
            controller.sidebar.pinnedTiles.isDropTarget = false
            grid.draggingIDs = [favorites[0].id]
            _ = grid.onDragMove?(favorites[0], point)
            #expect(controller.sidebar.pinnedTiles.splitTarget?.id == g.id)
        }
    }

    @Test func aFavoriteAndPinnedCardDragTogetherOntoATile() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = favorite("F", in: profile)
            let g = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/g")!, title: "G", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let tiles = controller.sidebar.pinnedTiles
            let favorites = controller.sidebar.favorites
            let fCard = try #require(favorites.tile(for: favorite.id) as? FavoriteTile)
            let gCard = try #require(tiles.tile(for: g.id) as? FavoriteTile)
            fCard.onClick?(click(.command))
            gCard.onClick?(click(.command))
            #expect(controller.cardPick.ids == [favorite.id, g.id])
            favorites.draggingIDs = [favorite.id]
            let point = controller.window!.convertPoint(toScreen: gCard.convert(NSPoint(x: gCard.bounds.midX, y: gCard.bounds.midY), to: nil))
            _ = favorites.onDragMove?(favorite, point)
            #expect(tiles.splitTarget == nil, "the whole set never offers a split")
            _ = favorites.onDrop?(favorite, point)
            #expect(!Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmarks(in: space).contains { $0.id == favorite.id })
            #expect(Library.shared.bookmarks(in: space).contains { $0.id == g.id })
        }
    }

    @Test func pickedCardsLandOnPinnedRowsAsOneUndo() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<3).map { favorite("F\($0)", in: profile) }
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/a")!, title: "A", to: space))
            let b = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/b")!, title: "B", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let frames = rows(list)
            let rowA = try #require(frames["pin:A"]), rowB = try #require(frames["pin:B"])
            let point = screenPoint(NSPoint(x: rowA.midX, y: rowA.minY + 2), in: try #require(controller.window))
            let grid = controller.sidebar.favorites
            try pick(grid, favorites.map(\.id))
            let dropped = grid.onDrop?(favorites[0], point)
            #expect(dropped?.handled == true)
            // Every card is a pinned row now, above A, in grid order.
            #expect(favorites.allSatisfy { !Library.shared.isFavorite($0.id) })
            let order = Library.shared.bookmarks(in: space).map(\.id)
            #expect(Array(order.prefix(3)) == favorites.map(\.id))
            #expect(order.dropFirst(3).prefix(2) == [a.id, b.id])
            // One undo puts the three cards back and takes the pins away.
            controller.sidebarUndo.undo()
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) })
            #expect(Library.shared.bookmarks(in: space).map(\.id) == [a.id, b.id])
        }
    }

    @Test func pickedCardsBecomeTabsInOrder() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = [favorite("One", in: profile), favorite("Two", in: profile)]
            let manager = TabManager(spaceID: space)
            let existing = manager.newTab(url: URL(string: "https://example.com/existing")!, spaceID: space, select: false)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let tabRow = try #require(rows(list).keys.first { $0.hasPrefix("tab:") }.flatMap { rows(list)[$0] })
            let point = screenPoint(NSPoint(x: tabRow.midX, y: tabRow.midY), in: try #require(controller.window))
            let grid = controller.sidebar.favorites
            try pick(grid, favorites.map(\.id))
            _ = grid.onDrop?(favorites[0], point)
            #expect(favorites.allSatisfy { !Library.shared.isFavorite($0.id) })
            let titles = manager.tabs(in: space).map(\.displayTitle)
            #expect(titles.contains("One") && titles.contains("Two"))
            #expect(titles.firstIndex(of: "One")! < titles.firstIndex(of: "Two")!)
            #expect(titles.contains(existing.displayTitle))
        }
    }

    @Test func pickedCardsMoveToAnotherWindowsFavorites() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<3).map { favorite("F\($0)", in: profile) }
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            target.sidebar.favorites.isDropTarget = true
            target.sidebar.favorites.debugSetDrop(0)
            _ = target.takeCardSet(favorites.map { .bookmark($0.id) }, from: source, at: .zero)
            let order = Library.shared.favoriteTiles(in: profile).map(\.0.id)
            #expect(Array(order.prefix(3)) == favorites.map(\.id))
        }
    }

    @Test func pickedTilesMoveToAnotherWindowsPinnedTiles() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let lead = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/lead")!, title: "Lead", to: space))
            let pins = (0..<3).map {
                Library.shared.addBookmark(url: URL(string: "https://example.com/p\($0)")!, title: "P\($0)", to: space)!
            }
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            source.reloadPinnedTiles(); target.reloadPinnedTiles()
            source.sidebar.layoutSubtreeIfNeeded(); target.sidebar.layoutSubtreeIfNeeded()
            target.sidebar.pinnedTiles.isDropTarget = true
            target.sidebar.pinnedTiles.debugSetDrop(0)
            _ = target.takeCardSet(pins.map { .bookmark($0.id) }, from: source, at: .zero)
            #expect(Array(Library.shared.bookmarks(in: space).map(\.id).prefix(3)) == pins.map(\.id))
            #expect(Library.shared.bookmarks(in: space).map(\.id).last == lead.id)
        }
    }

    @Test func aPinnedSplitCountsAsOneCard() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/a")!, title: "A", to: space))
            let b = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/b")!, title: "B", to: space))
            let c = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/c")!, title: "C", to: space))
            Library.shared.joinPinned(b.id, beside: a.id, onRight: true)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.pinnedTiles
            #expect(grid.tileIDs == [a.id, c.id])
            grid.onReorderSet?([a.id], 2)
            #expect(Library.shared.bookmarks(in: space).map(\.id) == [c.id, a.id, b.id])
        }
    }

    @Test func pickedCardsAcrossProfilesAskOnceAndUndoOnce() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let personalProfile = Library.shared.profileID(ofSpace: personal)
            let profile = Library.shared.addProfile(name: "Card set other")
            let other = Library.shared.addSpace(name: "Card set other space", profile: profile.id).id
            let favorites = [favorite("One", in: personalProfile), favorite("Two", in: personalProfile)]
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            target.sidebar.favorites.isDropTarget = true
            target.sidebar.favorites.debugSetDrop(0)
            _ = target.takeCardSet(favorites.map { .bookmark($0.id) }, from: source, at: .zero)
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            sheets.first?.debugConfirm()
            #expect(Array(Library.shared.favorites(in: profile.id).map(\.id).prefix(2)) == favorites.map(\.id))
            // One undo in the target puts both back in the first profile.
            target.sidebarUndo.undo()
            #expect(Array(Library.shared.favorites(in: personalProfile).map(\.id).suffix(2)) == favorites.map(\.id))
            #expect(Library.shared.favorites(in: profile.id).isEmpty)
                    }
    }

    @Test func aPrivateWindowNeitherTakesNorGivesPickedCards() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = [favorite("One", in: profile), favorite("Two", in: profile)]
            let normalManager = TabManager(spaceID: space)
            let privateManager = TabManager(spaceID: space, isPrivate: true)
            defer { normalManager.invalidate(); privateManager.invalidate() }
            let normal = window(normalManager, at: 0)
            let secret = window(privateManager, at: 700)
            defer { normal.window?.close(); secret.window?.close() }
            // A normal window's picked cards do not land in the private one.
            secret.sidebar.favorites.isDropTarget = true
            #expect(secret.takeCardSet(favorites.map { .bookmark($0.id) }, from: normal, at: .zero) == nil)
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) })
            // The private one gives none either.
            secret.sidebar.favorites.draggingIDs = favorites.map(\.id)
            let dropped = secret.sidebar.favorites.onDrop?(favorites[0], .zero)
            #expect(dropped?.handled != true)
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) })
        }
    }

    // MARK: Follow-up after the first manual pass

    private func menuItem(_ title: String, in menu: NSMenu) -> NSMenuItem? {
        menu.items.first { $0.title == title }
    }

    private func choose(_ item: NSMenuItem) {
        (item.representedObject as? SidebarMenus.Handler)?.run()
    }

    private func rgba(_ color: NSColor, in appearance: NSAppearance) -> [CGFloat] {
        var c = color
        appearance.performAsCurrentDrawingAppearance { c = color.usingColorSpace(.sRGB) ?? color }
        return [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent]
    }

    private func rgba(_ color: CGColor?) -> [CGFloat] {
        let c = color.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) } ?? .clear
        return [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent]
    }

    private func close(_ a: [CGFloat], _ b: [CGFloat]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) < 0.01 } }

    /// A window with a tree taller than its room: `tabs` regular tabs.
    private func tallWindow(_ manager: TabManager, tabs: Int, height: CGFloat = 520) throws -> (BrowserWindowController, NSWindow) {
        _ = (0..<tabs).map {
            manager.newTab(url: URL(string: "https://example.com/scroll/\($0)")!, spaceID: manager.currentSpaceID, select: false)
        }
        let controller = window(manager)
        let window = try #require(controller.window)
        window.setFrame(NSRect(x: 0, y: 0, width: 640, height: height), display: false)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
        return (controller, window)
    }

    /// Starts the card's own drag and returns the finger that drives it.
    private func beginCardDrag(_ grid: FavoritesView, _ id: UUID) throws -> TouchCarry {
        let card = try #require(grid.tile(for: id) as? FavoriteTile)
        let window = try #require(card.window)
        let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown,
                                                  location: card.convert(NSPoint(x: card.bounds.midX, y: card.bounds.midY), to: nil),
                                                  modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                                  clickCount: 1, pressure: 1))
        let finger = TouchCarry()
        TouchCarry.starting = finger
        #expect(card.onDragStart?(down) == true)
        return finger
    }

    private func point(_ row: NSRect, x: CGFloat? = nil, y: CGFloat? = nil, in window: NSWindow) -> NSPoint {
        screenPoint(NSPoint(x: x ?? row.midX, y: y ?? row.midY), in: window)
    }


    @Test func aPickedSplitGoesBesideTheRowItFollows() {
        let fa = UUID(), s1 = UUID(), s2 = UUID(), article = UUID(), a = UUID()
        let place = PinnedPlace(pages: [fa, article, a, s1, s2], folders: [],
                                splits: [PinnedSplit(left: s1, right: s2)])
        let drop = SidebarDrop(section: .bookmarks, index: 0, folder: nil,
                               place: .gap(above: nil, below: nil, depth: 0))
        let moved = place.moved([.bookmark(fa), .bookmark(s1), .bookmark(article), .bookmark(a)],
                                around: .bookmark(fa), to: drop)
        #expect(moved?.pages == [fa, s1, s2, article, a], "actual \(String(describing: moved?.pages))")
    }

    @Test func aPickedSetIntoAnEmptyFolderKeepsSidebarOrder() {
        let fa = UUID(), s1 = UUID(), s2 = UUID(), article = UUID(), a = UUID(), e = UUID(), away = UUID()
        var folder = BookmarkFolder(name: "Away")
        folder.id = away
        let place = PinnedPlace(pages: [fa, s1, s2, article, a, e], folders: [folder],
                                splits: [PinnedSplit(left: s1, right: s2)])
        let drop = SidebarDrop(section: .bookmarks, index: 0, folder: away, place: .onto(.folder(away)))
        let moved = place.moved([.bookmark(fa), .bookmark(s1), .bookmark(article), .bookmark(a), .bookmark(e)],
                                around: .bookmark(a), to: drop)
        #expect(moved?.pages == [fa, s1, s2, article, a, e], "actual \(String(describing: moved?.pages))")
        #expect(moved?.folders.first?.bookmarkIDs == [fa, s1, s2, article, a, e],
                "actual \(String(describing: moved?.folders.first?.bookmarkIDs))")
    }

    @Test func aMixedCardAndRowSetLandsInOrderOnPinnedRows() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let other = Library.shared.addSpace(name: "Order target").id
            let favorite = favorite("Order FA", in: profile)
            let s1 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/order/s1")!, title: "S1", to: space))
            let s2 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/order/s2")!, title: "S2", to: space))
            Library.shared.joinPinned(s2.id, beside: s1.id, onRight: true)
            let article = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/order/article")!, title: "Article", to: space))
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/order/a")!, title: "A", to: space))
            let feed = try #require(Library.shared.addFolder(named: "Feed", with: [article.id], in: space))
            Library.shared.setFolderOpen(feed.id, true)
            let work = try #require(Library.shared.addFolder(named: "Work", with: [a.id], in: space))
            Library.shared.setFolderOpen(work.id, true)
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            let drop = SidebarDrop(section: .bookmarks, index: 0, folder: nil,
                                   place: .gap(above: nil, below: nil, depth: 0))
            // Selected out of visual order: A before S1 and the article.
            _ = target.listMovePickedToWindow([.bookmark(favorite.id), .bookmark(a.id), .bookmark(s1.id), .bookmark(article.id)],
                                              around: .bookmark(favorite.id), to: drop, from: source)
            let landed = Library.shared.bookmarks(in: other).map(\.id)
            #expect(landed == [favorite.id, s1.id, s2.id, article.id, a.id],
                    "actual \(Library.shared.bookmarks(in: other).map(\.title))")
            _ = s2
        }
    }

    @Test func aSameWindowSetLandsInSidebarOrderOnPinnedRows() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = favorite("Same FA", in: profile)
            let s1 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/same/s1")!, title: "Same S1", to: space))
            let s2 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/same/s2")!, title: "Same S2", to: space))
            Library.shared.joinPinned(s2.id, beside: s1.id, onRight: true)
            let article = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/same/article")!, title: "Same Article", to: space))
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/same/a")!, title: "Same A", to: space))
            let feed = try #require(Library.shared.addFolder(named: "Same Feed", with: [article.id], in: space))
            Library.shared.setFolderOpen(feed.id, true)
            let work = try #require(Library.shared.addFolder(named: "Same Work", with: [a.id], in: space))
            Library.shared.setFolderOpen(work.id, true)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let drop = SidebarDrop(section: .bookmarks, index: 0, folder: nil,
                                   place: .gap(above: nil, below: nil, depth: 0))
            // Clicked out of visual order: A before S1 and the article.
            controller.listMovePicked([.bookmark(favorite.id), .bookmark(a.id), .bookmark(s1.id), .bookmark(article.id)],
                                      around: .bookmark(favorite.id), to: drop, in: space)
            let selected = Set([favorite.id, s1.id, s2.id, article.id, a.id])
            let landed = Library.shared.bookmarks(in: space).map(\.id).filter { selected.contains($0) }
            #expect(landed == [favorite.id, s1.id, s2.id, article.id, a.id],
                    "actual \(Library.shared.bookmarks(in: space).map(\.title))")
        }
    }

    @Test func aMixedCardAndRowSetLandsInSidebarOrderInsideAFolder() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let other = Library.shared.addSpace(name: "Folder order target", profile: profile).id
            let favorite = favorite("Folder FA", in: profile)
            let s1 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/folder/s1")!, title: "Folder S1", to: space))
            let s2 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/folder/s2")!, title: "Folder S2", to: space))
            Library.shared.joinPinned(s2.id, beside: s1.id, onRight: true)
            let article = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/folder/article")!, title: "Folder Article", to: space))
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/folder/a")!, title: "Folder A", to: space))
            let e = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/folder/e")!, title: "Folder E", to: space))
            let feed = try #require(Library.shared.addFolder(named: "Folder Feed", with: [article.id], in: space))
            Library.shared.setFolderOpen(feed.id, true)
            let work = try #require(Library.shared.addFolder(named: "Folder Work", with: [a.id, e.id], in: space))
            Library.shared.setFolderOpen(work.id, true)
            let away = try #require(Library.shared.addFolder(named: "Folder Away", with: [], in: other))
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            source.reloadPinnedTiles()
            source.sidebar.layoutSubtreeIfNeeded()
            let list = source.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let grid = source.sidebar.favorites
            let tiles = source.sidebar.pinnedTiles
            #expect(tiles.tileIDs.contains(s1.id), "the split card shows among the pinned tiles")
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            try #require(tiles.tile(for: s1.id) as? FavoriteTile).onClick?(click(.command))
            list.mark(pins: [article.id, a.id, e.id])
            #expect(list.marked == [.bookmark(article.id), .bookmark(a.id), .bookmark(e.id)],
                    "actual \(list.marked)")
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:Folder A"), "the marked row starts the set's drag")
            let carried = list.debugDragTogether().compactMap { item -> UUID? in
                if case .bookmark(let id) = item { id } else { nil }
            }
            #expect(carried == [favorite.id, s1.id, article.id, a.id, e.id],
                    "the carried stack is in sidebar order, actual \(list.debugDragTogether())")
            finger.cancel()
            target.sidebar.list.reload(animated: false)
            target.sidebar.list.layoutSubtreeIfNeeded()
            let shuffled: [SidebarItem] = [.bookmark(e.id), .bookmark(favorite.id), .bookmark(article.id),
                                           .bookmark(a.id), .bookmark(s1.id)]
            #expect(source.sidebar.favorites.tileIDs == [favorite.id],
                    "favorites tiles \(source.sidebar.favorites.tileIDs)")
            #expect(source.sidebar.pinnedTiles.tileIDs == [s1.id],
                    "pinned tiles \(source.sidebar.pinnedTiles.tileIDs)")
            let ordered = source.sidebar.list.sidebarOrdered(shuffled)
            #expect(ordered == [.bookmark(favorite.id), .bookmark(s1.id), .bookmark(article.id), .bookmark(a.id), .bookmark(e.id)],
                    "source order \(ordered), items \(source.sidebar.list.itemOrder())")
            let drop = SidebarDrop(section: .bookmarks, index: 0, folder: away.id, place: .onto(.folder(away.id)))
            // Dropped as clicked: the set's order must come from the source sidebar, not from this array.
            _ = target.listMovePickedToWindow(shuffled, around: .bookmark(a.id), to: drop, from: source)
            let landed = Library.shared.folder(away.id)?.bookmarkIDs ?? []
            #expect(landed == [favorite.id, s1.id, s2.id, article.id, a.id, e.id],
                    "the folder holds the set in sidebar order, actual \(landed.map { Library.shared.bookmark($0)?.title ?? "?" })")
        }
    }

    @Test func aPickedSetFollowsTheSidebarOrderNotTheClickOrder() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = favorite("Order Card", in: profile)
            let tileA = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/order/a")!, title: "Tile A", to: space))
            let tileB = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/order/b")!, title: "Tile B", to: space))
            Library.shared.joinPinned(tileB.id, beside: tileA.id, onRight: true)
            let rowOne = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/order/one")!, title: "Order One", to: space))
            let rowTwo = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/order/two")!, title: "Order Two", to: space))
            let folder = try #require(Library.shared.addFolder(named: "Rows", with: [rowOne.id, rowTwo.id], in: space))
            Library.shared.setFolderOpen(folder.id, true)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let favorites = controller.sidebar.favorites
            let tiles = controller.sidebar.pinnedTiles
            // Picked in reverse of the sidebar's order.
            try #require(tiles.tile(for: tileA.id) as? FavoriteTile).onClick?(click(.command))
            try #require(favorites.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            list.mark(pins: [rowTwo.id, rowOne.id])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:Order Two"))
            let order = list.debugDragTogether().compactMap { item -> UUID? in
                if case .bookmark(let id) = item { id } else { nil }
            }
            #expect(order == [favorite.id, tileA.id, rowOne.id, rowTwo.id],
                    "actual \(order)")
        }
    }

    @Test func aMixedCardAndRowSetMovesToASpace() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let other = Library.shared.addSpace(name: "Mixed space target").id
            let favorite = favorite("Mixed Card", in: profile)
            let splitA = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/mixed/a")!, title: "Split A", to: space))
            let splitB = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/mixed/b")!, title: "Split B", to: space))
            Library.shared.joinPinned(splitB.id, beside: splitA.id, onRight: true)
            let rowOne = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/mixed/one")!, title: "Row One", to: space))
            let rowTwo = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/mixed/two")!, title: "Row Two", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.listMovePickedToSpace([.bookmark(favorite.id), .bookmark(splitA.id), .bookmark(rowOne.id), .bookmark(rowTwo.id)],
                                             spaceID: other, from: nil, at: Int.max, select: false)
            #expect(Library.shared.isFavorite(favorite.id), "a space in the same profile already has the favorite")
            #expect(!manager.tabs(in: other).contains { $0.displayTitle == "Mixed Card" },
                    "the favorite is not turned into a tab, actual \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(Library.shared.spaceID(ofBookmark: splitA.id) == other && Library.shared.spaceID(ofBookmark: splitB.id) == other,
                    "both pages of the split card move")
            #expect(Library.shared.spaceID(ofBookmark: rowOne.id) == other && Library.shared.spaceID(ofBookmark: rowTwo.id) == other)
            controller.sidebarUndo.undo()
            #expect(Library.shared.isFavorite(favorite.id))
        }
    }

    @Test func aDroppedRowSetReleasesItsMarks() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let pins = (0..<3).map {
                Library.shared.addBookmark(url: URL(string: "https://example.com/marks/\($0)")!, title: "Mark \($0)", to: space)!
            }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            list.mark(pins: [pins[0].id, pins[1].id])
            #expect(list.marked.count == 2)
            let frames = rows(list)
            let startFrame = try #require(frames["pin:Mark 0"])
            let endFrame = try #require(frames["pin:Mark 2"])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(list.debugBeginDrag("pin:Mark 0"))
            finger.move(to: screenPoint(NSPoint(x: endFrame.midX, y: endFrame.maxY + 6), in: window))
            finger.release(at: screenPoint(NSPoint(x: endFrame.midX, y: endFrame.maxY + 6), in: window))
            #expect(list.marked.isEmpty, "the dropped rows let their marks go")
            _ = startFrame
        }
    }

    @Test func aFavoriteCardSetScrollsTheTreeWhileCarried() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = [favorite("Scroll A", in: profile), favorite("Scroll B", in: profile)]
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let (controller, window) = try tallWindow(manager, tabs: 40)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            let grid = controller.sidebar.favorites
            try pick(grid, favorites.map(\.id))
            let finger = try beginCardDrag(grid, favorites[0].id)
            defer { finger.cancel() }
            let middle = list.convert(NSPoint(x: 30, y: list.visibleRect.midY), to: nil)
            finger.move(to: middle)
            #expect(list.debugInsertionLine != nil, "the carried set is over the tree")
            #expect(SidebarListView.list(at: window.convertPoint(toScreen: middle)) != nil, "the tree is found")
            #expect(list.bounds.height > (list.enclosingScrollView?.contentView.bounds.height ?? 0), "the tree is taller than its room")
            let before = try #require(list.debugDragClipOffset())
            finger.scroll(by: -120)
            let after = try #require(list.debugDragClipOffset())
            #expect(after > before, "a carried favourite set scrolls the tree: \(before) -> \(after)")
        }
    }

    @Test func aPinnedCardSetScrollsTheTreeWhileCarried() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let pins = (0..<2).map {
                Library.shared.addBookmark(url: URL(string: "https://example.com/scroll/p\($0)")!, title: "P\($0)", to: space)!
            }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let (controller, window) = try tallWindow(manager, tabs: 40)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let list = controller.sidebar.list
            let grid = controller.sidebar.pinnedTiles
            try pick(grid, pins.map(\.id))
            let finger = try beginCardDrag(grid, pins[0].id)
            defer { finger.cancel() }
            let middle = list.convert(NSPoint(x: 30, y: list.visibleRect.midY), to: nil)
            finger.move(to: middle)
            #expect(list.debugInsertionLine != nil, "the carried set is over the tree")
            #expect(SidebarListView.list(at: window.convertPoint(toScreen: middle)) != nil, "the tree is found")
            #expect(list.bounds.height > (list.enclosingScrollView?.contentView.bounds.height ?? 0), "the tree is taller than its room")
            let before = try #require(list.debugDragClipOffset())
            finger.scroll(by: -120)
            let after = try #require(list.debugDragClipOffset())
            #expect(after > before, "a carried pinned set scrolls the tree: \(before) -> \(after)")
        }
    }

    @Test func aCardSetInsertsInsideATabGroupAtTheRowAndTheLine() async throws {
        let saved = Library.shared.snapshot
        defer { Library.shared.restore(saved) }
        let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = [favorite("Group One", in: profile), favorite("Group Two", in: profile)]
            let manager = TabManager(spaceID: space)
            let before = tab("Before", "group/before", in: space, of: manager)
            let member = tab("Member", "group/member", in: space, of: manager)
            let after = tab("After", "group/after", in: space, of: manager)
            let group = try #require(manager.makeGroup(with: [member], name: "Card Group"))
            manager.setGroupOpen(group, true)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let grid = controller.sidebar.favorites
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()

            try pick(grid, favorites.map(\.id))
            let groupRow = try #require(rows(list)["group:Card Group"])
            let rowPoint = point(groupRow, in: window)
            _ = grid.onDragMove?(favorites[0], rowPoint)
            let drop = try #require(list.externalDropTarget)
            #expect(drop.group == group, "the group row takes the set")
            // A group row's middle takes the set whole, as a pinned folder's does: no line, the row lit.
            #expect(list.debugInsertionLine == nil, "the row takes it whole, with no line")
            try await Task.sleep(for: .milliseconds(150))
            #expect((list.groupRow(group) as? FolderRowView)?.isDropTarget == true, "the group row lights")
            // The window can be moved while the drag rests, so the drop reads the row's point again.
            let liveRow = try #require(rows(list)["group:Card Group"])
            let dropPoint = point(liveRow, in: window)
            let groupDrop = grid.onDrop?(favorites[0], dropPoint)
            #expect(groupDrop?.handled == true)
            #expect(manager.tabs(inGroup: group).map(\.title) == ["Member", "Group One", "Group Two"],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
            controller.sidebarUndo.undo()
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) })

            // The short bottom-right line under a folded group row takes the set as its last rows.
            manager.setGroupOpen(group, false)
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            try pick(grid, favorites.map(\.id))
            let folded = try #require(rows(list)["group:Card Group"])
            let below = point(folded, x: folded.minX + SidebarListView.indent(depth: 1) + 2,
                              y: folded.maxY + 2, in: window)
            _ = grid.onDragMove?(favorites[0], below)
            let lineDrop = try #require(list.externalDropTarget)
            #expect(lineDrop.group == group, "the line under the folded group joins it")
            let line = try #require(list.debugInsertionLine)
            #expect(line.minX == SidebarListView.indent(depth: 1), "the short line is set in the group")
            let lineDropResult = grid.onDrop?(favorites[0], below)
            #expect(lineDropResult?.handled == true)
            #expect(manager.tabs(inGroup: group).map(\.title) == ["Member", "Group One", "Group Two"],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
        _ = before
        _ = after
    }

    @Test func aCardSetOverAClosedTabGroupRowFlashesAndOpensIt() async throws {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        let profile = Library.shared.profileID(ofSpace: space)
        let favorites = [favorite("Closed One", in: profile), favorite("Closed Two", in: profile)]
        let manager = TabManager(spaceID: space)
        let first = tab("First", "closed/first", in: space, of: manager)
        let second = tab("Second", "closed/second", in: space, of: manager)
        let third = tab("Third", "closed/third", in: space, of: manager)
        let group = try #require(manager.makeGroup(with: [second, third], name: "Closed Group"))
        manager.setGroupOpen(group, false)
        defer { manager.invalidate() }
        let controller = window(manager)
        defer { controller.window?.close() }
        let list = controller.sidebar.list
        let window = try #require(controller.window)
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let grid = controller.sidebar.favorites
        try pick(grid, favorites.map(\.id))
        let groupRow = try #require(rows(list)["group:Closed Group"])
        let startPoint = self.point(groupRow, in: window)
        // The real drag calls the grid's begin, then on every move the grid's handler and the list's own hover.
        grid.onDragBegin?(favorites[0])
        _ = grid.onDragMove?(favorites[0], startPoint)
        list.externalHover(at: startPoint, allowsPinned: true, carrying: .bookmark(favorites[0].id), closingAutoOpened: false)
        let row = try #require(list.groupRow(group) as? FolderRowView)
        let lit = await until { row.isDropTarget && row.debugDropFlashes == 2 }
        #expect(lit, "the closed group row takes the card set and flashes twice while it rests, actual target \(row.isDropTarget), flashes \(row.debugDropFlashes)")
        #expect(row.isDropTarget, "the closed group row takes the card set")
        #expect(row.debugDropFlashes == 2, "it flashes twice while the set rests on it")
        let opened = await until { manager.group(group)?.isOpen == true }
        #expect(opened, "it opens so the set can go inside, actual open \(String(describing: manager.group(group)?.isOpen))")
        #expect(manager.group(group)?.isOpen == true, "it opens so the set can go inside")
        // Still over the row, the set re-resolves inside the now-open group and lands there. The pointer is read again
        // from the live row, because the window can settle or move while the group opens.
        let openPoint = point(try #require(rows(list)["group:Closed Group"]), in: window)
        _ = grid.onDragMove?(favorites[0], openPoint)
        list.externalHover(at: openPoint, allowsPinned: true, carrying: .bookmark(favorites[0].id), closingAutoOpened: false)
        let onto = await until { list.externalDropTarget?.group == group }
        #expect(onto, "the set resolves inside the now-open group, actual \(String(describing: list.externalDropTarget))")
        #expect(list.externalDropTarget?.group == group, "the set re-resolves inside the now-open group")
        let dropped = grid.onDrop?(favorites[0], openPoint)
        grid.onDragEnd?(false)
        #expect(dropped?.handled == true)
        #expect(manager.tabs(inGroup: group).map(\.title) == ["Second", "Third", "Closed One", "Closed Two"],
                "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
        #expect(manager.group(group)?.isOpen == true, "the group the drop went into stays open")
        controller.sidebarUndo.undo()
        #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) })
        _ = first
    }

    @Test func aCardSetInsertsUnderTheMainParentOfANestedTab() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = [favorite("Nested One", in: profile), favorite("Nested Two", in: profile)]
            let manager = TabManager(spaceID: space)
            let parent = tab("Parent", "nested/parent", in: space, of: manager)
            let child = tab("Child", "nested/child", in: space, of: manager)
            #expect(manager.nest(child, deeper: true))
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            let window = try #require(controller.window)
            let grid = controller.sidebar.favorites
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            try pick(grid, favorites.map(\.id))
            let childRow = try #require(rows(list)["tab:" + child.displayTitle])
            let underParent = point(childRow, x: SidebarListView.indent(depth: 1) + 2, y: childRow.minY + 2, in: window)
            _ = grid.onDragMove?(favorites[0], underParent)
            let drop = try #require(list.externalDropTarget)
            #expect(drop.folder == parent.id, "the set goes under the nested tab's parent")
            let nestedDrop = grid.onDrop?(favorites[0], underParent)
            #expect(nestedDrop?.handled == true)
            let landed = manager.tabs(in: space).filter { $0.title == "Nested One" || $0.title == "Nested Two" }
            #expect(landed.count == 2, "both cards became tabs")
            #expect(landed.allSatisfy { $0.parentID == parent.id },
                    "actual \(landed.map { "\($0.displayTitle):\(String(describing: $0.parentID))" })")
            #expect(landed.map(\.title) == ["Nested One", "Nested Two"], "in set order")
        }
    }

    @Test func aPrivateWindowLeavesNoInsertionLineAfterACardDrag() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = [favorite("Private One", in: profile), favorite("Private Two", in: profile)]
            let normalManager = TabManager(spaceID: space)
            let privateManager = TabManager(spaceID: space, isPrivate: true)
            defer { normalManager.invalidate(); privateManager.invalidate() }
            let normal = window(normalManager, at: 0)
            let secret = window(privateManager, at: 700)
            defer { normal.window?.close(); secret.window?.close() }
            secret.sidebar.list.reload(animated: false)
            secret.sidebar.layoutSubtreeIfNeeded()
            let secretWindow = try #require(secret.window)
            let target = screenPoint(NSPoint(x: 30, y: secret.sidebar.list.bounds.midY), in: secretWindow)
            let grid = normal.sidebar.favorites
            try pick(grid, favorites.map(\.id))

            func expectNoAim(_ note: String) {
                #expect(secret.sidebar.list.debugInsertionLine == nil, "no list line \(note)")
                #expect(secret.sidebar.list.externalDropTarget == nil, "no list target \(note)")
                #expect(secret.sidebar.favorites.debugDropState().contains("barHidden=true"), "no card bar \(note)")
                #expect(secret.sidebar.pinnedTiles.debugDropState().contains("barHidden=true"), "no tile bar \(note)")
                #expect(secret.sidebar.favorites.splitTarget == nil && secret.sidebar.pinnedTiles.splitTarget == nil,
                        "no split \(note)")
            }

            let finger = try beginCardDrag(grid, favorites[0].id)
            defer { finger.cancel() }
            finger.move(to: target)
            expectNoAim("while carried over the private window")
            finger.release(at: target)
            expectNoAim("after the release")
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) }, "nothing moved")

            let escape = try beginCardDrag(grid, favorites[0].id)
            escape.move(to: target)
            escape.cancel()
            expectNoAim("after Esc")
        }
    }

    @Test func rightClickMoveToTabsMovesThePickedCardSet() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<3).map { favorite("Menu Tab \($0)", in: profile) }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let grid = controller.sidebar.favorites
            try pick(grid, favorites.map(\.id))
            let menu = try #require(SidebarMenus.favoriteMenu(for: favorites[0], controller: controller))
            let move = try #require(menuItem("Move to Tabs", in: menu))
            choose(move)
            #expect(favorites.allSatisfy { !Library.shared.isFavorite($0.id) })
            #expect(manager.tabs(in: space).map(\.title) == favorites.map(\.title),
                    "actual \(manager.tabs(in: space).map(\.displayTitle))")
            controller.sidebarUndo.undo()
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) })
        }
    }

    @Test func rightClickMoveToSpaceOnAFavouriteCardMovesThePickedSet() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = (0..<3).map { favorite("Menu Space \($0)", in: profile) }
            let targetProfile = Library.shared.addProfile(name: "Menu favorite profile")
            let targetSpace = Library.shared.addSpace(name: "Menu favorite space", profile: targetProfile.id).id
            let existing = try #require(Library.shared.addFavorite(url: URL(string: "https://example.com/menu/target")!,
                                                                  title: "Target Favorite", in: targetProfile.id) as Bookmark?)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let grid = controller.sidebar.favorites
            try pick(grid, favorites.map(\.id))
            let menu = try #require(SidebarMenus.favoriteMenu(for: favorites[0], controller: controller))
            let move = try #require(menuItem("Move to Space", in: menu))
            let target = try #require(move.submenu.flatMap { menuItem("Menu favorite space", in: $0) })
            choose(target)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            sheets.first?.debugConfirm()
            let tiles = Library.shared.favoriteTiles(in: targetProfile.id).map { $0.0.id }
            #expect(tiles == [existing.id] + favorites.map(\.id), "actual \(tiles)")
            #expect(manager.tabs(in: targetSpace).isEmpty, "favorites are not turned into tabs")
            controller.sidebarUndo.undo()
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) })
            #expect(Library.shared.profileID(ofFavorite: favorites[0].id) == profile)
        }
    }

    @Test func rightClickMoveToSpaceOnPickedPinnedCardsMovesThePickedSet() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let space = Library.shared.spaces[0].id
            let pins = (0..<3).map {
                Library.shared.addBookmark(url: URL(string: "https://example.com/menu/pin\($0)")!, title: "Pin \($0)", to: space)!
            }
            let targetSpace = Library.shared.addSpace(name: "Menu pinned space").id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.pinnedTiles
            try pick(grid, pins.map(\.id))
            let menu = try #require(SidebarMenus.bookmarkMenu(for: pins[0], controller: controller))
            let move = try #require(menuItem("Move to Space", in: menu))
            let target = try #require(move.submenu.flatMap { menuItem("Menu pinned space", in: $0) })
            choose(target)
            #expect(Library.shared.bookmarks(in: targetSpace).map(\.title) == pins.map(\.title),
                    "actual \(Library.shared.bookmarks(in: targetSpace).map(\.title))")
            controller.sidebarUndo.undo()
            #expect(Library.shared.bookmarks(in: space).map(\.title) == pins.map(\.title))
            // The pinned set's Move to Tabs takes every picked card too, in order, as one undo.
            try pick(grid, pins.map(\.id))
            let tabsMenu = try #require(SidebarMenus.bookmarkMenu(for: pins[0], controller: controller))
            let tabsItem = try #require(menuItem("Move to Tabs", in: tabsMenu))
            choose(tabsItem)
            #expect(manager.tabs(in: space).map(\.title) == pins.map(\.title),
                    "actual \(manager.tabs(in: space).map(\.displayTitle))")
            controller.sidebarUndo.undo()
            #expect(Library.shared.bookmarks(in: space).map(\.title) == pins.map(\.title))
        }
    }

    @Test func aSingleFavouriteCardToAnotherProfilesSpaceAsksOnce() throws {
        try withLibrary {
            @MainActor func check(from: UUID, to: UUID) throws {
                let profile = Library.shared.profileID(ofSpace: from)
                let favorite = favorite("Cross \(UUID().uuidString.prefix(4))", in: profile)
                let manager = TabManager(spaceID: from)
                defer { manager.invalidate() }
                let controller = window(manager)
                defer { controller.window?.close() }
                controller.sidebar.reloadSpaces(current: from)
                controller.sidebar.layoutSubtreeIfNeeded()
                let dot = try #require(controller.sidebar.dot(for: to))
                let window = try #require(controller.window)
                let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
                let grid = controller.sidebar.favorites
                grid.draggingIDs = [favorite.id]
                let dropped = grid.onDrop?(favorite, point)
                #expect(dropped?.handled == true)
                let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
                #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
                #expect(Library.shared.profileID(ofFavorite: favorite.id) == profile,
                        "nothing leaves its profile before the answer")
                sheets.first?.debugConfirm()
                let targetProfile = Library.shared.profileID(ofSpace: to)
                #expect(Library.shared.profileID(ofFavorite: favorite.id) == targetProfile,
                        "the favorite joins the target profile")
                #expect(Library.shared.favoriteTiles(in: targetProfile).contains { $0.0.id == favorite.id })
                #expect(!manager.tabs(in: to).contains { $0.displayTitle == favorite.title },
                        "a favorite is not turned into a tab")
            }
            let personal = Library.shared.spaces[0].id
            let otherProfile = Library.shared.addProfile(name: "Cross card profile")
            let other = Library.shared.addSpace(name: "Cross card space", profile: otherProfile.id).id
            try check(from: personal, to: other)
            try check(from: other, to: personal)
        }
    }

    /// The dot's own switch must not move the profile question's source: the set still belongs to the space the
    /// drag began in, not the one the hover switched to.
    @Test func aPickedTabSetToAnotherProfilesDotAsksAfterTheSwitch() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let otherProfile = Library.shared.addProfile(name: "Dot switch profile")
            let other = Library.shared.addSpace(name: "Dot switch space", profile: otherProfile.id).id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let first = tab("Switch Tab A", "switch/a", in: personal, of: manager)
            let second = tab("Switch Tab B", "switch/b", in: personal, of: manager)
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.layoutSubtreeIfNeeded()
            controller.sidebar.list.mark(pages: [first, second])
            #expect(controller.sidebar.list.marked.count == 2)
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("tab:Switch Tab A"))
            finger.move(to: point)
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other, "the dot switches before the release")
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked, got \(sheets.count)")
            #expect(manager.tabs(in: personal).contains { $0 === first } && manager.tabs(in: personal).contains { $0 === second },
                    "nothing moves before the answer")
            sheets.first?.debugConfirm()
            #expect(manager.tabs(in: other).contains { $0 === first } && manager.tabs(in: other).contains { $0 === second },
                    "both tabs move after the answer")
        }
    }

    @Test func aPickedCardSetToAnotherProfilesDotAsksAfterTheSwitch() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Dot card profile")
            let other = Library.shared.addSpace(name: "Dot card space", profile: otherProfile.id).id
            let favorites = [favorite("Dot Card A", in: profile), favorite("Dot Card B", in: profile)]
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grid = controller.sidebar.favorites
            try pick(grid, favorites.map(\.id))
            let finger = try beginCardDrag(grid, favorites[0].id)
            defer { finger.cancel() }
            finger.move(to: point)
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked, got \(sheets.count)")
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) }, "nothing moves before the answer")
            sheets.first?.debugConfirm()
            let targetProfile = Library.shared.profileID(ofSpace: other)
            #expect(Library.shared.favoriteTiles(in: targetProfile).map { $0.0.id } == favorites.map(\.id),
                    "actual \(Library.shared.favoriteTiles(in: targetProfile).map { $0.0.id })")
            #expect(manager.tabs(in: other).isEmpty, "favorites are not turned into tabs")
        }
    }

    @Test func aMixedCardAndRowSetToAnotherProfilesDotAsksOnceInOrder() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Dot mixed profile")
            let other = Library.shared.addSpace(name: "Dot mixed space", profile: otherProfile.id).id
            let favorite = favorite("Dot Mixed FA", in: profile)
            let s1 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/dotmix/s1")!, title: "Dot Mixed S1", to: personal))
            let s2 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/dotmix/s2")!, title: "Dot Mixed S2", to: personal))
            Library.shared.joinPinned(s2.id, beside: s1.id, onRight: true)
            let michael = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/dotmix/m")!, title: "Michael Caine Dies at 93", to: personal))
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/dotmix/a")!, title: "A", to: personal))
            let feed = try #require(Library.shared.addFolder(named: "Daring Fireball", with: [michael.id], in: personal))
            Library.shared.setFolderOpen(feed.id, true)
            let work = try #require(Library.shared.addFolder(named: "Work", with: [a.id], in: personal))
            Library.shared.setFolderOpen(work.id, true)
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            let tiles = controller.sidebar.pinnedTiles
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            try #require(tiles.tile(for: s1.id) as? FavoriteTile).onClick?(click(.command))
            controller.sidebar.list.mark(pins: [michael.id, a.id])
            #expect(controller.sidebar.list.marked == [.bookmark(michael.id), .bookmark(a.id)],
                    "actual \(controller.sidebar.list.marked)")
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:A"))
            #expect(controller.sidebar.list.debugDragTogether().count == 4,
                    "actual \(controller.sidebar.list.debugDragTogether())")
            finger.move(to: point)
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            #expect(Library.shared.bookmarks(in: personal).contains { $0.id == a.id }, "nothing moves before the answer")
            let question = try #require(sheets.first)
            question.debugConfirm()
            #expect(controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }.allSatisfy { $0 === question },
                    "one answer moves the whole set, no second question")
            let targetProfile = Library.shared.profileID(ofSpace: other)
            #expect(Library.shared.favoriteTiles(in: targetProfile).contains { $0.0.id == favorite.id },
                    "the favorite joins the target profile")
            #expect(manager.tabs(in: other).isEmpty, "the favorite is not turned into a tab")
            let pins = Library.shared.bookmarks(in: other).map(\.title)
            #expect(pins == ["Dot Mixed S1", "Dot Mixed S2", "Michael Caine Dies at 93", "A"],
                    "the pinned rows keep the source order, actual \(pins)")
        }
    }

    @Test func aMixedCardAndRowCardSetToAnotherProfilesDotAsksOnceInOrder() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Card dot profile")
            let other = Library.shared.addSpace(name: "Card dot space", profile: otherProfile.id).id
            let favorite = favorite("Card Dot FA", in: profile)
            let s1 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/carddot/s1")!, title: "Card Dot S1", to: personal))
            let s2 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/carddot/s2")!, title: "Card Dot S2", to: personal))
            Library.shared.joinPinned(s2.id, beside: s1.id, onRight: true)
            let michael = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/carddot/m")!, title: "Card Dot Michael", to: personal))
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/carddot/a")!, title: "Card Dot A", to: personal))
            let feed = try #require(Library.shared.addFolder(named: "Card Dot Feed", with: [michael.id], in: personal))
            Library.shared.setFolderOpen(feed.id, true)
            let work = try #require(Library.shared.addFolder(named: "Card Dot Work", with: [a.id], in: personal))
            Library.shared.setFolderOpen(work.id, true)
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            let tiles = controller.sidebar.pinnedTiles
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            try #require(tiles.tile(for: s1.id) as? FavoriteTile).onClick?(click(.command))
            controller.sidebar.list.mark(pins: [michael.id, a.id])
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            finger.move(to: point)
            #expect(controller.debugCardDragItems().compactMap { item -> UUID? in
                if case .bookmark(let id) = item { id } else { nil }
            } == [favorite.id, s1.id, michael.id, a.id], "the set is frozen in source order, actual \(controller.debugCardDragItems())")
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            #expect(Library.shared.bookmarks(in: personal).contains { $0.id == a.id }, "nothing moves before the answer")
            let question = try #require(sheets.first)
            question.debugConfirm()
            #expect(controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }.allSatisfy { $0 === question },
                    "one answer moves the whole set, no second question")
            let targetProfile = Library.shared.profileID(ofSpace: other)
            #expect(Library.shared.favoriteTiles(in: targetProfile).map { $0.0.id } == [favorite.id],
                    "actual \(Library.shared.favoriteTiles(in: targetProfile).map { $0.0.id })")
            #expect(manager.tabs(in: other).isEmpty, "the favorite is not turned into a tab")
            let pins = Library.shared.bookmarks(in: other).map(\.title)
            #expect(pins == ["Card Dot S1", "Card Dot S2", "Card Dot Michael", "Card Dot A"],
                    "the pinned rows keep the source order, actual \(pins)")
        }
    }

    @Test func aSingleFavouriteDroppedOnAnotherProfilesTabsAsksOnce() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Tabs card profile")
            let other = Library.shared.addSpace(name: "Tabs card space", profile: otherProfile.id).id
            let favorite = favorite("Tabs Card FA", in: profile)
            let manager = TabManager(spaceID: personal)
            let targetTab = tab("Tabs Card Target", "tabscard/target", in: other, of: manager)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            controller.listSwitchSpaceDuringDrag(other)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let row = try #require(rows(controller.sidebar.list)["newtab"])
            let window = try #require(controller.window)
            let point = screenPoint(NSPoint(x: row.midX, y: row.midY), in: window)
            finger.move(to: point)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            #expect(Library.shared.isFavorite(favorite.id), "nothing moves before the answer")
            sheets.first?.debugConfirm()
            #expect(manager.tabs(in: other).contains { $0.displayTitle == favorite.title },
                    "actual \(manager.tabs(in: other).map(\.displayTitle))")
            _ = targetTab
        }
    }

    @Test func aPinnedCardDroppedOnAnotherProfilesTabsAsksOnce() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let otherProfile = Library.shared.addProfile(name: "Tabs pin profile")
            let other = Library.shared.addSpace(name: "Tabs pin space", profile: otherProfile.id).id
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/tabspin/p")!, title: "Tabs Pin P", to: personal))
            let manager = TabManager(spaceID: personal)
            let targetTab = tab("Tabs Pin Target", "tabspin/target", in: other, of: manager)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let tiles = controller.sidebar.pinnedTiles
            let finger = try beginCardDrag(tiles, pin.id)
            defer { finger.cancel() }
            controller.listSwitchSpaceDuringDrag(other)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let row = try #require(rows(controller.sidebar.list)["newtab"])
            let window = try #require(controller.window)
            let point = screenPoint(NSPoint(x: row.midX, y: row.midY), in: window)
            finger.move(to: point)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            #expect(Library.shared.bookmarks(in: personal).contains { $0.id == pin.id }, "nothing moves before the answer")
            sheets.first?.debugConfirm()
            #expect(manager.tabs(in: other).contains { $0.displayTitle == pin.title },
                    "actual \(manager.tabs(in: other).map(\.displayTitle))")
            _ = targetTab
        }
    }

    @Test func aCardSetDroppedOnAnotherProfilesTabsAsksOnce() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Tabs set profile")
            let other = Library.shared.addSpace(name: "Tabs set space", profile: otherProfile.id).id
            let favorite = favorite("Tabs Set FA", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/tabsset/p")!, title: "Tabs Set P", to: personal))
            let manager = TabManager(spaceID: personal)
            let targetTab = tab("Tabs Set Target", "tabsset/target", in: other, of: manager)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            let tiles = controller.sidebar.pinnedTiles
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            try #require(tiles.tile(for: pin.id) as? FavoriteTile).onClick?(click(.command))
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            controller.listSwitchSpaceDuringDrag(other)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let row = try #require(rows(controller.sidebar.list)["newtab"])
            let window = try #require(controller.window)
            let point = screenPoint(NSPoint(x: row.midX, y: row.midY), in: window)
            finger.move(to: point)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            #expect(Library.shared.isFavorite(favorite.id), "nothing moves before the answer")
            #expect(Library.shared.bookmarks(in: personal).contains { $0.id == pin.id }, "nothing moves before the answer")
            sheets.first?.debugConfirm()
            let titles = manager.tabs(in: other).map(\.displayTitle)
            #expect(titles.contains("Tabs Set FA") && titles.contains("Tabs Set P"), "actual \(titles)")
            _ = targetTab
        }
    }

    @Test func aCardDragKeepsItsSourceWhenTheSpaceSwitchesBeforeTheFirstMove() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Swipe first profile")
            let other = Library.shared.addSpace(name: "Swipe first space", profile: otherProfile.id).id
            let favorite = favorite("Swipe First FA", in: profile)
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            // The swipe changes the space before the pointer's first move, as a trackpad swipe can.
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other)
            controller.sidebar.reloadSpaces(current: other)
            controller.sidebar.layoutSubtreeIfNeeded()
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            finger.move(to: point)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked, got \(sheets.count)")
            #expect(Library.shared.isFavorite(favorite.id), "nothing moves before the answer")
        }
    }

    @Test func aSingleFavouriteCardToAnotherProfilesDotAsksAfterTheSwitch() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Dot one profile")
            let other = Library.shared.addSpace(name: "Dot one space", profile: otherProfile.id).id
            let favorite = favorite("Dot One Card", in: profile)
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grid = controller.sidebar.favorites
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            finger.move(to: point)
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked, got \(sheets.count)")
            #expect(Library.shared.isFavorite(favorite.id), "nothing moves before the answer")
        }
    }

    @Test func aMixedSetDroppedOnTheTabsAfterTheDotSwitchAsksOnceInOrder() throws {
        try withLibrary {
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Tabs drop profile")
            let other = Library.shared.addSpace(name: "Tabs drop space", profile: otherProfile.id).id
            let favorite = favorite("Tabs Drop FA", in: profile)
            let s1 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/tabsdrop/s1")!, title: "Tabs Drop S1", to: personal))
            let s2 = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/tabsdrop/s2")!, title: "Tabs Drop S2", to: personal))
            Library.shared.joinPinned(s2.id, beside: s1.id, onRight: true)
            let michael = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/tabsdrop/m")!, title: "Tabs Drop Michael", to: personal))
            let a = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/tabsdrop/a")!, title: "Tabs Drop A", to: personal))
            let feed = try #require(Library.shared.addFolder(named: "Tabs Drop Feed", with: [michael.id], in: personal))
            Library.shared.setFolderOpen(feed.id, true)
            let work = try #require(Library.shared.addFolder(named: "Tabs Drop Work", with: [a.id], in: personal))
            Library.shared.setFolderOpen(work.id, true)
            let manager = TabManager(spaceID: personal)
            let targetTab = tab("Tabs Drop Target", "tabsdrop/target", in: other, of: manager)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.reloadPinnedTiles()
            controller.sidebar.layoutSubtreeIfNeeded()
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            let tiles = controller.sidebar.pinnedTiles
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            try #require(tiles.tile(for: s1.id) as? FavoriteTile).onClick?(click(.command))
            controller.sidebar.list.mark(pins: [michael.id, a.id])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:Tabs Drop A"))
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let targetRow = try #require(rows(controller.sidebar.list)["tab:Tabs Drop Target"])
            let window = try #require(controller.window)
            let point = screenPoint(NSPoint(x: targetRow.midX, y: targetRow.midY), in: window)
            finger.move(to: point)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "one profile question, got \(sheets.count)")
            #expect(Library.shared.isFavorite(favorite.id), "nothing moves before the answer")
            sheets.first?.debugConfirm()
            #expect(controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }.allSatisfy { $0 === sheets.first },
                    "one answer moves the whole set")
            let titles = manager.tabs(in: other).map(\.displayTitle)
            #expect(titles.contains("Tabs Drop FA") && titles.contains("Tabs Drop Michael") && titles.contains("Tabs Drop A"),
                    "the whole set becomes tabs, actual \(titles)")
        }
    }

    @Test func cancellingTheTabsDropAfterTheDotSwitchMovesNothing() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Tabs cancel profile")
            let other = Library.shared.addSpace(name: "Tabs cancel space", profile: otherProfile.id).id
            let favorite = favorite("Tabs Cancel FA", in: profile)
            let pinned = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/tabscancel/p")!, title: "Tabs Cancel Pin", to: personal))
            let manager = TabManager(spaceID: personal)
            let targetTab = tab("Tabs Cancel Target", "tabscancel/target", in: other, of: manager)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            controller.sidebar.list.mark(pins: [pinned.id])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("pin:Tabs Cancel Pin"))
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let targetRow = try #require(rows(controller.sidebar.list)["tab:Tabs Cancel Target"])
            let window = try #require(controller.window)
            let point = screenPoint(NSPoint(x: targetRow.midX, y: targetRow.midY), in: window)
            finger.move(to: point)
            finger.release(at: point)
            let question = try #require(controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }.first,
                                        "the profile question is asked")
            question.debugCancel()
            #expect(manager.currentSpaceID == personal, "Cancel returns to the source space")
            #expect(Library.shared.isFavorite(favorite.id), "Cancel leaves the favourite")
            #expect(Library.shared.bookmarks(in: personal).contains { $0.id == pinned.id }, "Cancel leaves the pinned row")
            #expect(!manager.tabs(in: other).contains { $0.displayTitle == favorite.title }, "Cancel makes no FA tab")
            _ = targetTab
        }
    }

    @Test func cancellingTheProfileQuestionLeavesATabInPlace() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let otherProfile = Library.shared.addProfile(name: "Cancel tab profile")
            let other = Library.shared.addSpace(name: "Cancel tab space", profile: otherProfile.id).id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let page = tab("Cancel Tab FA", "cancel/tab", in: personal, of: manager)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            controller.sidebar.list.mark(pages: [page])
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("tab:Cancel Tab FA"))
            finger.move(to: point)
            controller.listSwitchSpaceDuringDrag(other)
            finger.release(at: point)
            let question = try #require(controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }.first,
                                        "the profile question is asked")
            question.debugCancel()
            #expect(manager.currentSpaceID == personal, "Cancel returns to the source space")
            #expect(manager.tabs(in: personal).contains { $0 === page }, "Cancel leaves the tab in place")
            #expect(!manager.tabs(in: other).contains { $0 === page }, "Cancel moves nothing")
        }
    }

    @Test func cancellingTheProfileQuestionLeavesAPickedCardSetInPlace() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Cancel set profile")
            let other = Library.shared.addSpace(name: "Cancel set space", profile: otherProfile.id).id
            let favorites = [favorite("Cancel Set A", in: profile), favorite("Cancel Set B", in: profile)]
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grid = controller.sidebar.favorites
            try pick(grid, favorites.map(\.id))
            let finger = try beginCardDrag(grid, favorites[0].id)
            defer { finger.cancel() }
            finger.move(to: point)
            controller.listSwitchSpaceDuringDrag(other)
            finger.release(at: point)
            let question = try #require(controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }.first,
                                        "the profile question is asked")
            question.debugCancel()
            #expect(manager.currentSpaceID == personal, "Cancel returns to the source space")
            #expect(favorites.allSatisfy { Library.shared.isFavorite($0.id) }, "Cancel leaves every favourite in place")
            #expect(!manager.tabs(in: other).contains { tab in favorites.contains { $0.title == tab.displayTitle } },
                    "Cancel moves nothing, actual \(manager.tabs(in: other).map(\.displayTitle))")
        }
    }

    @Test func cancellingTheProfileQuestionLeavesAnOpenFavouriteInPlace() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Cancel open profile")
            let other = Library.shared.addSpace(name: "Cancel open space", profile: otherProfile.id).id
            let favorite = favorite("Cancel Open FA", in: profile)
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            manager.openBookmark(favorite)
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grid = controller.sidebar.favorites
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            finger.move(to: point)
            controller.listSwitchSpaceDuringDrag(other)
            finger.release(at: point)
            let question = try #require(controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }.first,
                                        "the profile question is asked")
            question.debugCancel()
            RunLoop.current.run(until: Date().addingTimeInterval(0.7))
            #expect(manager.currentSpaceID == personal, "Cancel returns to the source space")
            #expect(Library.shared.isFavorite(favorite.id), "Cancel leaves the favourite in place")
            #expect(manager.bookmarkTab(for: favorite.id)?.spaceID == personal,
                    "the open favourite tab stays in its space, actual \(String(describing: manager.bookmarkTab(for: favorite.id)?.spaceID))")
            #expect(!manager.tabs(in: other).contains { $0.displayTitle == favorite.title }, "Cancel moves nothing")
        }
    }

    @Test func cancellingAfterTheDotSwitchesUnderTheSheetLeavesTheFavouriteInPlace() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Cancel late profile")
            let other = Library.shared.addSpace(name: "Cancel late space", profile: otherProfile.id).id
            let favorite = favorite("Cancel Late FA", in: profile)
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            manager.openBookmark(favorite)
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grid = controller.sidebar.favorites
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            finger.move(to: point)
            // Let go before the dot's own delay: the question is up while the window is still in the source space.
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            let question = try #require(sheets.first, "the profile question is asked")
            // Then the dot's spring fires, as it does while the sheet waits for an answer.
            controller.listSwitchSpaceDuringDrag(other)
            RunLoop.current.run(until: Date().addingTimeInterval(0.7))
            question.debugCancel()
            RunLoop.current.run(until: Date().addingTimeInterval(0.7))
            #expect(manager.currentSpaceID == personal, "Cancel returns to the source space")
            #expect(Library.shared.isFavorite(favorite.id), "Cancel leaves the favourite in place")
            #expect(manager.bookmarkTab(for: favorite.id)?.spaceID == personal, "the open tab stays in its space")
            #expect(!manager.tabs(in: other).contains { $0.displayTitle == favorite.title },
                    "Cancel moves nothing, actual \(manager.tabs(in: other).map(\.displayTitle))")
        }
    }

    @Test func cancellingTheProfileQuestionOnAnotherWindowsDotLeavesTheFavouriteInPlace() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Cancel other window profile")
            let other = Library.shared.addSpace(name: "Cancel other window space", profile: otherProfile.id).id
            let favorite = favorite("Cancel Window FA", in: profile)
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let source = window(sourceManager, at: 0)
            let target = window(targetManager, at: 700)
            defer { source.window?.close(); target.window?.close() }
            target.sidebar.reloadSpaces(current: other)
            target.sidebar.layoutSubtreeIfNeeded()
            let dot = try #require(target.sidebar.dot(for: personal))
            let window = try #require(target.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grid = source.sidebar.favorites
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            finger.move(to: point)
            finger.release(at: point)
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
                + source.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            let question = try #require(sheets.first, "the profile question is asked")
            question.debugCancel()
            #expect(Library.shared.isFavorite(favorite.id), "Cancel leaves the favourite in place")
            #expect(!targetManager.tabs(in: other).contains { $0.displayTitle == favorite.title },
                    "Cancel moves nothing, actual \(targetManager.tabs(in: other).map(\.displayTitle))")
        }
    }

    @Test func cancellingTheProfileQuestionLeavesASingleFavouriteInPlace() async throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: personal)
            let otherProfile = Library.shared.addProfile(name: "Cancel card profile")
            let other = Library.shared.addSpace(name: "Cancel card space", profile: otherProfile.id).id
            let favorite = favorite("Cancel Card", in: profile)
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.sidebar.reloadSpaces(current: personal)
            controller.sidebar.layoutSubtreeIfNeeded()
            let dot = try #require(controller.sidebar.dot(for: other))
            let window = try #require(controller.window)
            let point = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
            let grid = controller.sidebar.favorites
            let finger = try beginCardDrag(grid, favorite.id)
            defer { finger.cancel() }
            finger.move(to: point)
            controller.listSwitchSpaceDuringDrag(other)
            finger.release(at: point)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            let question = try #require(sheets.first, "the profile question is asked")
            question.debugCancel()
            RunLoop.current.run(until: Date().addingTimeInterval(0.7))
            #expect(manager.currentSpaceID == personal, "Cancel returns to the source space")
            #expect(Library.shared.isFavorite(favorite.id), "Cancel leaves the favourite in place")
            #expect(!manager.tabs(in: other).contains { $0.displayTitle == favorite.title },
                    "Cancel moves nothing, actual \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(Library.shared.profileID(ofFavorite: favorite.id) == profile)
        }
    }

    @Test func aFolderToAnotherProfilesDotAsksAfterTheSwitch() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let otherProfile = Library.shared.addProfile(name: "Dot folder profile")
            let other = Library.shared.addSpace(name: "Dot folder space", profile: otherProfile.id).id
            let folder = try #require(Library.shared.addFolder(named: "Dot Folder", with: [], in: personal))
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.listSwitchSpaceDuringDrag(other)
            #expect(manager.currentSpaceID == other)
            controller.listMoveFolder(folder.id, to: Int.max, in: other, parent: nil)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked, got \(sheets.count)")
            #expect(Library.shared.spaceID(ofFolder: folder.id) == personal, "nothing moves before the answer")
        }
    }

    @Test func rightClickMoveToSpaceTakesTheMixedPickedSet() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let target = Library.shared.addSpace(name: "Mixed menu space", profile: profile).id
            let favorite = favorite("Mixed Menu Card", in: profile)
            let pinned = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed")!, title: "Mixed Menu Pin", to: space))
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let grid = controller.sidebar.favorites
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            controller.sidebar.list.mark(pins: [pinned.id])
            let menu = try #require(SidebarMenus.favoriteMenu(for: favorite, controller: controller))
            let move = try #require(menuItem("Move to Space", in: menu))
            let targetItem = try #require(move.submenu.flatMap { menuItem("Mixed menu space", in: $0) })
            choose(targetItem)
            #expect(Library.shared.isFavorite(favorite.id), "a space in the same profile already has the favorite")
            #expect(Library.shared.favoriteTiles(in: profile).contains { $0.0.id == favorite.id })
            #expect(manager.tabs(in: target).isEmpty, "the card is not turned into a tab")
            #expect(Library.shared.spaceID(ofBookmark: pinned.id) == target, "the picked row goes too")
            controller.sidebarUndo.undo()
            #expect(Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.spaceID(ofBookmark: pinned.id) == space)
        }
    }

    @Test func rightClickMoveToSpaceOnAMarkedTabTakesThePickedCard() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let target = Library.shared.addSpace(name: "Tab menu space", profile: profile).id
            let favorite = favorite("Tab Menu Card", in: profile)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let page = tab("Tab Menu Page", "tab/menu", in: space, of: manager)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            controller.sidebar.list.mark(pages: [page])
            #expect(controller.cardPick.ids.contains(favorite.id), "the card is picked")
            #expect(controller.sidebar.list.marked == [.tab(page.id)], "the tab is picked")
            let menu = try #require(SidebarMenus.tabMenu(for: page, controller: controller))
            let move = try #require(menuItem(SidebarMenus.moveToTitle, in: menu))
            let targetItem = try #require(move.submenu.flatMap { menuItem("Tab menu space", in: $0) })
            choose(targetItem)
            #expect(manager.tabs(in: target).contains { $0 === page }, "the tab goes")
            #expect(Library.shared.isFavorite(favorite.id), "a space in the same profile already has the favorite")
            #expect(!manager.tabs(in: target).contains { $0.displayTitle == favorite.title },
                    "the card is not turned into a tab, actual \(manager.tabs(in: target).map(\.displayTitle))")
            controller.sidebarUndo.undo()
            #expect(Library.shared.isFavorite(favorite.id))
            #expect(manager.tabs(in: space).contains { $0 === page })
        }
    }

    @Test func rightClickMoveToSpaceKeepsANestedRun() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let target = Library.shared.addSpace(name: "Nested menu space").id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("Nested Parent", "nested/parent", in: space, of: manager)
            let child = tab("Nested Child", "nested/child", in: space, of: manager)
            let grandchild = tab("Nested Grandchild", "nested/grandchild", in: space, of: manager)
            manager.move(child, to: 1, nesting: .under(parent.id))
            manager.move(grandchild, to: 2, nesting: .under(child.id))
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            #expect(manager.tab(with: child.id)?.parentID == parent.id, "the child starts under its parent")
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id, "the grandchild starts under its parent")

            let menu = try #require(SidebarMenus.tabMenu(for: parent, controller: controller))
            let move = try #require(menuItem(SidebarMenus.moveToTitle, in: menu))
            let targetItem = try #require(move.submenu.flatMap { menuItem("Nested menu space", in: $0) })
            choose(targetItem)

            let moved = manager.tabs(in: target)
            #expect(moved.map(\.title) == ["Nested Parent", "Nested Child", "Nested Grandchild"],
                    "actual \(moved.map(\.displayTitle))")
            #expect(manager.tab(with: child.id)?.parentID == parent.id)
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id)
            controller.sidebarUndo.undo()
            #expect(manager.tabs(in: space).map(\.id) == [parent.id, child.id, grandchild.id])
        }
    }

    @Test func rightClickMoveToSpaceOnAMarkedTabSetAsksOnce() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let otherProfile = Library.shared.addProfile(name: "Marked tabs profile")
            let other = Library.shared.addSpace(name: "Marked tabs space", profile: otherProfile.id).id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let first = tab("Marked Tab A", "marked/a", in: personal, of: manager)
            let second = tab("Marked Tab B", "marked/b", in: personal, of: manager)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            controller.sidebar.list.mark(pages: [first, second])
            let menu = try #require(controller.listMenu(forMarked: [.tab(first.id), .tab(second.id)]))
            let move = try #require(menu.items.first { $0.submenu != nil && $0.title.hasPrefix("Move ") })
            let target = try #require(move.submenu.flatMap { menuItem("Marked tabs space", in: $0) })
            choose(target)
            let sheets = controller.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the menu asks once, got \(sheets.count)")
            #expect(manager.tabs(in: personal).contains { $0 === first } && manager.tabs(in: personal).contains { $0 === second },
                    "nothing moves before the answer")
            sheets.first?.debugConfirm()
            #expect(manager.tabs(in: other).contains { $0 === first } && manager.tabs(in: other).contains { $0 === second })
        }
    }

    @Test func rightClickMoveToTabsOnAMarkedTabTakesThePickedCard() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = favorite("Tab Tabs Card", in: profile)
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let page = tab("Tab Tabs Page", "tab/tabs", in: space, of: manager)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let grid = controller.sidebar.favorites
            try #require(grid.tile(for: favorite.id) as? FavoriteTile).onClick?(click(.command))
            controller.sidebar.list.mark(pages: [page])
            let menu = try #require(SidebarMenus.tabMenu(for: page, controller: controller))
            let move = try #require(menuItem("Move to Tabs", in: menu), "the mixed pick offers Move to Tabs")
            choose(move)
            #expect(Set(manager.tabs(in: space).map(\.title)) == ["Tab Tabs Page", "Tab Tabs Card"],
                    "actual \(manager.tabs(in: space).map(\.displayTitle))")
            controller.sidebarUndo.undo()
            #expect(Library.shared.isFavorite(favorite.id))
        }
    }

    @Test func rightClickOnAFolderOffersMoveToTabsAndSpace() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let page = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/folder/menu")!, title: "Folder Menu Page", to: space))
            let folder = try #require(Library.shared.addFolder(named: "Folder Menu", with: [page.id], in: space))
            let target = Library.shared.addSpace(name: "Folder menu space").id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let menu = try #require(SidebarMenus.folderMenu(for: folder, controller: controller))
            let toTabs = try #require(menuItem("Move to Tabs", in: menu), "a folder offers Move to Tabs")
            choose(toTabs)
            #expect(Library.shared.folder(folder.id) == nil, "the folder opens into tabs")
            #expect(manager.tabs(in: space).contains { $0.displayTitle == page.title },
                    "actual \(manager.tabs(in: space).map(\.displayTitle))")
            controller.sidebarUndo.undo()
            #expect(Library.shared.folder(folder.id) != nil)
            let again = try #require(SidebarMenus.folderMenu(for: try #require(Library.shared.folder(folder.id)), controller: controller))
            let move = try #require(menuItem("Move to Space", in: again), "a folder offers Move to Space")
            let targetItem = try #require(move.submenu.flatMap { menuItem("Folder menu space", in: $0) })
            choose(targetItem)
            #expect(Library.shared.spaceID(ofFolder: folder.id) == target)
            controller.sidebarUndo.undo()
            #expect(Library.shared.spaceID(ofFolder: folder.id) == space)
        }
    }

    /// A live folder alone offers Move to Space, and its feed goes with it, undoably.
    @Test func rightClickOnALiveFolderOffersMoveToSpace() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let folder = try #require(Library.shared.addLiveFolder(named: "Live Menu",
                                                                   source: .feed(URL(string: "https://example.com/live/menu")!),
                                                                   limit: 25, namedByFeed: false, in: space))
            Library.shared.setLiveItems([LiveItem(key: "p0", url: URL(string: "https://example.com/live/menu/0")!,
                                                  title: "Live Menu Page", bookmarkID: UUID())], ofFolder: folder.id)
            let target = Library.shared.addSpace(name: "Live menu space").id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let menu = try #require(SidebarMenus.folderMenu(for: try #require(Library.shared.folder(folder.id)),
                                                            controller: controller))
            let move = try #require(menuItem("Move to Space", in: menu), "a live folder offers Move to Space")
            let targetItem = try #require(move.submenu.flatMap { menuItem("Live menu space", in: $0) })
            choose(targetItem)
            #expect(Library.shared.spaceID(ofFolder: folder.id) == target)
            #expect(Library.shared.allBookmarkIDs(inFolder: folder.id).count == 1, "its page travels with it")
            controller.sidebarUndo.undo()
            #expect(Library.shared.spaceID(ofFolder: folder.id) == space)
        }
    }

    @Test func rightClickMoveToTabsTakesThePickedPinnedRows() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let pins = (0..<2).map {
                Library.shared.addBookmark(url: URL(string: "https://example.com/menu/row\($0)")!, title: "Menu Row \($0)", to: space)!
            }
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pins: pins.map(\.id))
            let menu = try #require(controller.listMenu(forMarked: pins.map { .bookmark($0.id) }))
            let move = try #require(menuItem("Move to Tabs", in: menu), "picked pinned rows offer Move to Tabs")
            choose(move)
            #expect(manager.tabs(in: space).map(\.title) == pins.map(\.title),
                    "actual \(manager.tabs(in: space).map(\.displayTitle))")
            controller.sidebarUndo.undo()
            #expect(Library.shared.bookmarks(in: space).map(\.title) == pins.map(\.title))
        }
    }

    @Test func aPickedCardSetMarksAndSwitchesTheSpaceDot() async throws {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        let profile = Library.shared.profileID(ofSpace: space)
        let favorites = [favorite("Dot One", in: profile), favorite("Dot Two", in: profile)]
        let other = Library.shared.addSpace(name: "Dot target").id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = window(manager)
        defer { controller.window?.close() }
        controller.sidebar.reloadSpaces(current: space)
        controller.sidebar.layoutSubtreeIfNeeded()
        let dot = try #require(controller.sidebar.dot(for: other) as? SpaceDotView)
        let window = try #require(controller.window)
        let target = window.convertPoint(toScreen: dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil))
        let grid = controller.sidebar.favorites
        try pick(grid, favorites.map(\.id))
        let finger = try beginCardDrag(grid, favorites[0].id)
        defer { finger.cancel() }
        finger.move(to: target)
        #expect(dot.isDropTarget, "the space dot takes the card set")
        try await Task.sleep(for: .milliseconds(650))
        #expect(manager.currentSpaceID == other, "the set switches spaces after the delay")
    }

    @Test func aCardRingKeepsItsOwnWindowsSpaceAccent() throws {
        try withLibrary {
            let profile = Library.shared.addProfile(name: "Ring profile")
            let first = Library.shared.addSpace(name: "Ring first", color: .sky, profile: profile.id).id
            let second = Library.shared.addSpace(name: "Ring second", color: .sage, profile: profile.id).id
            let favorite = favorite("Ring card", in: profile.id)
            let firstManager = TabManager(spaceID: first)
            let secondManager = TabManager(spaceID: second)
            defer { firstManager.invalidate(); secondManager.invalidate() }
            let firstWindow = window(firstManager, at: 0)
            let secondWindow = window(secondManager, at: 700)
            defer { firstWindow.window?.close(); secondWindow.window?.close() }
            secondWindow.window?.makeKey()
            let firstTile = try #require(firstWindow.sidebar.favorites.tile(for: favorite.id) as? FavoriteTile)
            let secondTile = try #require(secondWindow.sidebar.favorites.tile(for: favorite.id) as? FavoriteTile)
            firstTile.onClick?(click(.command))
            secondTile.onClick?(click(.command))
            #expect(firstTile.isMarked && secondTile.isMarked)
            let firstAccent = rgba(Brand.Theme.for(firstTile).accent, in: firstTile.effectiveAppearance)
            let secondAccent = rgba(Brand.Theme.for(secondTile).accent, in: secondTile.effectiveAppearance)
            #expect(!close(firstAccent, secondAccent), "the two spaces have different accents")
            #expect(close(rgba(firstTile.layer?.borderColor), firstAccent),
                    "the first window's ring keeps its own space: \(rgba(firstTile.layer?.borderColor)) vs \(firstAccent)")
            #expect(close(rgba(secondTile.layer?.borderColor), secondAccent),
                    "the second window's ring keeps its own space")
        }
    }
}

/// A tab dropped on a space's dot in the same window takes the whole run nested under it, as a drop into another
/// window's sidebar does: every child and grandchild, the same order and parents, one undo.
@MainActor @Suite(.serialized)
struct NestedRunSpaceDotTests {
    private func withLibrary(_ body: () throws -> Void) rethrows {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        try body()
    }

    private func withLibraryAsync(_ body: () async throws -> Void) async rethrows {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        try await body()
    }

    private func window(_ manager: TabManager) -> BrowserWindowController {
        let frame = NSRect(x: 0, y: 0, width: 640, height: 620)
        let controller = BrowserWindowController(tabManager: manager, frame: frame)
        controller.window?.setFrame(frame, display: false)
        controller.window?.orderFront(nil)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
        return controller
    }

    private func tab(_ title: String, in space: UUID, of manager: TabManager) -> Tab {
        let tab = Tab(url: URL(string: "https://example.com/\(title.lowercased())")!, title: title, spaceID: space)
        manager.adopt([tab], in: space)
        return tab
    }

    private func nest(_ child: Tab, under parent: Tab, in space: UUID, of manager: TabManager) {
        let at = manager.tabs(in: space).firstIndex { $0 === parent } ?? 0
        manager.move(child, to: at + 1, nesting: .under(parent.id))
    }

    /// A group in another space, with two members and a tab after it.
    private func targetGroup(in space: UUID, of manager: TabManager, open: Bool) throws -> UUID {
        let one = tab("Group One", in: space, of: manager)
        let two = tab("Group Two", in: space, of: manager)
        _ = tab("Group Three", in: space, of: manager)
        let group = try #require(manager.makeGroup(with: [one, two], name: "Reading"))
        nest(two, under: one, in: space, of: manager)
        manager.setGroupOpen(group, open)
        return group
    }

    /// The group row's middle in the window's own points, as a finger's move takes them.
    private func middleOfGroup(_ group: UUID, in controller: BrowserWindowController) throws -> NSPoint {
        let row = try #require(controller.sidebar.list.groupRow(group))
        return row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil)
    }

    private func expectNestedRunInside(_ group: UUID, after before: [UUID],
                                       run: (parent: Tab, child: Tab, grandchild: Tab),
                                       open: Bool, of manager: TabManager) {
        #expect(manager.tabs(inGroup: group).map(\.id) == before + [run.parent.id, run.child.id, run.grandchild.id],
                "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
        #expect(manager.tab(with: run.parent.id)?.parentID == nil)
        #expect(manager.tab(with: run.child.id)?.parentID == run.parent.id)
        #expect(manager.tab(with: run.grandchild.id)?.parentID == run.child.id)
        #expect(manager.group(group)?.isOpen == open)
    }

    /// The list drawn, then the row picked up and let go on `space`'s dot, with the dot's own switch run as the
    /// spring does. The caller sets up the marks between the reload and the drag.
    private func show(_ controller: BrowserWindowController) {
        controller.sidebar.reloadSpaces(current: controller.tabManager.currentSpaceID)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
    }

    private func dropOnDot(_ title: String, to space: UUID, in controller: BrowserWindowController) throws -> TouchCarry {
        let dot = try #require(controller.sidebar.dot(for: space))
        // The dot is in this window, so the finger takes its point there: a screen point here goes stale when the
        // window is moved, as a window manager does.
        let point = dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil)
        let finger = TouchCarry()
        TouchCarry.starting = finger
        #expect(controller.sidebar.list.debugBeginDrag("tab:\(title)"), "the row starts its drag")
        finger.move(to: point)
        controller.listSwitchSpaceDuringDrag(space)
        #expect(controller.tabManager.currentSpaceID == space, "the dot switches before the release")
        finger.release(at: point)
        return finger
    }

    @Test func aNestedTabMovesWithItsWholeHierarchyToAnotherSpaceByTheDot() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Nested run dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("Parent", in: personal, of: manager)
            let child = tab("Child", in: personal, of: manager)
            let grandchild = tab("Grandchild", in: personal, of: manager)
            let sibling = tab("Sibling", in: personal, of: manager)
            nest(child, under: parent, in: personal, of: manager)
            nest(grandchild, under: child, in: personal, of: manager)
            show(controller)
            let finger = try dropOnDot("Parent", to: other, in: controller)
            defer { finger.cancel() }
            #expect(manager.tabs(in: personal).map(\.id) == [sibling.id], "the whole run leaves")
            let moved = manager.tabs(in: other)
            #expect(moved.map(\.id) == [parent.id, child.id, grandchild.id],
                    "actual \(moved.map(\.displayTitle))")
            #expect(moved.first?.parentID == nil)
            #expect(manager.tab(with: child.id)?.parentID == parent.id)
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id)
        }
    }

    @Test func pickedNestedTabsMoveWithEveryHierarchyToAnotherSpaceByTheDot() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Picked nested dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let firstParent = tab("First Parent", in: personal, of: manager)
            let firstChild = tab("First Child", in: personal, of: manager)
            let secondParent = tab("Second Parent", in: personal, of: manager)
            let secondChild = tab("Second Child", in: personal, of: manager)
            nest(firstChild, under: firstParent, in: personal, of: manager)
            nest(secondChild, under: secondParent, in: personal, of: manager)
            show(controller)
            controller.sidebar.list.mark(pages: [firstParent, firstChild, secondParent, secondChild])
            #expect(controller.sidebar.list.marked.count == 4, "every child of both runs is picked")
            let finger = try dropOnDot("First Parent", to: other, in: controller)
            defer { finger.cancel() }
            let moved = manager.tabs(in: other)
            #expect(moved.map(\.id) == [firstParent.id, firstChild.id, secondParent.id, secondChild.id],
                    "actual \(moved.map(\.displayTitle))")
            #expect(manager.tab(with: firstChild.id)?.parentID == firstParent.id)
            #expect(manager.tab(with: secondChild.id)?.parentID == secondParent.id)
            #expect(manager.tabs(in: personal).isEmpty)
        }
    }

    @Test func aPlainTabMovedByTheDotStillLandsAtTheTop() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Plain dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let plain = tab("Plain", in: personal, of: manager)
            let staying = tab("Staying", in: personal, of: manager)
            let target = tab("Target", in: other, of: manager)
            show(controller)
            let finger = try dropOnDot("Plain", to: other, in: controller)
            defer { finger.cancel() }
            #expect(manager.tabs(in: other).map(\.id) == [plain.id, target.id],
                    "actual \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(plain.parentID == nil)
            #expect(manager.tabs(in: personal).map(\.id) == [staying.id])
        }
    }

    @Test func undoAfterADotMoveRestoresEveryParentAndTheSourceOrder() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Undo nested dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("Undo Parent", in: personal, of: manager)
            let child = tab("Undo Child", in: personal, of: manager)
            let grandchild = tab("Undo Grandchild", in: personal, of: manager)
            let sibling = tab("Undo Sibling", in: personal, of: manager)
            nest(child, under: parent, in: personal, of: manager)
            nest(grandchild, under: child, in: personal, of: manager)
            show(controller)
            let finger = try dropOnDot("Undo Parent", to: other, in: controller)
            defer { finger.cancel() }
            #expect(manager.tabs(in: other).count == 3)
            controller.sidebarUndo.undo()
            #expect(manager.tabs(in: personal).map(\.id) == [parent.id, child.id, grandchild.id, sibling.id],
                    "actual \(manager.tabs(in: personal).map(\.displayTitle))")
            #expect(manager.tabs(in: other).isEmpty)
            #expect(manager.tab(with: parent.id)?.parentID == nil)
            #expect(manager.tab(with: child.id)?.parentID == parent.id)
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id)
        }
    }

    private func rows(_ list: SidebarListView) -> [String: NSRect] {
        Dictionary(uniqueKeysWithValues: list.debugRows().map { ($0.0, $0.1) })
    }

    /// Picks up `title` in the space on show and holds it on `space`'s dot until the dot's own 0.45 second switch
    /// runs. The caller lets go, or carries on into the Tabs section the switch brought in.
    private func dragToDotAndSwitch(_ title: String, to space: UUID,
                                    in controller: BrowserWindowController) async throws -> TouchCarry {
        let dot = try #require(controller.sidebar.dot(for: space))
        // The dot is in this window, so the finger takes its point there: a screen point here goes stale when the
        // window is moved, as a window manager does.
        let point = dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil)
        let finger = TouchCarry()
        TouchCarry.starting = finger
        #expect(controller.sidebar.list.debugBeginDrag("tab:\(title)"), "the row starts its drag")
        finger.move(to: point)
        try await Task.sleep(for: .milliseconds(600))
        #expect(controller.tabManager.currentSpaceID == space, "the dot switches after its delay")
        return finger
    }

    /// The end of the Tabs section as it shows now: below the last tab row, where the drop line sits after it. The
    /// finger takes a window point: a screen point here goes stale when a window manager moves the window.
    private func endOfTabsPoint(in controller: BrowserWindowController) throws -> NSPoint {
        let window = try #require(controller.window)
        let tabs = rows(controller.sidebar.list).filter { $0.key.hasPrefix("tab:") }
        let last = try #require(tabs.max { $0.value.maxY < $1.value.maxY }?.value)
        return NSPoint(x: last.midX, y: window.frame.height - (last.maxY + 8))
    }

    /// A run dropped at the end of the Tabs section after the dot already switched the space keeps its hierarchy and
    /// its source order, exactly as a drop into another window or a release on the dot before the switch.
    @Test func aNestedRunDroppedAfterTheDotSwitchedTheSpaceKeepsItsHierarchy() async throws {
        try await withLibraryAsync {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Nested run after dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("J", in: personal, of: manager)
            let child = tab("T1", in: personal, of: manager)
            let grandchild = tab("T2", in: personal, of: manager)
            let sibling = tab("S", in: personal, of: manager)
            let targetOne = tab("Target One", in: other, of: manager)
            let targetTwo = tab("Target Two", in: other, of: manager)
            nest(child, under: parent, in: personal, of: manager)
            nest(grandchild, under: child, in: personal, of: manager)
            show(controller)
            let finger = try await dragToDotAndSwitch("J", to: other, in: controller)
            defer { finger.cancel() }
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let point = try endOfTabsPoint(in: controller)
            finger.move(to: point)
            finger.release(at: point)
            #expect(manager.tabs(in: personal).map(\.id) == [sibling.id], "the whole run leaves")
            let moved = manager.tabs(in: other)
            #expect(moved.map(\.id) == [targetOne.id, targetTwo.id, parent.id, child.id, grandchild.id],
                    "the run lands last, in order, actual \(moved.map(\.displayTitle))")
            #expect(manager.tab(with: parent.id)?.parentID == nil)
            #expect(manager.tab(with: child.id)?.parentID == parent.id, "the child keeps its parent")
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id, "the grandchild keeps its parent")
        }
    }

    @Test func aGrandchildSurvivesTheDotSwitchDrop() async throws {
        try await withLibraryAsync {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Grandchild after dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("Parent", in: personal, of: manager)
            let child = tab("Child", in: personal, of: manager)
            let grandchild = tab("Grandchild", in: personal, of: manager)
            let target = tab("Target", in: other, of: manager)
            nest(child, under: parent, in: personal, of: manager)
            nest(grandchild, under: child, in: personal, of: manager)
            show(controller)
            let finger = try await dragToDotAndSwitch("Parent", to: other, in: controller)
            defer { finger.cancel() }
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let point = try endOfTabsPoint(in: controller)
            finger.move(to: point)
            finger.release(at: point)
            let moved = manager.tabs(in: other)
            #expect(moved.map(\.id) == [target.id, parent.id, child.id, grandchild.id],
                    "actual \(moved.map(\.displayTitle))")
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id, "the grandchild stays under its parent")
            #expect(manager.tab(with: child.id)?.parentID == parent.id)
        }
    }

    @Test func undoAfterADotSwitchDropRestoresEveryParentAndTheSourceOrder() async throws {
        try await withLibraryAsync {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Undo after dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("Undo J", in: personal, of: manager)
            let child = tab("Undo T1", in: personal, of: manager)
            let grandchild = tab("Undo T2", in: personal, of: manager)
            let sibling = tab("Undo S", in: personal, of: manager)
            let target = tab("Undo Target", in: other, of: manager)
            nest(child, under: parent, in: personal, of: manager)
            nest(grandchild, under: child, in: personal, of: manager)
            show(controller)
            let finger = try await dragToDotAndSwitch("Undo J", to: other, in: controller)
            defer { finger.cancel() }
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let point = try endOfTabsPoint(in: controller)
            finger.move(to: point)
            finger.release(at: point)
            #expect(manager.tabs(in: other).map(\.id) == [target.id, parent.id, child.id, grandchild.id],
                    "actual \(manager.tabs(in: other).map(\.displayTitle))")
            controller.sidebarUndo.undo()
            #expect(manager.tabs(in: personal).map(\.id) == [parent.id, child.id, grandchild.id, sibling.id],
                    "actual \(manager.tabs(in: personal).map(\.displayTitle))")
            #expect(manager.tabs(in: other).map(\.id) == [target.id])
            #expect(manager.tab(with: parent.id)?.parentID == nil)
            #expect(manager.tab(with: child.id)?.parentID == parent.id)
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id)
        }
    }

    @Test func aPlainTabDroppedAfterTheDotSwitchStillLandsAtTheTop() async throws {
        try await withLibraryAsync {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Plain after dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let plain = tab("Plain", in: personal, of: manager)
            let staying = tab("Staying", in: personal, of: manager)
            let target = tab("Target", in: other, of: manager)
            show(controller)
            let finger = try await dragToDotAndSwitch("Plain", to: other, in: controller)
            defer { finger.cancel() }
            // Let go on the dot after the switch, as the step before did.
            let dot = try #require(controller.sidebar.dot(for: other))
            let point = dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil)
            finger.release(at: point)
            #expect(manager.tabs(in: other).map(\.id) == [plain.id, target.id],
                    "actual \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(plain.parentID == nil)
            #expect(manager.tabs(in: personal).map(\.id) == [staying.id])
        }
    }

    /// A picked nested run let go on a closed group's row after the dot switched the space: it lands inside, last,
    /// with every parent, and the group stays closed. One undo puts the run and the group back.
    @Test func aNestedRunDroppedOnAGroupByTheDotLandsInside() async throws {
        try await withLibraryAsync {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Dot group run target").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("J", in: personal, of: manager)
            let child = tab("T1", in: personal, of: manager)
            let grandchild = tab("T2", in: personal, of: manager)
            let sibling = tab("S", in: personal, of: manager)
            nest(child, under: parent, in: personal, of: manager)
            nest(grandchild, under: child, in: personal, of: manager)
            let group = try targetGroup(in: other, of: manager, open: false)
            let before = manager.tabs(inGroup: group).map(\.id)
            show(controller)
            controller.sidebar.list.mark(pages: [parent, child, grandchild])
            let finger = try await dragToDotAndSwitch("J", to: other, in: controller)
            defer { finger.cancel() }
            controller.sidebar.list.refreshDuringDrag()
            controller.sidebar.list.layoutSubtreeIfNeeded()
            let point = try middleOfGroup(group, in: controller)
            finger.move(to: point)
            finger.release(at: point)

            expectNestedRunInside(group, after: before, run: (parent, child, grandchild), open: false, of: manager)
            #expect(manager.tabs(in: personal).map(\.id) == [sibling.id], "the whole run leaves Personal")

            controller.sidebarUndo.undo()
            #expect(manager.tabs(in: personal).map(\.id) == [parent.id, child.id, grandchild.id, sibling.id],
                    "actual \(manager.tabs(in: personal).map(\.displayTitle))")
            #expect(manager.tab(with: child.id)?.parentID == parent.id)
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id)
            #expect(manager.tabs(inGroup: group).map(\.id) == before)
            #expect(manager.group(group)?.isOpen == false)
        }
    }

    /// The same run after a space swipe changed the window: it lands last in the open group, which stays open, and
    /// one undo takes it back.
    @Test func aNestedRunDroppedOnAGroupByTheSwipeLandsInside() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Swipe group run target").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("J", in: personal, of: manager)
            let child = tab("T1", in: personal, of: manager)
            let grandchild = tab("T2", in: personal, of: manager)
            let sibling = tab("S", in: personal, of: manager)
            nest(child, under: parent, in: personal, of: manager)
            nest(grandchild, under: child, in: personal, of: manager)
            let group = try targetGroup(in: other, of: manager, open: true)
            let before = manager.tabs(inGroup: group).map(\.id)
            show(controller)
            controller.sidebar.list.mark(pages: [parent, child, grandchild])
            let finger = TouchCarry()
            TouchCarry.starting = finger
            defer { finger.cancel() }
            #expect(controller.sidebar.list.debugBeginDrag("tab:J"), "the row starts its drag")
            // The swipe switches the space under the drag, as the trackpad does.
            #expect(controller.sidebar.onSwipeSpace?(1) == true, "the swipe changes the space")
            #expect(manager.currentSpaceID == other)
            // The swiped-in list is the one the line reads.
            show(controller)
            controller.sidebar.list.refreshDuringDrag()
            let point = try middleOfGroup(group, in: controller)
            finger.move(to: point)
            finger.release(at: point)

            expectNestedRunInside(group, after: before, run: (parent, child, grandchild), open: true, of: manager)
            #expect(manager.tabs(in: personal).map(\.id) == [sibling.id], "the whole run leaves Personal")

            controller.sidebarUndo.undo()
            #expect(manager.tabs(in: personal).map(\.id) == [parent.id, child.id, grandchild.id, sibling.id],
                    "actual \(manager.tabs(in: personal).map(\.displayTitle))")
            #expect(manager.tab(with: child.id)?.parentID == parent.id)
            #expect(manager.tab(with: grandchild.id)?.parentID == child.id)
            #expect(manager.tabs(inGroup: group).map(\.id) == before)
            #expect(manager.group(group)?.isOpen == true)
        }
    }

    /// A parent and its last child picked, moved by the dot: only those two go, and the rest stay one level up.
    @Test func aPickedSubsetMovesOnlyThePickedTabsByTheDot() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Picked subset dot").id
            let manager = TabManager(spaceID: personal)
            defer { manager.invalidate() }
            let controller = window(manager)
            defer { controller.window?.close() }
            let parent = tab("Parent", in: personal, of: manager)
            let first = tab("First", in: personal, of: manager)
            let second = tab("Second", in: personal, of: manager)
            let last = tab("Last", in: personal, of: manager)
            first.parentID = parent.id
            second.parentID = parent.id
            last.parentID = parent.id
            manager.structureChanged()
            show(controller)
            controller.sidebar.list.mark(pages: [parent, last])
            let finger = try dropOnDot("Parent", to: other, in: controller)
            defer { finger.cancel() }
            #expect(manager.tabs(in: other).map(\.id) == [parent.id, last.id],
                    "actual \(manager.tabs(in: other).map(\.displayTitle))")
            #expect(manager.tab(with: last.id)?.parentID == parent.id, "the picked child keeps its parent")
            #expect(manager.tabs(in: personal).map(\.id) == [first.id, second.id],
                    "actual \(manager.tabs(in: personal).map(\.displayTitle))")
            #expect(manager.tab(with: first.id)?.parentID == nil, "left behind, one level up")
            #expect(manager.tab(with: second.id)?.parentID == nil, "left behind, one level up")
        }
    }
}
