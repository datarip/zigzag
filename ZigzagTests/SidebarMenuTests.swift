import AppKit
import Testing
import WebKit
@testable import Zigzag

/// The sidebar's own menus, the + and a right-click on its empty space: Zigzag's drawn menu, the same items in the
/// same order, with the shortcuts the menu bar gives them, and the keys a menu takes.
@MainActor
struct SidebarMenuTests {
    @Test func plusOffersTabFolderThenSpace() {
        #expect(SidebarMenus.addEntries(isPrivate: false) == [.newTab, .newFolder, .newLiveFolder, .newSpace])
    }

    @Test func emptySpaceMatchesThePlusWithEditSpace() {
        #expect(SidebarMenus.blankEntries(isPrivate: false) == [.newTab, .newFolder, .newLiveFolder, .separator, .editSpace, .newSpace])
        // The same items as the +, in the same order.
        #expect(SidebarMenus.blankEntries(isPrivate: false).filter { $0 != .separator && $0 != .editSpace } == SidebarMenus.addEntries(isPrivate: false))
    }

    @Test func privateWindowOnlyMakesTabs() {
        #expect(SidebarMenus.blankEntries(isPrivate: true) == [.newTab])
        #expect(SidebarMenus.addEntries(isPrivate: true) == [.newTab])
    }

    @Test func everyItemHasASymbolAndTheMenuBarsShortcut() {
        for entry in SidebarMenus.blankEntries(isPrivate: false) where entry != .separator {
            #expect(SidebarMenus.symbol(of: entry) != nil)
            #expect(!SidebarMenus.title(of: entry).isEmpty)
        }
        #expect(SidebarMenus.action(of: .newTab) == #selector(BrowserWindowController.newTab(_:)))
        #expect(SidebarMenus.action(of: .newSpace) == #selector(BrowserWindowController.newSpace(_:)))
        #expect(SidebarMenus.action(of: .editSpace) == #selector(BrowserWindowController.renameSpace(_:)))
        // No menu bar item makes a folder, so it shows no shortcut rather than an invented one.
        #expect(SidebarMenus.action(of: .newFolder) == nil)
        #expect(SidebarMenus.action(of: .newLiveFolder) == nil)
        // It opens a sheet first.
        #expect(SidebarMenus.title(of: .newLiveFolder).hasSuffix("…"))
        // New Space makes the space at once, as New Folder does: no ellipsis, the same as in the menu bar.
        #expect(SidebarMenus.title(of: .newSpace) == String(localized: "New Space", comment: "View menu item."))
        #expect(SidebarMenus.title(of: .editSpace).hasSuffix("…"))
    }

    @Test func aShortcutIsFoundAsTheFullListFindsIt() {
        let items = Shortcuts.allItems
        #expect(!items.isEmpty)
        for action in Set(items.compactMap(\.action)) {
            #expect(Shortcuts.item(for: action) === items.first { $0.action == action }, "\(action)")
        }
        #expect(Shortcuts.item(for: #selector(NSObject.description)) == nil)
    }

    // MARK: The drawn menu

    private func host() -> (NSWindow, NSView) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        window.contentView = content
        let anchor = NSView(frame: NSRect(x: 200, y: 20, width: 26, height: 26))
        content.addSubview(anchor)
        return (window, anchor)
    }

    private func key(_ code: UInt16, _ characters: String = "", in window: NSWindow) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                         characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
    }

    private func entries(_ chosen: @escaping (String) -> Void) -> [MenuPanel.Entry] {
        ["New Tab", "New Folder", "New Space"].map { title in
            .item(MenuPanel.Item(title: title, symbol: "plus", shortcut: title == "New Tab" ? "⌘T" : "") { chosen(title) })
        }
    }

    @Test func opensJustAboveThePlusAlignedToIt() throws {
        let (window, anchor) = host()
        let menu = try #require(MenuPanel.show(entries { _ in }, from: anchor, placement: .aboveTrailing))
        defer { menu.close(animated: false) }
        let frame = menu.convert(menu.bounds, to: nil)
        let button = anchor.convert(anchor.bounds, to: nil)
        #expect(abs(frame.maxX - button.maxX) < 0.5)
        #expect(frame.minY >= button.maxY)
        #expect(frame.minY - button.maxY <= Tokens.Space.x1 + 0.5)
        #expect(menu.itemTitles == ["New Tab", "New Folder", "New Space"])
        _ = window
    }

    @Test func rightClickOpensUnderThePointer() throws {
        let (_, anchor) = host()
        let point = NSPoint(x: 120, y: 400)
        let menu = try #require(MenuPanel.show(entries { _ in }, from: anchor, placement: .at(point)))
        defer { menu.close(animated: false) }
        let frame = menu.convert(menu.bounds, to: nil)
        #expect(abs(frame.minX - point.x) < 0.5)
        #expect(abs(frame.maxY - point.y) < 0.5)
    }

    /// Short of room below, the menu slides up only as far as it must, as macOS's does, never flipped whole above.
    @Test func rightClickNearTheBottomSlidesUpJustEnough() throws {
        let (window, anchor) = host()
        let area = try #require(window.contentView).bounds
        let point = NSPoint(x: 120, y: area.minY + 40)
        let menu = try #require(MenuPanel.show(entries { _ in }, from: anchor, placement: .at(point)))
        defer { menu.close(animated: false) }
        let frame = menu.convert(menu.bounds, to: nil)
        // Its bottom rests on the window's margin, so its top is no higher than it needs to be.
        #expect(frame.minY >= area.minY)
        #expect(frame.minY - area.minY <= 12)
        #expect(frame.maxY > point.y)
    }

    @Test func aShortcutWidensTheMenuToFitIt() throws {
        let (_, anchor) = host()
        let plain = try #require(MenuPanel.show([.item(MenuPanel.Item(title: "New Tab") {})], from: anchor))
        let plainWidth = plain.frame.width
        plain.close(animated: false)
        let keyed = try #require(MenuPanel.show([.item(MenuPanel.Item(title: "New Tab", shortcut: "⌥⌘N") {})], from: anchor))
        defer { keyed.close(animated: false) }
        #expect(keyed.frame.width > plainWidth)
    }

    @Test func arrowsMoveReturnPicksEscapeCloses() throws {
        let (window, anchor) = host()
        var picked: String?
        let menu = try #require(MenuPanel.show(entries { picked = $0 }, from: anchor, placement: .aboveTrailing))
        #expect(menu.highlightedIndex == nil)
        #expect(menu.handleKey(key(125, in: window)))
        #expect(menu.highlightedIndex == 0)
        #expect(menu.handleKey(key(125, in: window)))
        #expect(menu.highlightedIndex == 1)
        #expect(menu.handleKey(key(126, in: window)))
        #expect(menu.highlightedIndex == 0)
        // Up from the first stays there; End goes to the last.
        #expect(menu.handleKey(key(126, in: window)))
        #expect(menu.highlightedIndex == 0)
        #expect(menu.handleKey(key(119, in: window)))
        #expect(menu.highlightedIndex == 2)
        #expect(menu.handleKey(key(36, "\r", in: window)))
        #expect(picked == "New Space")
        #expect(MenuPanel.current == nil)

        let again = try #require(MenuPanel.show(entries { picked = $0 }, from: anchor, placement: .aboveTrailing))
        picked = nil
        #expect(again.handleKey(key(53, in: window)))
        #expect(picked == nil)
        #expect(MenuPanel.current == nil)
    }

    @Test func aButtonsMenuOpensInwardFromTheRightHalf() throws {
        let (_, left) = host()
        let leftMenu = try #require(MenuPanel.show(entries { _ in }, from: left))
        let leftFrame = leftMenu.convert(leftMenu.bounds, to: nil), leftButton = left.convert(left.bounds, to: nil)
        leftMenu.close(animated: false)
        #expect(abs(leftFrame.minX - leftButton.minX) < 0.5)

        let (window, _) = host()
        let right = NSView(frame: NSRect(x: 680, y: 500, width: 110, height: 28))
        window.contentView?.addSubview(right)
        let rightMenu = try #require(MenuPanel.show(entries { _ in }, from: right))
        defer { rightMenu.close(animated: false) }
        let frame = rightMenu.convert(rightMenu.bounds, to: nil), button = right.convert(right.bounds, to: nil)
        #expect(abs(frame.maxX - button.maxX) < 0.5)
        #expect(abs(frame.maxY - (button.minY - Tokens.Space.x1)) < 0.5)
        #expect(frame.maxX <= 800)
    }

    @Test func isAMenuOfMenuItemsForVoiceOver() throws {
        let (_, anchor) = host()
        let menu = try #require(MenuPanel.show(entries { _ in }, from: anchor, placement: .aboveTrailing))
        defer { menu.close(animated: false) }
        #expect(menu.accessibilityRole() == .menu)
        let items = (menu.accessibilityChildren() ?? []).compactMap { $0 as? NSView }
        #expect(items.count == 3)
        #expect(items.allSatisfy { $0.accessibilityRole() == .menuItem })
        #expect(items.first?.accessibilityLabel() == "New Tab")
    }

    // MARK: Submenus

    /// "Copy Link", then "Move To" with "Work" and "Home" inside.
    private func nested(_ chosen: @escaping (String) -> Void) -> [MenuPanel.Entry] {
        let spaces: [MenuPanel.Entry] = ["Work", "Home"].map { title in .item(MenuPanel.Item(title: title, symbol: "square") { chosen(title) }) }
        return [.item(MenuPanel.Item(title: "Copy Link", symbol: "link") { chosen("Copy Link") }),
                .item(MenuPanel.Item(title: "Move To", symbol: "arrow.right.square", submenu: spaces) { chosen("Move To") })]
    }

    @Test func rightOpensASubmenuLeftClosesOnlyIt() throws {
        let (window, anchor) = host()
        var picked: String?
        let menu = try #require(MenuPanel.show(nested { picked = $0 }, from: anchor, placement: .at(NSPoint(x: 100, y: 400))))
        defer { menu.close(animated: false) }
        #expect(menu.handleKey(key(125, in: window)))
        #expect(menu.handleKey(key(125, in: window)))
        #expect(menu.highlightedIndex == 1)
        // Right on Move To: its submenu, first item lit, beside it on the right.
        #expect(menu.handleKey(key(124, in: window)))
        let sub = try #require(menu.openSubmenu)
        #expect(sub.itemTitles == ["Work", "Home"])
        #expect(sub.highlightedIndex == 0)
        #expect(sub.convert(sub.bounds, to: nil).minX >= menu.convert(menu.bounds, to: nil).maxX)
        // The keys go to it now.
        #expect(menu.handleKey(key(125, in: window)))
        #expect(sub.highlightedIndex == 1)
        // Left closes the submenu alone; Move To stays lit.
        #expect(menu.handleKey(key(123, in: window)))
        #expect(menu.openSubmenu == nil)
        #expect(MenuPanel.current === menu)
        #expect(menu.highlightedIndex == 1)
        #expect(picked == nil)
    }

    @Test func returnOpensASubmenuAndChoosingInsideClosesEveryMenu() throws {
        let (window, anchor) = host()
        var picked: String?
        let menu = try #require(MenuPanel.show(nested { picked = $0 }, from: anchor, placement: .at(NSPoint(x: 100, y: 400))))
        #expect(menu.handleKey(key(125, in: window)))
        #expect(menu.handleKey(key(119, in: window)))
        // Return on an item with a submenu opens it rather than running anything.
        #expect(menu.handleKey(key(36, "\r", in: window)))
        let sub = try #require(menu.openSubmenu)
        #expect(picked == nil)
        // Esc in the submenu closes only it.
        #expect(menu.handleKey(key(53, in: window)))
        #expect(menu.openSubmenu == nil)
        #expect(MenuPanel.current === menu)
        #expect(menu.handleKey(key(124, in: window)))
        #expect(menu.openSubmenu !== sub)
        #expect(menu.handleKey(key(125, in: window)))
        #expect(menu.handleKey(key(36, "\r", in: window)))
        #expect(picked == "Home")
        #expect(MenuPanel.current == nil)
        #expect(menu.superview == nil || menu.openSubmenu == nil)
    }

    @Test func aSubmenuOpensInwardAtTheWindowsRightEdge() throws {
        let (window, anchor) = host()
        let menu = try #require(MenuPanel.show(nested { _ in }, from: anchor, placement: .at(NSPoint(x: 700, y: 400))))
        defer { menu.close(animated: false) }
        #expect(menu.handleKey(key(125, in: window)))
        #expect(menu.handleKey(key(119, in: window)))
        #expect(menu.handleKey(key(124, in: window)))
        let sub = try #require(menu.openSubmenu)
        let frame = sub.convert(sub.bounds, to: nil)
        #expect(frame.maxX <= menu.convert(menu.bounds, to: nil).minX)
        #expect(frame.maxX <= 800)
    }

    @Test func aSubmenuItemShowsAChevronNotACheck() throws {
        let (_, anchor) = host()
        let menu = try #require(MenuPanel.show(nested { _ in }, from: anchor))
        defer { menu.close(animated: false) }
        let items = (menu.accessibilityChildren() ?? []).compactMap { $0 as? NSView }
        #expect(items.map { $0.accessibilityRole() } == [.menuItem, .menuButton])
    }

    // MARK: AppKit menus drawn

    @Test func anAppKitMenuKeepsItsItemsWhenDrawn() throws {
        var ran: [String] = []
        let menu = SidebarMenus.menu([
            [SidebarMenus.Item("Reload Page", symbol: "arrow.clockwise") { ran.append("reload") }],
            [SidebarMenus.Item("Delete Space", symbol: "trash", destructive: true, enabled: false) { ran.append("delete") }],
            [SidebarMenus.Submenu("Move To", symbol: "arrow.right.square", [SidebarMenus.Item("Work") { ran.append("work") }])],
        ])
        let large = SidebarMenus.Item("Large Space Names", symbol: "textformat.size") {}
        large.state = .on
        menu.addItem(large)
        let keyed = SidebarMenus.withShortcut(SidebarMenus.Item("Close Tab", symbol: "xmark") {}, of: #selector(BrowserWindowController.closeTab(_:)))
        menu.addItem(keyed)
        menu.insertItem(.sectionHeader(title: "Profile"), at: 0)

        let entries = MenuPanel.entries(from: menu)
        var titles: [String] = []
        var items: [MenuPanel.Item] = []
        for entry in entries {
            switch entry {
            case .item(let item): titles.append(item.title); items.append(item)
            case .header(let text): titles.append("# " + text)
            case .separator: titles.append("-")
            case .note: titles.append("note")
            }
        }
        #expect(titles == ["# Profile", "Reload Page", "-", "Delete Space", "-", "Move To", "Large Space Names", "Close Tab"])
        #expect(items.allSatisfy { $0.symbol != nil })
        let delete = try #require(items.first { $0.title == "Delete Space" })
        #expect(delete.isDestructive && !delete.isEnabled)
        #expect(items.first { $0.title == "Large Space Names" }?.isChecked == true)
        #expect(items.first { $0.title == "Close Tab" }?.shortcut == Shortcuts.keys(for: #selector(BrowserWindowController.closeTab(_:))))
        let move = try #require(items.first { $0.title == "Move To" })
        guard case .item(let work)? = move.submenu?.first else { Issue.record("no submenu"); return }
        items.first { $0.title == "Reload Page" }?.action()
        work.action()
        #expect(ran == ["reload", "work"])
    }

    /// A help button's lines open in the drawn menu's panel, not a system popover: wrapped to its width, read as a
    /// popover, closed by Esc or the button again.
    @Test func aNoteOpensInTheDrawnPanel() throws {
        let (window, anchor) = host()
        let text = NSAttributedString(string: String(repeating: "Matches pages on the exact hostname you enter. ", count: 4))
        let menu = try #require(MenuPanel.show([.note(text)], from: anchor, minWidth: 300))
        #expect(MenuPanel.current === menu)
        #expect(menu.accessibilityRole() == .popover)
        #expect(menu.itemTitles.isEmpty)
        #expect(menu.frame.width >= 300)
        // Several lines, all inside it.
        #expect(menu.frame.height > Tokens.Page.controlHeight * 2)
        #expect(menu.handleKey(key(53, "\u{1b}", in: window)))
        #expect(MenuPanel.current == nil)
    }

    @Test func theMatchTypeHelpTogglesItsPanel() throws {
        let (window, anchor) = host()
        let help = SiteRouteSheet.matchHelpButton()
        help.frame = anchor.frame
        anchor.superview?.addSubview(help)
        #expect(help.accessibilityPerformPress())
        let menu = try #require(MenuPanel.current)
        #expect(menu.anchor === help)
        #expect(menu.accessibilityRole() == .popover)
        #expect(help.accessibilityPerformPress())
        #expect(MenuPanel.current == nil)
        _ = window
    }
}

/// The right-click menus of the sidebar's rows (#327): what's about this row first, then sections in a set order
/// with close last, only items that would do something, and the menu bar's keys on the tab you're on.
@MainActor
struct SidebarRowMenuTests {
    /// A window over a fresh manager with tabs `titles` in the first space and a second space to move to; the
    /// library is restored after.
    /// `local`: blank pages, so tabs can be woken without reaching the network.
    private func inWindow(_ titles: [String], isPrivate: Bool = false, local: Bool = false, _ body: (BrowserWindowController, [Tab], UUID) throws -> Void) rethrows {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        // A library this Mac already has may keep folders in its first space, which turns these menus' "Add … to New
        // Folder" into "Add … to Folder". The snapshot puts them back afterwards.
        for folder in Library.shared.folders(in: space) { Library.shared.removeFolder(folder.id) }
        if Library.shared.spaces.count < 2 { _ = Library.shared.addSpace(name: "Other") }
        let manager = TabManager(spaceID: space, isPrivate: isPrivate)
        defer { manager.invalidate() }
        let tabs = titles.enumerated().map { i, title in Tab(url: URL(string: local ? "about:blank#\(i)" : "https://example.com/menu/\(i)")!, title: title, spaceID: space) }
        manager.adopt(tabs, in: space)
        manager.select(tabs[0])
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        try body(controller, tabs, space)
    }

    /// Titles, "-" for a separator.
    private func titles(_ menu: NSMenu) -> [String] { menu.items.map { $0.isSeparatorItem ? "-" : $0.title } }

    private func run(_ item: NSMenuItem?) throws {
        let item = try #require(item)
        NSApp.sendAction(try #require(item.action), to: item.target, from: item)
    }

    private func cardClick(_ flags: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: flags, timestamp: 0,
                           windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func deleteKey(_ flags: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                         characters: "\u{7F}", charactersIgnoringModifiers: "\u{7F}", isARepeat: false, keyCode: 51)!
    }

    /// The grid the window has now, after the library gained a favorite or a pinned page in the test.
    private func reloadCards(_ controller: BrowserWindowController) {
        let profile = controller.tabManager.profile.id
        controller.sidebar.favorites.reload(favorites: Library.shared.favoriteTiles(in: profile), selectedID: nil)
        controller.reloadPinnedTiles()
        controller.sidebar.layoutSubtreeIfNeeded()
    }

    @Test func aTabsMenuIsGroupedWithCloseLast() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, _ in
            let menu = SidebarMenus.tabMenu(for: tabs[1], controller: controller)
            #expect(titles(menu) == ["Reload Page", "Duplicate Tab", "Mute Tab", "Copy Link", "-",
                                     "Pin Tab", "Bookmark Page…", "Add to Favorites", "New Group with Tab", "-",
                                     "Open in Split View", "Move To", "-",
                                     "Rename", "Change Icon…", "-",
                                     "Close Tab", "Close Tabs Below", "Close Other Tabs", "Delete Tab"])
            // Translate is the page's own now, and nothing shows dimmed.
            #expect(!titles(menu).contains(PageTranslator.menuTitle(translated: false)))
            #expect(menu.items.allSatisfy { $0.isSeparatorItem || $0.isEnabled })
            // One list of where the tab can go.
            let places = try #require(menu.items.first { $0.title == "Move To" }?.submenu)
            #expect(Array(titles(places).prefix(3)) == ["New Window", "Zigzag Mini", "-"])
            #expect(places.items.count > 3)
            // Every tab's menu shows the menu bar's keys, the one you're on or not.
            #expect(menu.items.first { $0.title == "Reload Page" }?.keyEquivalent == "r")
            #expect(menu.items.first { $0.title == "Close Tab" }?.keyEquivalent == "w")
        }
    }

    @Test func aRunningTabCanBePutToSleepFromItsMenu() throws {
        try inWindow(["A", "B", "C"], local: true) { controller, tabs, _ in
            // Not running: nothing to put to sleep.
            #expect(!titles(SidebarMenus.tabMenu(for: tabs[1], controller: controller)).contains("Suspend Page"))
            tabs[1].ensureWebView()
            let menu = SidebarMenus.tabMenu(for: tabs[1], controller: controller)
            #expect(Array(titles(menu).prefix(3)) == ["Reload Page", "Suspend Page", "Duplicate Tab"])
            try run(menu.items.first { $0.title == "Suspend Page" })
            #expect(tabs[1].isAsleep && !tabs[1].isLoaded)
            #expect(tabs[1].notLoadedNote == "You put it to sleep. Loads when you click it.")
            #expect(controller.tabManager.selectedTab === tabs[0])
        }
    }

    @Test func aTabCanBeMutedBeforeItPlays() throws {
        try inWindow(["A", "B", "C"], local: true) { controller, tabs, space in
            // Not running and silent: Mute Tab is with the page's actions.
            let menu = SidebarMenus.tabMenu(for: tabs[1], controller: controller)
            #expect(Array(titles(menu).prefix(3)) == ["Reload Page", "Duplicate Tab", "Mute Tab"])
            try run(menu.items.first { $0.title == "Mute Tab" })
            #expect(tabs[1].isMuted)
            // Muted, Unmute Tab leads the menu as it always has.
            #expect(Array(titles(SidebarMenus.tabMenu(for: tabs[1], controller: controller)).prefix(2)) == ["Unmute Tab", "-"])
            // Its page starts muted, and stays muted after a reload and after sleeping.
            let webView = tabs[1].ensureWebView()
            #expect(webView.pageMutedState.map(WKWebView.isAudioMuted) == true)
            tabs[1].reload()
            #expect(webView.pageMutedState.map(WKWebView.isAudioMuted) == true)
            controller.suspendWithToast([tabs[1]])
            #expect(tabs[1].isAsleep && tabs[1].isMuted)
            #expect(tabs[1].ensureWebView().pageMutedState.map(WKWebView.isAudioMuted) == true)
            // A pinned page that's open has it too.
            controller.tabManager.bookmarkTab(tabs[2], in: space)
            let pin = try #require(tabs[2].bookmarkID.flatMap(Library.shared.bookmark))
            try run(SidebarMenus.bookmarkMenu(for: pin, controller: controller).items.first { $0.title == "Mute Tab" })
            #expect(tabs[2].isMuted)
            #expect(SidebarMenus.bookmarkMenu(for: pin, controller: controller).items.first?.title == "Unmute Tab")
        }
    }

    @Test func theTabYoureOnGoesOutOfSightAsItSleeps() throws {
        try inWindow(["A", "B"], local: true) { controller, tabs, _ in
            tabs[0].ensureWebView()
            #expect(controller.tabManager.maySuspend(tabs[0]))
            controller.suspendPage(nil)
            #expect(controller.tabManager.selectedTab === tabs[1])
            #expect(tabs[0].isAsleep)
        }
    }

    @Test func theOnlyTabHasNowhereToGoAndStaysAwake() throws {
        try inWindow(["A"], local: true) { controller, tabs, _ in
            tabs[0].ensureWebView()
            #expect(!controller.tabManager.maySuspend(tabs[0]))
            #expect(!titles(SidebarMenus.tabMenu(for: tabs[0], controller: controller)).contains("Suspend Page"))
        }
    }

    @Test func pickedTabsSleepTogether() throws {
        try inWindow(["A", "B", "C"], local: true) { controller, tabs, _ in
            tabs[1].ensureWebView()
            tabs[2].ensureWebView()
            let menu = SidebarMenus.markedMenu(for: [.tab(tabs[1].id), .tab(tabs[2].id)], controller: controller)
            #expect(Array(titles(menu).prefix(2)) == ["Suspend 2 Pages", "-"])
            try run(menu.items.first)
            #expect(tabs[1].isAsleep && tabs[2].isAsleep)
        }
    }

    /// One page of a split you're on sleeps and leaves the split; you stay on the other.
    @Test func onePageOfASplitSleepsAndTheOtherStaysShown() throws {
        try inWindow(["A", "B", "C"], local: true) { controller, tabs, _ in
            let manager = controller.tabManager
            manager.makeSplit(tabs[0], with: tabs[1])
            manager.select(tabs[0])
            tabs[0].ensureWebView()
            #expect(manager.maySuspend(tabs[0]))
            controller.suspendPage(nil)
            #expect(tabs[0].isAsleep)
            #expect(manager.split(for: tabs[1]) == nil)
            #expect(manager.selectedTab === tabs[1])
            #expect(!tabs[1].isAsleep)
        }
    }

    @Test func theSplitPageYoureNotInSleepsAndYouStay() throws {
        try inWindow(["A", "B", "C"], local: true) { controller, tabs, _ in
            let manager = controller.tabManager
            manager.makeSplit(tabs[0], with: tabs[1])
            manager.select(tabs[0])
            controller.suspendWithToast([tabs[1]])
            #expect(tabs[1].isAsleep)
            #expect(manager.split(for: tabs[0]) == nil)
            #expect(manager.selectedTab === tabs[0])
        }
    }

    /// Text you typed keeps the page awake, and you're not moved off it first.
    @Test func aPageWithTypedTextKeepsYouOnIt() async throws {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        // A library this Mac already has may keep folders in its first space, which turns these menus' "Add … to New
        // Folder" into "Add … to Folder". The snapshot puts them back afterwards.
        for folder in Library.shared.folders(in: space) { Library.shared.removeFolder(folder.id) }
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let tabs = ["A", "B"].enumerated().map { i, title in Tab(url: URL(string: "about:blank#\(i)")!, title: title, spaceID: space) }
        manager.adopt(tabs, in: space)
        manager.select(tabs[0])
        let page = tabs[0].ensureWebView()
        page.loadHTMLString("<html><body><input id='note'></body></html>", baseURL: URL(string: "https://example.com/"))
        var ready = false
        for _ in 0..<200 where !ready {
            try await Task.sleep(for: .milliseconds(50))
            guard tabs[0].hasLoadedOnce, !page.isLoading else { continue }
            ready = (try? await page.evaluateJavaScript("!!document.getElementById('note')")) as? Bool == true
        }
        try #require(ready)
        _ = try await page.evaluateJavaScript("const el = document.getElementById('note'); el.value = 'half written'; window.__zigzagTyped.add(el); true",
                                              in: nil, contentWorld: .defaultClient)
        let why = await withCheckedContinuation { (done: CheckedContinuation<Tab.StaysAwake, Never>) in
            manager.suspend(chosen: [tabs[0]]) { _, why in done.resume(returning: why) }
        }
        #expect(why == .typedText)
        #expect(manager.selectedTab === tabs[0])
        #expect(tabs[0].isLoaded && !tabs[0].isAsleep)
    }

    @Test func theTabYoureOnShowsTheMenuBarsKeys() throws {
        try inWindow(["A", "B"]) { controller, tabs, _ in
            let menu = SidebarMenus.tabMenu(for: tabs[0], controller: controller)
            // Nothing to split it with but itself.
            #expect(!titles(menu).contains("Open in Split View"))
            // Nothing below the last tab to close.
            #expect(!titles(SidebarMenus.tabMenu(for: tabs[1], controller: controller)).contains("Close Tabs Below"))
            let keyed: [(String, Selector)] = [("Reload Page", #selector(BrowserWindowController.reloadPage(_:))), ("Copy Link", #selector(BrowserWindowController.copyPageURL(_:))),
                                               ("Pin Tab", #selector(BrowserWindowController.toggleBookmark(_:))), ("Close Tab", #selector(BrowserWindowController.closeTab(_:)))]
            for (title, action) in keyed {
                let bar = Shortcuts.allItems.first { $0.action == action }
                let item = try #require(menu.items.first { $0.title == title })
                #expect(item.keyEquivalent == (bar?.keyEquivalent ?? ""), "\(title)")
                if let bar { #expect(item.keyEquivalentModifierMask == bar.keyEquivalentModifierMask, "\(title)") }
            }
        }
    }

    @Test func aPinnedPageOnItsAddressOffersNoWayBack() throws {
        try inWindow(["A", "B"]) { controller, tabs, space in
            controller.tabManager.bookmarkTab(tabs[0], in: space)
            let id = try #require(tabs[0].bookmarkID)
            controller.tabManager.select(tabs[1])
            let menu = SidebarMenus.bookmarkMenu(for: try #require(Library.shared.bookmark(id)), controller: controller)
            #expect(titles(menu) == ["Mute Tab", "Copy Link", "-",
                                     "Unpin Tab", "Bookmark Page…", "Add to Favorites", "Add to New Folder", "Move to Space", "-",
                                     "Open in Split View", "Show as Tile", "-",
                                     "Rename", "Change Icon…", "-",
                                     "Unload Page", "Remove Pinned Page", "Delete Pinned Page"])
        }
    }

    @Test func aPinnedPageThatWanderedOffLeadsWithGoingBackOrKeepingIt() throws {
        try inWindow(["A", "B"]) { controller, tabs, space in
            controller.tabManager.bookmarkTab(tabs[0], in: space)
            let id = try #require(tabs[0].bookmarkID)
            Library.shared.updateBookmark(id, url: URL(string: "https://example.com/home")!)
            let menu = SidebarMenus.bookmarkMenu(for: try #require(Library.shared.bookmark(id)), controller: controller)
            #expect(Array(titles(menu).prefix(4)) == ["Back to Pinned Page", "Set Current Page as Pinned", "Separate from Pinned Tab", "-"])
            // Kept: the pinned address becomes the page it shows now, and there's nothing to go back to.
            try run(menu.items.first { $0.title == "Set Current Page as Pinned" })
            #expect(Library.shared.bookmark(id)?.url == tabs[0].url)
            #expect(!titles(SidebarMenus.bookmarkMenu(for: try #require(Library.shared.bookmark(id)), controller: controller)).contains("Back to Pinned Page"))
        }
    }

    private func pins(_ names: [String], in space: UUID) -> [Bookmark] {
        names.compactMap { Library.shared.addBookmark(url: URL(string: "https://example.com/pin/\($0)")!, title: $0, to: space) }
    }

    /// ⌘Z puts back only what was removed, so folding a folder since doesn't stop it.
    @Test func removedPinsComeBackAfterAFolderFolds() throws {
        try inWindow(["A"]) { controller, _, space in
            let pages = pins(["x", "y", "z"], in: space)
            let folder = try #require(Library.shared.addFolder(named: "F", with: [pages[2].id], in: space))
            let order = Library.shared.bookmarks(in: space).map(\.id)
            controller.removePinnedWithUndo([pages[1].id])
            #expect(Library.shared.bookmark(pages[1].id) == nil)
            controller.listSetFolderOpen(folder.id, false)
            controller.sidebarUndo.undo()
            #expect(Library.shared.bookmarks(in: space).map(\.id) == order)
            #expect(Library.shared.folder(folder.id)?.isOpen == false)
            controller.sidebarUndo.redo()
            #expect(Library.shared.bookmark(pages[1].id) == nil)
        }
    }

    @Test func aRemovedFolderComesBackAfterALiveFolderFetches() throws {
        try inWindow(["A"]) { controller, _, space in
            let pages = pins(["x", "y"], in: space)
            let folder = try #require(Library.shared.addFolder(named: "F", with: pages.map(\.id), in: space))
            let live = try #require(Library.shared.addLiveFolder(named: "Feed", source: .feed(URL(string: "https://example.com/feed")!), limit: 25, namedByFeed: false, in: space))
            try run(SidebarMenus.folderMenu(for: folder, controller: controller).items.first { $0.title == "Remove Folder" })
            #expect(Library.shared.folder(folder.id) == nil)
            #expect(pages.allSatisfy { Library.shared.bookmark($0.id) != nil })
            Library.shared.setLiveItems([LiveItem(key: "1", url: URL(string: "https://example.com/1")!, title: "One", bookmarkID: UUID())], ofFolder: live.id)
            controller.sidebarUndo.undo()
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages.map(\.id))
            #expect(Library.shared.allBookmarkIDs(inFolder: live.id).count == 1)
        }
    }

    /// A change elsewhere in the library, as a sync makes, leaves Unpin's ⌘Z working.
    @Test func unpinnedTabsGoBackAfterAChangeInAnotherSpace() throws {
        try inWindow(["A", "B"]) { controller, tabs, space in
            controller.tabManager.bookmarkTab(tabs[0], in: space)
            let id = try #require(tabs[0].bookmarkID)
            let other = try #require(Library.shared.spaces.first { $0.id != space }).id
            controller.unpinMarked([id])
            #expect(tabs[0].bookmarkID == nil && Library.shared.bookmark(id) == nil)
            let synced = try #require(pins(["synced"], in: other).first)
            controller.sidebarUndo.undo()
            #expect(Library.shared.bookmark(id) != nil)
            #expect(tabs[0].bookmarkID == id)
            #expect(Library.shared.bookmark(synced.id) != nil)
            // One page's own Unpin Tab the same.
            try run(SidebarMenus.bookmarkMenu(for: try #require(Library.shared.bookmark(id)), controller: controller).items.first { $0.title == "Unpin Tab" })
            #expect(Library.shared.bookmark(id) == nil)
            Library.shared.removeBookmark(synced.id)
            controller.sidebarUndo.undo()
            #expect(tabs[0].bookmarkID == id && Library.shared.bookmark(id) != nil)
        }
    }

    /// Either half of a pinned split removes both pages, and the item says so.
    @Test func removingHalfAPinnedSplitCountsBothPages() throws {
        try inWindow(["A"]) { controller, _, space in
            let pages = pins(["x", "y"], in: space)
            Library.shared.joinPinned(pages[1].id, beside: pages[0].id, onRight: true)
            try #require(Library.shared.pinnedSplit(containing: pages[1].id) != nil)
            let menu = SidebarMenus.bookmarkMenu(for: pages[1], controller: controller)
            #expect(!titles(menu).contains("Remove Pinned Page"))
            try run(menu.items.first { $0.title == "Remove 2 Pinned Pages" })
            #expect(pages.allSatisfy { Library.shared.bookmark($0.id) == nil })
        }
    }

    @Test func aSplitLeadsWithSeparatingItAndEachPageGetsItsOwnMenu() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, _ in
            let manager = controller.tabManager
            manager.makeSplit(tabs[0], with: tabs[1])
            // The right half of the row: its own menu, not the left page's.
            let menu = try #require(controller.listMenu(for: .tab(tabs[0].id), page: tabs[1]))
            #expect(Array(titles(menu).prefix(2)) == ["Separate Tabs", "-"])
            #expect(titles(menu).contains("Pin Split View"))
            #expect(!titles(menu).contains("Remove from Split View"))
            #expect(!titles(menu).contains("Open in Split View"))
            try run(menu.items.first)
            #expect(manager.split(for: tabs[0]) == nil)
        }
    }

    @Test func onePageOfThreeCanLeaveTheRestSideBySide() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, _ in
            let manager = controller.tabManager
            manager.makeSplit(tabs[0], with: tabs[1])
            manager.select(tabs[0])
            let placed = try #require(TileShape.placing(.bottomRight, beside: manager.split(for: tabs[0])?.shape.regions ?? []))
            manager.tile(tabs[2], beside: tabs[0], .place(region: .bottomRight, regions: placed))
            #expect(manager.split(for: tabs[2])?.isGroup == true)
            let menu = SidebarMenus.tabMenu(for: tabs[2], controller: controller)
            #expect(Array(titles(menu).prefix(3)) == ["Remove from Split View", "Separate Tabs", "-"])
            try run(menu.items.first)
            #expect(manager.split(for: tabs[2]) == nil)
            #expect(manager.split(for: tabs[0])?.ids.count == 2)
        }
    }

    @Test func groupsAreOneItemOrOneSubmenu() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, _ in
            let manager = controller.tabManager
            let group = try #require(manager.makeGroup(with: [tabs[0]], name: "Reading"))
            // With another group, joining one or starting one is one submenu, New Group first.
            let outside = SidebarMenus.tabMenu(for: tabs[1], controller: controller)
            #expect(!titles(outside).contains("New Group with Tab"))
            let add = try #require(outside.items.first { $0.title == "Add to Group" }?.submenu)
            #expect(titles(add) == ["New Group", "-", "Reading"])
            #expect(titles(SidebarMenus.tabMenu(for: tabs[0], controller: controller)).contains("Remove from Group"))
            let header = SidebarMenus.groupMenu(for: try #require(manager.group(group)), controller: controller)
            #expect(titles(header) == ["Collapse Group", "-", "Ungroup", "Move to Space", "-", "Rename", "-", "Close Group", "Delete Tab"])
        }
    }

    /// A tab whose group can't be pinned whole (Settings is in it) still adds to Favorites from its menu, as the menu
    /// bar and the command bar offer.
    @Test func aTabOfAnUnpinnableGroupStillAddsToFavorites() throws {
        try inWindow(["A"]) { controller, tabs, space in
            let manager = controller.tabManager
            let settings = Tab(url: try #require(URL(string: "zigzag://settings")), title: "Settings", spaceID: space)
            manager.adopt([settings], in: space)
            _ = try #require(manager.makeGroup(with: [tabs[0], settings], name: "Mixed"))
            manager.select(tabs[0])
            let menu = titles(SidebarMenus.tabMenu(for: tabs[0], controller: controller))
            #expect(!menu.contains("Pin Group") && !menu.contains("Pin Tab"))
            #expect(menu.contains("Add to Favorites"))
            #expect(CommandRanker.context(for: manager).canFavorite)
            let item = NSMenuItem(title: "", action: #selector(BrowserWindowController.addToFavorites(_:)), keyEquivalent: "")
            #expect(controller.validateMenuItem(item))
        }
    }

    @Test func pickedRowsOrganizeThenClose() {
        inWindow(["A", "B", "C"]) { controller, tabs, _ in
            let menu = SidebarMenus.markedMenu(for: [.tab(tabs[0].id), .tab(tabs[1].id)], controller: controller)
            // Only the tab you're on is running, so only it can be suspended.
            #expect(titles(menu) == ["Suspend Page", "-", "Pin 2 Tabs", "Add 2 to Favorites", "Add 2 to New Folder", "Group 2 Tabs", "Move 2 to Space", "-", "Close 2 Tabs", "Delete 2 Tabs"])
        }
    }

    @Test func aPrivateWindowsTabKeepsOutOfSavesAndWindows() throws {
        try inWindow(["A", "B"], isPrivate: true) { controller, tabs, _ in
            let menu = SidebarMenus.tabMenu(for: tabs[1], controller: controller)
            #expect(!titles(menu).contains("Pin Tab") && !titles(menu).contains("Add to Favorites"))
            let places = try #require(menu.items.first { $0.title == "Move To" }?.submenu)
            #expect(!titles(places).contains("New Window") && !titles(places).contains("Zigzag Mini"))
        }
    }

    /// A private window leaves your pins and favorites as they are: no Add to Favorites, Rename or Change Icon on
    /// them, File › Add to Favorites is off, and a rename that gets through anyway writes nothing.
    @Test func aPrivateWindowNeitherFavoritesNorRenamesYourPins() throws {
        try inWindow(["A", "B"], isPrivate: true) { controller, _, space in
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/pin")!, title: "Pin", to: space))
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/favorite")!, title: "Favorite", in: controller.tabManager.profile.id)
            let writes = ["Add to Favorites", "Rename", "Rename…", SidebarMenus.changeIconTitle]
            let pinned = titles(SidebarMenus.bookmarkMenu(for: pin, controller: controller))
            #expect(!pinned.contains { writes.contains($0) }, "\(pinned)")
            let favorites = titles(SidebarMenus.favoriteMenu(for: favorite, controller: controller))
            #expect(!favorites.contains { writes.contains($0) }, "\(favorites)")

            // On the pinned page itself, File › Add to Favorites is off and does nothing.
            let manager = controller.tabManager
            let tab = manager.pageTab(for: pin)
            manager.select(tab)
            let item = NSMenuItem(title: "", action: #selector(BrowserWindowController.addToFavorites(_:)), keyEquivalent: "")
            #expect(!controller.validateMenuItem(item))
            controller.addToFavorites(item)
            #expect(!Library.shared.isFavorite(pin.id))

            BookmarkEditor.edit(pin.id, in: controller)
            controller.listRenameBookmark(pin.id, to: "Renamed")
            #expect(Library.shared.bookmark(pin.id)?.title == "Pin")
        }
    }

    /// A private window leaves your pins where they are: no filing, moving or folder edits in its menus, and a drop
    /// or a menu action that gets through anyway changes nothing.
    @Test func aPrivateWindowLeavesYourPinsWhereTheyAre() throws {
        try inWindow(["A", "B"], isPrivate: true) { controller, _, space in
            let first = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/first")!, title: "First", to: space))
            let second = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/second")!, title: "Second", to: space))
            let folder = try #require(Library.shared.addFolder(named: "Kept", with: [first.id], in: space))
            let other = try #require(Library.shared.spaces.first { $0.id != space }?.id)
            let before = Library.shared.snapshot

            let pinned = titles(SidebarMenus.bookmarkMenu(for: first, controller: controller))
            for title in ["Add to New Folder", "Add to Folder", "Remove from Folder", "Move to Space"] { #expect(!pinned.contains(title), "\(title)") }
            let picked = titles(SidebarMenus.markedMenu(for: [.bookmark(first.id), .bookmark(second.id)], controller: controller))
            #expect(!picked.contains { $0.hasPrefix("Add 2 to") || $0.hasPrefix("Unpin") }, "\(picked)")
            let shelf = titles(SidebarMenus.folderMenu(for: folder, controller: controller))
            for title in ["New Folder Inside", "Rename", SidebarMenus.changeIconTitle, "Remove Folder"] { #expect(!shelf.contains(title), "\(title)") }
            #expect(shelf.contains("Open All in Tabs"))

            controller.listMoveBookmark(second.id, to: 0, in: space, folder: nil)
            controller.listMoveBookmark(second.id, to: Int.max, in: other)
            controller.listSetFolder(of: second.id, to: folder.id)
            controller.listMoveFolder(folder.id, to: Int.max, in: other, parent: nil)
            controller.listRenameFolder(folder.id, to: "Renamed")
            controller.newFolder(with: [second.id])
            controller.fileMarked([.bookmark(second.id)], in: nil)
            controller.unpinMarked([second.id])
            controller.favoriteMarked([.bookmark(second.id)])
            #expect(Library.shared.snapshot == before)
        }
    }

    /// Two picked favorites remove together, and the item says how many.
    @Test func removingPickedFavoritesUsesThePluralTitle() {
        inWindow(["A"]) { controller, _, _ in
            let profile = controller.tabManager.profile.id
            let first = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/picked-fav1")!, title: "Fav 1", in: profile)
            let second = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/picked-fav2")!, title: "Fav 2", in: profile)
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: first.id, event: cardClick(.command))
            _ = controller.cardClicked(.favorite, id: second.id, event: cardClick(.command))
            let menu = titles(SidebarMenus.favoriteMenu(for: first, controller: controller))
            #expect(menu.contains(SidebarMenus.removeFavoritesTitle(2)))
            #expect(!menu.contains(SidebarMenus.removeFavoritesTitle(1)))
        }
    }

    /// One favorite keeps the item it always had.
    @Test func removingOneFavoriteKeepsTheSingularTitle() {
        inWindow(["A"]) { controller, _, _ in
            let profile = controller.tabManager.profile.id
            let only = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/one-fav")!, title: "Fav", in: profile)
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: only.id, event: cardClick(.command))
            let menu = titles(SidebarMenus.favoriteMenu(for: only, controller: controller))
            #expect(menu.contains(SidebarMenus.removeFavoritesTitle(1)))
            #expect(!menu.contains(SidebarMenus.removeFavoritesTitle(2)))
        }
    }

    /// Two picked pinned tiles remove together, and the item says how many.
    @Test func removingPickedPinnedTilesUsesThePluralTitle() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let first = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/picked-pin1")!, title: "Pin 1", to: space))
            let second = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/picked-pin2")!, title: "Pin 2", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.pinned, id: first.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: second.id, event: cardClick(.command))
            let menu = titles(SidebarMenus.bookmarkMenu(for: first, controller: controller))
            #expect(menu.contains(SidebarMenus.removePinsTitle(2)))
            #expect(!menu.contains(SidebarMenus.removePinsTitle(1)))
        }
    }

    /// One pinned tile keeps the item it always had.
    @Test func removingOnePinnedTileKeepsTheSingularTitle() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let only = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/one-pin")!, title: "Pin", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.pinned, id: only.id, event: cardClick(.command))
            let menu = titles(SidebarMenus.bookmarkMenu(for: only, controller: controller))
            #expect(menu.contains(SidebarMenus.removePinsTitle(1)))
            #expect(!menu.contains(SidebarMenus.removePinsTitle(2)))
        }
    }

    /// Removing one pinned page puts it back among the tabs at the first tab's place.
    @Test func removingOnePinnedPageReturnsItAsATab() throws {
        try inWindow(["A"]) { controller, _, space in
            for id in Library.shared.bookmarks(in: space).map(\.id) { Library.shared.removeBookmark(id) }
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/return-one")!, title: "Return One", to: space))
            let menu = SidebarMenus.bookmarkMenu(for: pin, controller: controller)
            try run(menu.items.first { $0.title == SidebarMenus.removePinsTitle(1) })
            #expect(Library.shared.bookmark(pin.id) == nil)
            #expect(controller.tabManager.tabs(in: space).map(\.url) == [pin.url, URL(string: "https://example.com/menu/0")!])
            #expect(controller.sidebarUndo.undoActionName == SidebarMenus.removePinsTitle(1))
        }
    }

    /// Two picked pinned pages come back as tabs in the order they were picked, and one undo takes both back.
    @Test func removingTwoPickedPinnedPagesReturnsBothAsTabsInOneUndo() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            for id in Library.shared.bookmarks(in: space).map(\.id) { Library.shared.removeBookmark(id) }
            let first = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/return-pin1")!, title: "Pin 1", to: space))
            let second = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/return-pin2")!, title: "Pin 2", to: space))
            let third = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/return-pin3")!, title: "Pin 3", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.pinned, id: first.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: second.id, event: cardClick(.command))
            let menu = SidebarMenus.bookmarkMenu(for: first, controller: controller)
            #expect(titles(menu).contains(SidebarMenus.removePinsTitle(2)))
            try run(menu.items.first { $0.title == SidebarMenus.removePinsTitle(2) })
            #expect(Library.shared.bookmarks(in: space).map(\.id) == [third.id])
            #expect(controller.tabManager.tabs(in: space).map(\.url) == [first.url, second.url, URL(string: "https://example.com/menu/0")!])
            #expect(controller.sidebarUndo.undoActionName == SidebarMenus.removePinsTitle(2))
            controller.sidebarUndo.undo()
            #expect(Library.shared.bookmarks(in: space).map(\.id) == [first.id, second.id, third.id])
            #expect(controller.tabManager.tabs(in: space).map(\.url) == [URL(string: "https://example.com/menu/0")!])
        }
    }

    /// A favorite's menu removes only the picked favorites, leaving a pinned tile that isn't picked where it is.
    @Test func aFavoriteMenuRemovesOnlyPickedFavoritesNotPinnedTiles() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/only-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/kept-pin")!, title: "Pin", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            let menu = SidebarMenus.favoriteMenu(for: favorite, controller: controller)
            #expect(titles(menu).contains(SidebarMenus.removeFavoritesTitle(1)))
            try run(menu.items.first { $0.title == SidebarMenus.removeFavoritesTitle(1) })
            #expect(!Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmark(pin.id) != nil)
        }
    }

    /// A pinned tile's menu removes only the picked pinned tiles, leaving a favorite that isn't picked where it is.
    @Test func aPinnedTileMenuRemovesOnlyPickedPinnedTilesNotFavorites() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/kept-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/only-pin")!, title: "Pin", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))
            let menu = SidebarMenus.bookmarkMenu(for: pin, controller: controller)
            #expect(titles(menu).contains(SidebarMenus.removePinsTitle(1)))
            try run(menu.items.first { $0.title == SidebarMenus.removePinsTitle(1) })
            #expect(Library.shared.bookmark(pin.id) == nil)
            #expect(Library.shared.isFavorite(favorite.id))
            #expect(controller.tabManager.tabs(in: space).first?.url == pin.url)
        }
    }

    /// A private window keeps the removal items out of both grids' menus.
    @Test func aPrivateWindowStillOffersNoRemoval() throws {
        try inWindow(["A"], isPrivate: true) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let first = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/private-fav1")!, title: "Fav 1", in: profile)
            let second = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/private-fav2")!, title: "Fav 2", in: profile)
            let one = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/private-pin1")!, title: "Pin 1", to: space))
            let two = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/private-pin2")!, title: "Pin 2", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: first.id, event: cardClick(.command))
            _ = controller.cardClicked(.favorite, id: second.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: one.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: two.id, event: cardClick(.command))
            let favorites = titles(SidebarMenus.favoriteMenu(for: first, controller: controller))
            #expect(!favorites.contains(SidebarMenus.removeFavoritesTitle(1)))
            #expect(!favorites.contains(SidebarMenus.removeFavoritesTitle(2)))
            let pins = titles(SidebarMenus.bookmarkMenu(for: one, controller: controller))
            #expect(!pins.contains(SidebarMenus.removePinsTitle(1)))
            #expect(!pins.contains(SidebarMenus.removePinsTitle(2)))
        }
    }

    /// A pick of a favorite and a pinned tile says Remove 2 Cards in either card's menu and in the rows' menu.
    @Test func aMixedPickMenuSaysRemoveCards() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/mixed-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-pin")!, title: "Pin", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))

            let menus = [SidebarMenus.favoriteMenu(for: favorite, controller: controller),
                         SidebarMenus.bookmarkMenu(for: pin, controller: controller),
                         SidebarMenus.markedMenu(for: [.bookmark(pin.id)], controller: controller)]
            for menu in menus {
                let all = titles(menu)
                #expect(all.contains("Remove 2 Cards"), "\(all)")
                #expect(!all.contains(SidebarMenus.removeFavoritesTitle(1)), "\(all)")
                #expect(!all.contains(SidebarMenus.removePinsTitle(1)), "\(all)")
            }
        }
    }

    /// A pick of favorites alone keeps Remove n Favorites.
    @Test func aFavoritesOnlyPickStillSaysRemoveFavorites() {
        inWindow(["A"]) { controller, _, _ in
            let profile = controller.tabManager.profile.id
            let first = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/favs-only1")!, title: "Fav 1", in: profile)
            let second = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/favs-only2")!, title: "Fav 2", in: profile)
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: first.id, event: cardClick(.command))
            _ = controller.cardClicked(.favorite, id: second.id, event: cardClick(.command))
            let all = titles(SidebarMenus.favoriteMenu(for: first, controller: controller))
            #expect(all.contains(SidebarMenus.removeFavoritesTitle(2)), "\(all)")
            #expect(!all.contains("Remove 2 Cards"), "\(all)")
        }
    }

    /// A pick of pinned pages alone keeps Remove n Pinned Pages.
    @Test func aPinsOnlyPickStillSaysRemovePinnedPages() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let first = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/pins-only1")!, title: "Pin 1", to: space))
            let second = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/pins-only2")!, title: "Pin 2", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.pinned, id: first.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: second.id, event: cardClick(.command))
            let all = titles(SidebarMenus.bookmarkMenu(for: first, controller: controller))
            #expect(all.contains(SidebarMenus.removePinsTitle(2)), "\(all)")
            #expect(!all.contains("Remove 2 Cards"), "\(all)")
        }
    }

    /// A live folder's page in a mixed pick stays in its feed: only the real cards are removed.
    @Test func aLiveFolderPageInAMixedPickStaysInItsFeed() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/mixed-live-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-live-pin")!, title: "Pin", to: space))
            let (folder, pages) = try livePages(["One"], in: space)
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))

            let menu = SidebarMenus.markedMenu(for: [.bookmark(pages[0]), .bookmark(pin.id)], controller: controller)
            #expect(titles(menu).contains("Remove 2 Cards"), "\(titles(menu))")
            try run(menu.items.first { $0.title == "Remove 2 Cards" })
            #expect(!Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmark(pin.id) == nil)
            #expect(Library.shared.bookmark(pages[0]) != nil)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages)
            #expect(controller.tabManager.tabs(in: space).map(\.url)
                    == [favorite.url, pin.url, URL(string: "https://example.com/menu/0")!])
        }
    }

    /// A private window keeps Remove n Cards out of the menus too.
    @Test func aPrivateWindowOffersNoMixedRemoval() throws {
        try inWindow(["A"], isPrivate: true) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/private-mixed-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/private-mixed-pin")!, title: "Pin", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))

            let menus = [SidebarMenus.favoriteMenu(for: favorite, controller: controller),
                         SidebarMenus.bookmarkMenu(for: pin, controller: controller),
                         SidebarMenus.markedMenu(for: [.bookmark(pin.id)], controller: controller)]
            for menu in menus {
                let all = titles(menu)
                #expect(!all.contains("Remove 2 Cards"), "\(all)")
                #expect(!all.contains(SidebarMenus.removeFavoritesTitle(1)), "\(all)")
                #expect(!all.contains(SidebarMenus.removePinsTitle(1)), "\(all)")
            }
        }
    }

    /// Delete Favorite takes the card out and leaves no tab where its page was.
    @Test func deletingAFavoriteCardLeavesNoTab() throws {
        try inWindow(["A"]) { controller, _, space in
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/delete-fav")!, title: "Fav", in: profile)
            reloadCards(controller)
            controller.tabManager.openBookmark(favorite)
            #expect(controller.tabManager.bookmarkTab(for: favorite.id) != nil)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))

            let menu = SidebarMenus.favoriteMenu(for: favorite, controller: controller)
            try run(menu.items.first { $0.title == "Delete Favorite" })
            #expect(!Library.shared.isFavorite(favorite.id))
            #expect(controller.tabManager.bookmarkTab(for: favorite.id) == nil)
            #expect(controller.tabManager.tabs(in: space).map(\.url) == [URL(string: "https://example.com/menu/0")!])
            #expect(controller.sidebarUndo.undoActionName == "Delete Favorite")
        }
    }

    /// Delete Pinned Page takes the tile's card out and leaves no tab.
    @Test func deletingAPinnedTileLeavesNoTab() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/delete-pin")!, title: "Pin", to: space))
            reloadCards(controller)
            controller.tabManager.openBookmark(pin)
            #expect(controller.tabManager.bookmarkTab(for: pin.id) != nil)
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))

            let menu = SidebarMenus.bookmarkMenu(for: pin, controller: controller)
            try run(menu.items.first { $0.title == "Delete Pinned Page" })
            #expect(Library.shared.bookmark(pin.id) == nil)
            #expect(controller.tabManager.bookmarkTab(for: pin.id) == nil)
            #expect(controller.tabManager.tabs(in: space).map(\.url) == [URL(string: "https://example.com/menu/0")!])
            #expect(controller.sidebarUndo.undoActionName == "Delete Pinned Page")
        }
    }

    /// Delete leaves a live folder's page in its feed.
    @Test func deletingSkipsALiveFolderPage() throws {
        try inWindow(["A"]) { controller, _, space in
            let (folder, pages) = try livePages(["One"], in: space)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pins: pages)
            let before = controller.tabManager.tabs(in: space).map(\.id)

            controller.sidebar.list.keyDown(with: deleteKey(.command))
            #expect(Library.shared.bookmark(pages[0]) != nil)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages)
            #expect(controller.tabManager.tabs(in: space).map(\.id) == before)
        }
    }

    /// A private window offers no Delete for a card or a pick.
    @Test func aPrivateWindowOffersNoDelete() throws {
        try inWindow(["A"], isPrivate: true) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/private-delete-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/private-delete-pin")!, title: "Pin", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))

            let menus = [SidebarMenus.favoriteMenu(for: favorite, controller: controller),
                         SidebarMenus.bookmarkMenu(for: pin, controller: controller),
                         SidebarMenus.markedMenu(for: [.bookmark(pin.id)], controller: controller)]
            for menu in menus {
                let all = titles(menu)
                #expect(!all.contains { $0.hasPrefix("Delete") }, "\(all)")
            }
        }
    }

    /// Delete says the kind it takes and how many.
    @Test func theDeleteTitlesSayHowMany() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let firstFavorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/delete-title-fav1")!, title: "Fav 1", in: profile)
            let secondFavorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/delete-title-fav2")!, title: "Fav 2", in: profile)
            let firstPin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/delete-title-pin1")!, title: "Pin 1", to: space))
            let secondPin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/delete-title-pin2")!, title: "Pin 2", to: space))
            reloadCards(controller)

            _ = controller.cardClicked(.favorite, id: firstFavorite.id, event: cardClick(.command))
            #expect(titles(SidebarMenus.favoriteMenu(for: firstFavorite, controller: controller)).contains("Delete Favorite"))
            _ = controller.cardClicked(.favorite, id: secondFavorite.id, event: cardClick(.command))
            #expect(titles(SidebarMenus.favoriteMenu(for: firstFavorite, controller: controller)).contains("Delete 2 Favorites"))

            controller.clearCardPick()
            _ = controller.cardClicked(.pinned, id: firstPin.id, event: cardClick(.command))
            #expect(titles(SidebarMenus.bookmarkMenu(for: firstPin, controller: controller)).contains("Delete Pinned Page"))
            _ = controller.cardClicked(.pinned, id: secondPin.id, event: cardClick(.command))
            #expect(titles(SidebarMenus.bookmarkMenu(for: firstPin, controller: controller)).contains("Delete 2 Pinned Pages"))

            controller.clearCardPick()
            _ = controller.cardClicked(.favorite, id: firstFavorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: firstPin.id, event: cardClick(.command))
            #expect(titles(SidebarMenus.favoriteMenu(for: firstFavorite, controller: controller)).contains("Delete 2 Cards"))
            #expect(titles(SidebarMenus.bookmarkMenu(for: firstPin, controller: controller)).contains("Delete 2 Cards"))
        }
    }

    /// Delete says Delete Tab, or how many tabs, and a group row counts once.
    @Test func theDeleteTitleCountsTabs() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, _ in
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pages: [tabs[0]])
            #expect(titles(SidebarMenus.tabMenu(for: tabs[0], controller: controller)).contains("Delete Tab"))

            controller.sidebar.list.mark(pages: [tabs[0], tabs[1]])
            #expect(titles(SidebarMenus.markedMenu(for: controller.sidebar.list.marked, controller: controller))
                .contains("Delete 2 Tabs"))

            let group = try #require(controller.tabManager.makeGroup(with: [tabs[0], tabs[1]], name: "G"))
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(groups: [group])
            let menu = SidebarMenus.groupMenu(for: try #require(controller.tabManager.group(group)), controller: controller)
            #expect(titles(menu).contains("Delete Tab"), "\(titles(menu))")
        }
    }

    /// A tab picked with a card says Delete n items, not Delete n Cards.
    @Test func theDeleteTitleSaysDeleteItemsWhenATabJoinsCards() throws {
        try inWindow(["A", "B"]) { controller, tabs, space in
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/delete-tab-pin")!, title: "Pin", to: space))
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pages: [tabs[0]], pins: [pin.id])

            let all = titles(SidebarMenus.markedMenu(for: controller.sidebar.list.marked, controller: controller))
            #expect(all.contains("Delete 2 items"), "\(all)")
            #expect(!all.contains("Delete 2 Cards"), "\(all)")
        }
    }

    /// The picked count Delete acts on counts a plain tab once and a group once. A group among tabs says items.
    @Test func thePickedCountIncludesTabs() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, _ in
            let group = try #require(controller.tabManager.makeGroup(with: [tabs[2]], name: "G"))
            let items: [SidebarItem] = [.tab(tabs[0].id), .tab(tabs[1].id), .tabGroup(group)]

            let picked = controller.pickedDeleteCards(in: items)
            #expect(picked.count == 3, "\(picked)")
            #expect(SidebarMenus.deleteTitle(for: picked) == "Delete 3 items")
        }
    }

    /// A picked group closes every tab in it with ⌘W, counted as the tabs it closes.
    @Test func aPickedGroupClosesEveryTabInIt() throws {
        try inWindow(["G", "H", "I", "J", "T1", "T2"]) { controller, tabs, _ in
            let manager = controller.tabManager
            let group = try #require(manager.makeGroup(with: [tabs[1], tabs[2]], name: "New Group"))
            manager.move(tabs[4], to: 4, nesting: .under(tabs[3].id))
            manager.move(tabs[5], to: 5, nesting: .under(tabs[4].id))
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pages: [tabs[0], tabs[3], tabs[4], tabs[5]], groups: [group])

            let menu = SidebarMenus.markedMenu(for: controller.sidebar.list.marked, controller: controller)
            #expect(titles(menu).contains("Close 6 Tabs"), "\(titles(menu))")
            #expect(controller.closingCount(controller.sidebar.list.marked) == 6)
            controller.closeTab(nil)
            #expect(manager.currentTabs.isEmpty)
            controller.sidebarUndo.undo()
            #expect(manager.currentTabs.count == 6)
            #expect(manager.group(group)?.name == "New Group")
        }
    }

    /// A picked group and a nested run delete as three items, and still remove every tab.
    @Test func aGroupAndANestedRunDeleteAsThreeItems() throws {
        try inWindow(["G", "H", "I", "J", "T1", "T2"]) { controller, tabs, _ in
            let manager = controller.tabManager
            let group = try #require(manager.makeGroup(with: [tabs[1], tabs[2]], name: "New Group"))
            manager.move(tabs[4], to: 4, nesting: .under(tabs[3].id))
            manager.move(tabs[5], to: 5, nesting: .under(tabs[4].id))
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pages: [tabs[0], tabs[3], tabs[4], tabs[5]], groups: [group])

            let menu = SidebarMenus.markedMenu(for: controller.sidebar.list.marked, controller: controller)
            #expect(titles(menu).contains("Delete 3 items"), "\(titles(menu))")
            try run(menu.items.first { $0.title == "Delete 3 items" })
            #expect(manager.currentTabs.isEmpty)
            #expect(controller.sidebarUndo.undoActionName == "Delete 3 items")
            controller.sidebarUndo.undo()
            #expect(manager.currentTabs.count == 6)
            #expect(manager.group(group)?.name == "New Group")
        }
    }

    /// A mixed pick of a favorite, a pinned page and a folder says Delete 3 items.
    @Test func aMixedDeleteMenuSaysDeleteItems() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/mixed-delete-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-delete-pin")!, title: "Pin", to: space))
            let folder = try #require(Library.shared.addFolder(named: "Folder", with: [], in: space))
            reloadCards(controller)
            controller.sidebar.list.reload(animated: false)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))
            controller.sidebar.list.mark(folders: [folder.id])

            let all = titles(SidebarMenus.markedMenu(for: [.folder(folder.id)], controller: controller))
            #expect(all.contains("Delete 3 items"), "\(all)")
            #expect(!all.contains("Delete 3 Cards"), "\(all)")
        }
    }

    /// A mixed Delete takes the favorite, the pinned page and the folder in one undo.
    @Test func aMixedDeleteRemovesEveryKindInOneUndo() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/mixed-delete-every-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-delete-every-pin")!, title: "Pin", to: space))
            let folderPage = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-delete-every-page")!, title: "Folder Page", to: space))
            let folder = try #require(Library.shared.addFolder(named: "Folder", with: [folderPage.id], in: space))
            reloadCards(controller)
            controller.sidebar.list.reload(animated: false)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))
            controller.sidebar.list.mark(folders: [folder.id])

            let menu = SidebarMenus.markedMenu(for: [.folder(folder.id)], controller: controller)
            try run(menu.items.first { $0.title == "Delete 3 items" })
            #expect(!Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmark(pin.id) == nil)
            #expect(Library.shared.folder(folder.id) == nil)
            #expect(Library.shared.bookmark(folderPage.id) == nil)
            #expect(controller.sidebarUndo.undoActionName == "Delete 3 items")

            controller.sidebarUndo.undo()
            #expect(Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmark(pin.id) != nil)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == [folderPage.id])
            #expect(Library.shared.bookmark(folderPage.id) != nil)
        }
    }

    /// A pinned split counts once and a folder counts once in a mixed Delete.
    @Test func aMixedDeleteCountsASplitOnce() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/mixed-delete-split-fav")!, title: "Fav", in: profile)
            let left = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-delete-split-left")!, title: "Left", to: space))
            let right = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-delete-split-right")!, title: "Right", to: space))
            Library.shared.addPinnedSplit([left, right], as: PinnedSplit(left: left.id, right: right.id), to: space)
            let folder = try #require(Library.shared.addFolder(named: "Folder", with: [], in: space))
            reloadCards(controller)
            controller.sidebar.list.reload(animated: false)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: left.id, event: cardClick(.command))
            controller.sidebar.list.mark(folders: [folder.id])

            let all = titles(SidebarMenus.markedMenu(for: [.folder(folder.id)], controller: controller))
            #expect(all.contains("Delete 3 items"), "\(all)")
        }
    }

    /// A live folder's page in a mixed Delete stays in its feed.
    @Test func aMixedDeleteSkipsLiveFolderPages() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/mixed-delete-live-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-delete-live-pin")!, title: "Pin", to: space))
            let folder = try #require(Library.shared.addFolder(named: "Folder", with: [], in: space))
            let (feed, pages) = try livePages(["One"], in: space)
            reloadCards(controller)
            controller.sidebar.list.reload(animated: false)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))
            controller.sidebar.list.mark(pins: [pages[0]], folders: [folder.id])

            let menu = SidebarMenus.markedMenu(for: [.bookmark(pages[0]), .folder(folder.id)], controller: controller)
            #expect(titles(menu).contains("Delete 3 items"), "\(titles(menu))")
            try run(menu.items.first { $0.title == "Delete 3 items" })
            #expect(Library.shared.bookmark(pages[0]) != nil)
            #expect(Library.shared.folder(feed.id)?.bookmarkIDs == pages)
            #expect(Library.shared.folder(folder.id) == nil)
            #expect(!Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmark(pin.id) == nil)
        }
    }

    /// ⌘⌫ on a picked live folder takes the folder and its feed, and one undo brings both back.
    @Test func undoAfterDeletingALiveFolderRestoresItAndItsFeed() throws {
        try inWindow(["A"]) { controller, _, space in
            let (folder, pages) = try livePages(["One", "Two"], in: space)
            let setup = Library.shared.snapshot
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(folders: [folder.id])

            controller.sidebar.list.keyDown(with: deleteKey(.command))
            #expect(Library.shared.folder(folder.id) == nil)
            #expect(pages.allSatisfy { Library.shared.bookmark($0) == nil })
            #expect(controller.sidebarUndo.undoActionName == "Delete Live Folder")

            controller.sidebarUndo.undo()
            #expect(Library.shared.snapshot == setup)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages)
            #expect(pages.allSatisfy { Library.shared.bookmark($0) != nil })
        }
    }

    /// A mixed Delete of a favorite, a pin, a pinned folder and a live folder takes all four in one undo.
    @Test func aMixedDeleteWithALiveFolderRemovesEveryKindInOneUndo() throws {
        try inWindow(["A"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/mixed-live-delete-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-live-delete-pin")!, title: "Pin", to: space))
            let folderPage = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-live-delete-page")!, title: "Page", to: space))
            let pinnedFolder = try #require(Library.shared.addFolder(named: "Folder", with: [folderPage.id], in: space))
            let (live, pages) = try livePages(["One"], in: space)
            let setup = Library.shared.snapshot
            reloadCards(controller)
            controller.sidebar.list.reload(animated: false)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))
            controller.sidebar.list.mark(folders: [pinnedFolder.id, live.id])

            let menu = SidebarMenus.markedMenu(for: [.folder(pinnedFolder.id), .folder(live.id)], controller: controller)
            #expect(titles(menu).contains("Delete 4 items"), "\(titles(menu))")
            try run(menu.items.first { $0.title == "Delete 4 items" })
            #expect(!Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmark(pin.id) == nil)
            #expect(Library.shared.folder(pinnedFolder.id) == nil)
            #expect(Library.shared.bookmark(folderPage.id) == nil)
            #expect(Library.shared.folder(live.id) == nil)
            #expect(pages.allSatisfy { Library.shared.bookmark($0) == nil })
            #expect(controller.sidebarUndo.undoActionName == "Delete 4 items")

            controller.sidebarUndo.undo()
            #expect(Library.shared.snapshot == setup)
            #expect(Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmark(pin.id) != nil)
            #expect(Library.shared.folder(pinnedFolder.id)?.bookmarkIDs == [folderPage.id])
            #expect(Library.shared.folder(live.id)?.bookmarkIDs == pages)
        }
    }

    /// A live folder counts once in a mixed pick, and its page is never a card of its own.
    @Test func aMixedDeleteWithALiveFolderCountsItOnce() throws {
        try inWindow(["A"]) { controller, _, space in
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/mixed-live-count-pin")!, title: "Pin", to: space))
            let (live, pages) = try livePages(["One"], in: space)
            let setup = Library.shared.snapshot
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pins: [pin.id, pages[0]], folders: [live.id])

            let menu = SidebarMenus.markedMenu(for: [.bookmark(pin.id), .bookmark(pages[0]), .folder(live.id)], controller: controller)
            #expect(titles(menu).contains("Delete 2 items"), "\(titles(menu))")
            #expect(!titles(menu).contains("Delete 3 items"), "\(titles(menu))")
            try run(menu.items.first { $0.title == "Delete 2 items" })
            #expect(Library.shared.bookmark(pin.id) == nil)
            #expect(Library.shared.folder(live.id) == nil)
            #expect(pages.allSatisfy { Library.shared.bookmark($0) == nil })

            controller.sidebarUndo.undo()
            #expect(Library.shared.snapshot == setup)
        }
    }

    /// Deleting a live folder's page on its own changes nothing: the page stays in its feed.
    @Test func deleteNeverDeletesALiveFolderPageOnItsOwn() throws {
        try inWindow(["A"]) { controller, _, space in
            let (folder, pages) = try livePages(["One", "Two"], in: space)
            let setup = Library.shared.snapshot
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pins: [pages[0]])

            controller.sidebar.list.keyDown(with: deleteKey(.command))
            #expect(Library.shared.snapshot == setup)
            #expect(Library.shared.bookmark(pages[0]) != nil)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages)
            #expect((controller.sidebarUndo.undoActionName ?? "").isEmpty)
        }
    }

    /// Delete Live Folder says how many when several live folders are picked.
    @Test func theLiveFolderDeleteTitlesSayHowMany() throws {
        try inWindow(["A"]) { controller, _, space in
            let (first, _) = try livePages(["One"], in: space)
            let (second, _) = try livePages(["Two"], in: space)
            controller.sidebar.list.reload(animated: false)

            let one = titles(SidebarMenus.folderMenu(for: first, controller: controller))
            #expect(one.contains("Delete Live Folder"), "\(one)")

            controller.sidebar.list.mark(folders: [first.id, second.id])
            let two = titles(SidebarMenus.folderMenu(for: second, controller: controller))
            #expect(two.contains("Delete 2 Live Folders"), "\(two)")
        }
    }

    /// A private window offers no Delete for a live folder and changes nothing.
    @Test func aPrivateWindowOffersNoLiveFolderDelete() throws {
        try inWindow(["A"], isPrivate: true) { controller, _, space in
            let (folder, pages) = try livePages(["One"], in: space)
            let setup = Library.shared.snapshot
            controller.sidebar.list.reload(animated: false)

            let menu = SidebarMenus.folderMenu(for: folder, controller: controller)
            #expect(!titles(menu).contains { $0.hasPrefix("Delete Live Folder") }, "\(titles(menu))")
            let marked = SidebarMenus.markedMenu(for: [.folder(folder.id)], controller: controller)
            #expect(!titles(marked).contains { $0.hasPrefix("Delete") }, "\(titles(marked))")

            controller.sidebar.list.mark(folders: [folder.id])
            controller.sidebar.list.keyDown(with: deleteKey(.command))
            #expect(Library.shared.snapshot == setup)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages)
        }
    }

    /// Delete says Delete Folder for one folder and Delete n Folders for several.
    @Test func theFolderDeleteTitleSaysHowMany() throws {
        try inWindow(["A"]) { controller, _, space in
            let first = try #require(Library.shared.addFolder(named: "First", with: [], in: space))
            let second = try #require(Library.shared.addFolder(named: "Second", with: [], in: space))
            controller.sidebar.list.reload(animated: false)
            let one = titles(SidebarMenus.folderMenu(for: first, controller: controller))
            #expect(one.contains("Delete Folder"), "\(one)")

            controller.sidebar.list.mark(folders: [first.id, second.id])
            let two = titles(SidebarMenus.folderMenu(for: second, controller: controller))
            #expect(two.contains("Delete 2 Folders"), "\(two)")
        }
    }

    /// A live folder's menu: what's new, its source and deleting it, never filing into it; its pages' menu: read or
    /// unread, and no renaming, filing or removing.
    @Test func aLiveFoldersMenuReadsRefreshesEditsAndDeletes() throws {
        try inWindow(["A"]) { controller, _, space in
            let folder = try #require(Library.shared.addLiveFolder(named: "News", source: .feed(URL(string: "https://example.com/menu/feed")!), limit: 25,
                                                                   namedByFeed: false, in: space))
            LiveFolders.shared.apply(.entries([LiveFeed.Entry(key: "n1", url: URL(string: "https://example.com/menu/n1")!, title: "N1")], title: nil, feed: nil,
                                              validators: .init()), to: folder.id)
            let shown = try #require(Library.shared.folder(folder.id))
            #expect(titles(SidebarMenus.folderMenu(for: shown, controller: controller))
                    == ["Updated Just Now", "-", "Open All in Tabs", "-", "Close Folder", "-", "Mark All as Read", "Refresh Now", "-", "Move to Space", "-", "Edit…", SidebarMenus.changeIconTitle, "-", "Delete Live Folder"])
            let page = try #require(shown.bookmarkIDs.first.flatMap(Library.shared.bookmark))
            let pageMenu = titles(SidebarMenus.bookmarkMenu(for: page, controller: controller))
            #expect(pageMenu.contains("Mark as Read"))
            for title in ["Rename", "Unpin Tab", "Add to Folder", "Add to New Folder", "Move to Space", SidebarMenus.removePinsTitle(1)] { #expect(!pageMenu.contains(title), "\(title)") }
            // Couldn't refresh: when it last could, why not, and Try Again in Refresh Now's place.
            LiveFolders.shared.apply(.failed(.status(500), retryAfter: nil), to: folder.id)
            let failed = titles(SidebarMenus.folderMenu(for: shown, controller: controller))
            #expect(Array(failed.prefix(5)) == ["Updated Just Now", "-", "Couldn’t Refresh", LiveProblem.status(500).message, "Try Again"])
            #expect(!failed.contains("Refresh Now"))
            // Deleted with its pages, and back with ⌘Z.
            controller.deleteLiveFolderWithUndo(folder.id)
            #expect(Library.shared.folder(folder.id) == nil)
            #expect(Library.shared.bookmark(page.id) == nil)
            controller.sidebarUndo.undo()
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == shown.bookmarkIDs)
        }
    }

    /// A live folder in `space` with a page per title, each new to the folder, so each one is unread.
    private func livePages(_ titles: [String], in space: UUID) throws -> (folder: BookmarkFolder, pages: [UUID]) {
        let source = LiveSource.feed(URL(string: "https://example.com/menu/live/\(UUID().uuidString)")!)
        let folder = try #require(Library.shared.addLiveFolder(named: "News", source: source, limit: 25, namedByFeed: false, in: space))
        LiveFolders.shared.apply(.entries(titles.enumerated().map { i, title in
            LiveFeed.Entry(key: "page-\(i)", url: URL(string: "https://example.com/menu/live/\(folder.id)/\(i)")!, title: title)
        }, title: nil, feed: nil, validators: .init()), to: folder.id)
        return (try #require(Library.shared.folder(folder.id)), try #require(Library.shared.folder(folder.id)).bookmarkIDs)
    }

    /// Picked live folder pages read, copy and favorite together, and never offer unpinning, filing or moving.
    @Test func aPickedLiveFolderPagesOfferReadCopyAndFavoritesButNoPinActions() throws {
        try inWindow(["A"]) { controller, _, space in
            let (_, pages) = try livePages(["One", "Two"], in: space)
            let all = titles(SidebarMenus.markedMenu(for: pages.map(SidebarItem.bookmark), controller: controller))
            #expect(all.contains("Mark as Read"))
            #expect(all.contains("Copy 2 Links"))
            #expect(all.contains("Add 2 to Favorites"))
            for title in ["Unpin Tab", "Unpin 2 Tabs", SidebarMenus.removePinsTitle(2), "Move to Tabs", "Add 2 to New Folder", "Add 2 to Folder"] {
                #expect(!all.contains(title), "\(title)")
            }
            #expect(!all.contains { $0.hasSuffix("to Space") })
        }
    }

    /// Mark as Read, or Unread, acts on the picked live pages that need it and leaves the rows picked.
    @Test func aPickedLiveFolderPageReadActionUpdatesTheDot() throws {
        try inWindow(["A"]) { controller, _, space in
            let (_, pages) = try livePages(["One", "Two"], in: space)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pins: pages)
            #expect(controller.sidebar.list.marked.count == 2)
            let menu = SidebarMenus.markedMenu(for: pages.map(SidebarItem.bookmark), controller: controller)
            try run(menu.items.first { $0.title == "Mark as Read" })
            #expect(pages.allSatisfy { !LiveFolders.shared.isUnread(bookmark: $0) })
            // Both read: Mark as Unread, and Mark as Read is gone.
            let read = titles(SidebarMenus.markedMenu(for: pages.map(SidebarItem.bookmark), controller: controller))
            #expect(read.contains("Mark as Unread") && !read.contains("Mark as Read"))
            // One unread again: each item acts only on the pages that need it.
            LiveFolders.shared.setRead(bookmark: pages[1], false)
            let mixed = SidebarMenus.markedMenu(for: pages.map(SidebarItem.bookmark), controller: controller)
            #expect(titles(mixed).contains("Mark as Read") && titles(mixed).contains("Mark as Unread"))
            try run(mixed.items.first { $0.title == "Mark as Read" })
            #expect(pages.allSatisfy { !LiveFolders.shared.isUnread(bookmark: $0) })
            #expect(controller.sidebar.list.marked.count == 2)
        }
    }

    /// A live page and a normal pinned page picked together: only the pin counts for Unpin and Remove, only the pin
    /// is filed or moved, and the live page stays in its feed.
    @Test func aMixedLiveAndPinnedPickCountsOnlyRealPins() throws {
        try inWindow(["A"]) { controller, _, space in
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/pin")!, title: "Pin", to: space))
            let (folder, pages) = try livePages(["One"], in: space)
            let picked: [SidebarItem] = [.bookmark(pin.id), .bookmark(pages[0])]
            let all = titles(SidebarMenus.markedMenu(for: picked, controller: controller))
            #expect(all.contains("Unpin Tab"))
            #expect(all.contains(SidebarMenus.removePinsTitle(1)))
            #expect(all.contains("Mark as Read"))
            #expect(all.contains("Copy Link"))
            #expect(all.contains("Add 2 to Favorites"))
            #expect(all.contains("Add 1 to Folder"))
            #expect(all.contains("Move 1 to Space"))
            for title in ["Unpin 2 Tabs", SidebarMenus.removePinsTitle(2), "Add 1 to New Folder", "Add 2 to New Folder", "Move 2 to Space"] {
                #expect(!all.contains(title), "\(title)")
            }
            // Remove takes only the pin; the live page stays in its feed.
            let menu = SidebarMenus.markedMenu(for: picked, controller: controller)
            try run(menu.items.first { $0.title == SidebarMenus.removePinsTitle(1) })
            #expect(Library.shared.bookmark(pin.id) == nil)
            #expect(Library.shared.bookmark(pages[0]) != nil)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages)
        }
    }

    /// A live folder's page is its feed's, so removing it as a pin does nothing and it stays in the folder.
    @Test func aPickedLiveFolderPageIsNotRemovedAsAPin() throws {
        try inWindow(["A"]) { controller, _, space in
            let (folder, pages) = try livePages(["One"], in: space)
            let tabs = controller.tabManager.tabs(in: space).map(\.id)
            controller.removePinnedWithUndo(pages)
            #expect(Library.shared.bookmark(pages[0]) != nil)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs.contains(pages[0]) == true)
            #expect(controller.tabManager.tabs(in: space).map(\.id) == tabs)
        }
    }

    /// One live folder page's own menu is the one it always had.
    @Test func aSingleLiveFolderPageMenuIsUnchanged() throws {
        try inWindow(["A"]) { controller, _, space in
            let (_, pages) = try livePages(["One"], in: space)
            let page = try #require(Library.shared.bookmark(pages[0]))
            #expect(titles(SidebarMenus.bookmarkMenu(for: page, controller: controller))
                    == ["Mark as Read", "-", "Copy Link", "Add to Favorites", "-", "Open in Split View"])
        }
    }

    /// A live folder's menu opens with when it was last updated, or Updating… while it fetches, and Refresh Now
    /// fetches it.
    @Test func aLiveFoldersMenuSaysWhenItWasUpdated() async throws {
        let live = LiveFolders.shared
        let (clock, fetcher) = (live.now, live.fetcher)
        defer { live.now = clock; live.fetcher = fetcher; LiveFoldersTests.Server.reset() }
        let config = LiveFetcher.configuration(userAgent: "Zigzag tests")
        config.protocolClasses = [LiveFoldersTests.Server.self]
        live.fetcher = LiveFetcher(configuration: config)
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let tab = Tab(url: URL(string: "https://example.com/menu/0")!, title: "A", spaceID: space)
        manager.adopt([tab], in: space)
        manager.select(tab)
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        let folder = try #require(Library.shared.addLiveFolder(named: "News", source: .feed(URL(string: "https://example.com/menu/updated")!), limit: 25,
                                                               namedByFeed: false, in: space))
        // Never fetched: no line.
        #expect(titles(SidebarMenus.folderMenu(for: folder, controller: controller)).first != "Updating…")
        #expect(!titles(SidebarMenus.folderMenu(for: folder, controller: controller)).contains { $0.hasPrefix("Updated") })
        let fetched = Date()
        live.now = { fetched }
        live.apply(.unchanged, to: folder.id)
        live.now = { fetched.addingTimeInterval(5 * 60) }
        let menu = SidebarMenus.folderMenu(for: folder, controller: controller)
        #expect(Array(titles(menu).prefix(2)) == ["Updated 5 Minutes Ago", "-"])
        #expect(menu.items.first?.isEnabled == false)
        // Refresh Now fetches, and the menu says so while it does.
        try run(menu.items.first { $0.title == "Refresh Now" })
        for _ in 0..<1000 where !live.isRefreshing(folder.id) { await Task.yield() }
        #expect(titles(SidebarMenus.folderMenu(for: folder, controller: controller)).first == "Updating…")
        for _ in 0..<500 where live.isRefreshing(folder.id) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(LiveFoldersTests.Server.requests.last?.url?.absoluteString == "https://example.com/menu/updated")
    }

    /// A live folder in a window of its own, fetched from the test server, which holds each request until `gate`
    /// lets it through.
    private func withLiveFolder(_ address: String, _ body: (BrowserWindowController, BookmarkFolder, DispatchSemaphore) async throws -> Void) async throws {
        let live = LiveFolders.shared
        let (clock, fetcher) = (live.now, live.fetcher)
        defer { live.now = clock; live.fetcher = fetcher; LiveFoldersTests.Server.reset() }
        let config = LiveFetcher.configuration(userAgent: "Zigzag tests")
        config.protocolClasses = [LiveFoldersTests.Server.self]
        live.fetcher = LiveFetcher(configuration: config)
        let gate = DispatchSemaphore(value: 0)
        LiveFoldersTests.Server.gate = gate
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let tab = Tab(url: URL(string: "https://example.com/menu/0")!, title: "A", spaceID: space)
        manager.adopt([tab], in: space)
        manager.select(tab)
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        let folder = try #require(Library.shared.addLiveFolder(named: "News", source: .feed(URL(string: address)!), limit: 25, namedByFeed: false, in: space))
        controller.sidebar.list.reload(animated: false)
        try await body(controller, folder, gate)
    }

    private func waitForFetch(_ id: UUID, running: Bool) async throws {
        for _ in 0..<500 where LiveFolders.shared.isRefreshing(id) != running { try await Task.sleep(for: .milliseconds(10)) }
        #expect(LiveFolders.shared.isRefreshing(id) == running)
    }

    /// The open menu's first line follows the fetch: Updating…, then Updated Just Now, or Couldn’t Refresh, without
    /// closing, and the item the keys were on stays lit.
    @Test func anOpenLiveFoldersMenuFollowsItsFetch() async throws {
        try await withLiveFolder("https://example.com/menu/open") { controller, folder, gate in
            let rss = Data("<rss version=\"2.0\"><channel><title>T</title><item><title>N</title><link>https://example.com/menu/n</link><guid>n</guid></item></channel></rss>".utf8)
            LiveFoldersTests.Server.answer("https://example.com/menu/open", .init(body: rss))
            let row = try #require(controller.sidebar.list.folderRow(folder.id))
            LiveFolders.shared.refreshNow(folder.id)
            try await waitForFetch(folder.id, running: true)
            let panel = try #require(MenuPanel.show(menu: SidebarMenus.folderMenu(for: folder, controller: controller), from: row))
            defer { panel.close(animated: false) }
            #expect(panel.itemTitles.first == "Updating…")
            #expect(panel.debugIsEnabled("Mark All as Read") == false)
            panel.debugKey(125)
            let lit = try #require(panel.highlightedIndex.map { panel.itemTitles[$0] })
            gate.signal()
            try await waitForFetch(folder.id, running: false)
            #expect(MenuPanel.current === panel)
            #expect(panel.itemTitles.first == "Updated Just Now")
            #expect(panel.highlightedIndex.map { panel.itemTitles[$0] } == lit)
            // Its new page: Mark All as Read can be chosen now.
            #expect(panel.debugIsEnabled("Mark All as Read") == true)
            // A failure shows in place: why, and Try Again.
            LiveFoldersTests.Server.answer("https://example.com/menu/open", .init(status: 500))
            LiveFolders.shared.refreshNow(folder.id)
            try await waitForFetch(folder.id, running: true)
            #expect(panel.itemTitles.first == "Updating…")
            gate.signal()
            try await waitForFetch(folder.id, running: false)
            #expect(MenuPanel.current === panel)
            #expect(Array(panel.itemTitles.prefix(3)) == ["Updated Just Now", LiveProblem.status(500).message, "Try Again"])
            #expect(panel.highlightedIndex.map { panel.itemTitles[$0] } == lit)
        }
    }

    /// The row's chip turns only while its folder fetches, and nothing is left animating after; with Reduce Motion it
    /// shows the updating mark standing still.
    @Test(.animationsOn) func aLiveFoldersRowSpinsOnlyWhileItFetches() async throws {
        try await withLiveFolder("https://example.com/menu/spin") { controller, folder, gate in
            let row = try #require(controller.sidebar.list.folderRow(folder.id) as? FolderRowView)
            #expect(!row.isUpdating && !row.isChipSpinning)
            LiveFolders.shared.refreshNow(folder.id)
            try await waitForFetch(folder.id, running: true)
            #expect(row.isUpdating && row.isChipSpinning)
            gate.signal()
            try await waitForFetch(folder.id, running: false)
            #expect(!row.isUpdating && !row.isChipSpinning)
            func animating(_ layer: CALayer?) -> Bool {
                guard let layer else { return false }
                return !(layer.animationKeys() ?? []).isEmpty || (layer.sublayers ?? []).contains(where: animating)
            }
            #expect(!animating(row.layer))
            Tokens.Motion.debugReduceMotion = true
            defer { Tokens.Motion.debugReduceMotion = false }
            LiveFolders.shared.refreshNow(folder.id)
            try await waitForFetch(folder.id, running: true)
            #expect(row.isUpdating && !row.isChipSpinning)
            gate.signal()
            try await waitForFetch(folder.id, running: false)
            #expect(!row.isUpdating)
        }
    }

    /// The sheet's heading wears the folder's icon as its row does, and clicking it opens the folder's icon grid;
    /// what's picked there is kept on Save, and a new folder takes it when it's added.
    @Test func theLiveFolderSheetsIconIsTheFoldersAndChangesIt() throws {
        try inWindow(["A"]) { controller, _, space in
            let site = try #require(URL(string: "https://github.com/"))
            FaviconStore.shared.remember(NSImage(size: NSSize(width: 16, height: 16)), for: site)
            let mark = try #require(FaviconStore.shared.cachedIcon(for: site))
            let folder = try #require(Library.shared.addLiveFolder(named: "Mine", source: .gitHub(.issues, user: "octocat"), limit: 10,
                                                                   namedByFeed: false, in: space))
            controller.sidebar.list.reload(animated: false)
            let row = try #require(controller.sidebar.list.folderRow(folder.id) as? FolderRowView)
            controller.editLiveFolder(folder.id)
            let sheet = try #require(LiveFolderSheet.current)
            sheet.layoutSubtreeIfNeeded()
            #expect(sheet.header.pictureImage === mark)
            #expect(row.icon.image === mark)
            let button = try #require(sheet.header.pictureButton)
            #expect(button.toolTip == SidebarMenus.changeIconTitle)
            #expect(button.accessibilityPerformPress())
            let picker = try #require(IconPickerPanel.current)
            #expect(picker.isDescendant(of: sheet))
            picker.grid.pick("star")
            #expect(sheet.header.pictureImage !== mark)
            sheet.debugAnswer(true)
            #expect(Library.shared.folder(folder.id)?.icon == "star")
            // A new one: the feed mark until there's a source, then the picked icon once added.
            controller.newLiveFolder()
            let fresh = try #require(LiveFolderSheet.current)
            defer { fresh.close() }
            #expect(fresh.header.pictureImage != nil)
            #expect(try #require(fresh.header.pictureButton).accessibilityPerformPress())
            try #require(IconPickerPanel.current).grid.pick("flame")
            func fields(_ view: NSView) -> [FilledField] { view.subviews.flatMap { (($0 as? FilledField).map { [$0] } ?? []) + fields($0) } }
            let field = try #require(fields(fresh).first)
            field.stringValue = "example.com/menu/new.xml"
            fresh.revalidate()
            fresh.debugAnswer(true)
            let made = try #require(Library.shared.liveFolders.first { $0.live?.source.address?.absoluteString == "https://example.com/menu/new.xml" })
            #expect(made.icon == "flame")
        }
    }

    /// The live folder sheet: the source first, then what to show; dropdowns as wide as the fields; a note that says
    /// what the list shows and how often it checks; the name it will use when left empty; a username GitHub can't
    /// have keeps Save off.
    @Test func theLiveFolderSheetSaysWhatItShowsAndHowOften() throws {
        try inWindow(["A"]) { controller, _, space in
            let folder = try #require(Library.shared.addLiveFolder(named: "Mine", source: .gitHub(.repositoryIssues, user: "octocat"), limit: 10,
                                                                   namedByFeed: false, in: space))
            controller.editLiveFolder(folder.id)
            let sheet = try #require(LiveFolderSheet.current)
            defer { sheet.close() }
            sheet.layoutSubtreeIfNeeded()
            func all<T: NSView>(_ kind: T.Type, in view: NSView) -> [T] { view.subviews.flatMap { (($0 as? T).map { [$0] } ?? []) + all(kind, in: $0) } }
            func note() -> String? { all(NSTextField.self, in: sheet).map { $0.stringValue }.first { $0.contains("Checks every") } }
            #expect(note() == "Open issues in public repositories octocat owns, newest activity first. Checks every 30 minutes, or hourly in Low Power Mode.")
            let fields = all(FilledField.self, in: sheet)
            let user = try #require(fields.first { $0.stringValue == "octocat" })
            let name = try #require(fields.first { $0.stringValue == "Mine" })
            let dropdowns = all(DropdownButton.self, in: sheet).filter { !$0.isHidden }
            #expect(dropdowns.count == 2)
            // Username above List, every control the width of the fields.
            for dropdown in dropdowns {
                #expect(dropdown.frame.width == user.frame.width)
                #expect(dropdown.frame.minY > user.frame.minY)
            }
            name.stringValue = ""
            sheet.revalidate()
            #expect(name.placeholder == LiveFolderSheet.listTitle(.repositoryIssues))
            user.stringValue = "not a user!"
            sheet.revalidate()
            #expect(user.isInvalid)
            #expect(note()?.hasPrefix("Open issues in public repositories this user owns") == true)
            sheet.debugAnswer(true)
            #expect(Library.shared.folder(folder.id)?.live?.source == .gitHub(.repositoryIssues, user: "octocat"))
        }
    }

    /// Every item of a drawn menu, submenus' too, with whether it has a picture.
    private func drawn(_ menu: NSMenu) -> [(title: String, pictured: Bool)] {
        func walk(_ entries: [MenuPanel.Entry]) -> [(title: String, pictured: Bool)] {
            entries.flatMap { entry -> [(title: String, pictured: Bool)] in
                guard case .item(let item) = entry else { return [] }
                return [(item.title, item.symbol != nil || item.image != nil)] + walk(item.submenu ?? [])
            }
        }
        return walk(MenuPanel.entries(from: menu))
    }

    private func item(_ title: String, in menu: NSMenu) -> MenuPanel.Item? {
        MenuPanel.entries(from: menu).compactMap { entry -> MenuPanel.Item? in
            if case .item(let item) = entry, item.title == title { item } else { nil }
        }.first
    }

    /// The sidebar's right-click menus are Zigzag's own: the AppKit menu's items in order, each with its symbol.
    @Test func everySidebarMenuItemHasAPicture() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, space in
            let manager = controller.tabManager
            manager.bookmarkTab(tabs[2], in: space)
            let pin = try #require(tabs[2].bookmarkID.flatMap { Library.shared.bookmark($0) })
            let folder = try #require(Library.shared.addFolder(named: "Shelf", with: [pin.id], in: space))
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/favorite")!, title: "Favorite", in: manager.profile.id)
            let menus: [NSMenu] = [
                SidebarMenus.tabMenu(for: tabs[1], controller: controller),
                SidebarMenus.tabMenu(for: tabs[0], controller: controller),
                SidebarMenus.bookmarkMenu(for: pin, controller: controller),
                SidebarMenus.folderMenu(for: folder, controller: controller),
                SidebarMenus.favoriteMenu(for: favorite, controller: controller),
                SidebarMenus.spaceMenu(for: space, controller: controller),
                SidebarMenus.markedMenu(for: [.tab(tabs[0].id), .tab(tabs[1].id)], controller: controller),
            ]
            for menu in menus {
                let items = drawn(menu)
                #expect(!items.isEmpty)
                for item in items { #expect(item.pictured, "\(item.title)") }
                let top = MenuPanel.entries(from: menu).compactMap { entry -> String? in if case .item(let item) = entry { item.title } else { nil } }
                #expect(top == menu.items.filter { !$0.isSeparatorItem && !$0.isSectionHeader }.map(\.title))
            }
            #expect(item("Delete Space", in: SidebarMenus.spaceMenu(for: space, controller: controller))?.isDestructive == true)
        }
    }

    /// Every tab's drawn menu shows the menu bar's keys, as they are now.
    @Test func theDrawnMenuShowsTheMenuBarsKeys() throws {
        try inWindow(["A", "B"]) { controller, tabs, _ in
            let close = item("Close Tab", in: SidebarMenus.tabMenu(for: tabs[0], controller: controller))
            #expect(close?.shortcut == Shortcuts.keys(for: #selector(BrowserWindowController.closeTab(_:))))
            #expect(close?.shortcut.isEmpty == false)
            #expect(item("Close Tab", in: SidebarMenus.tabMenu(for: tabs[1], controller: controller))?.shortcut == close?.shortcut)
        }
    }

    /// Every drawn sidebar menu shows the menu bar's keys on an item for the same action: a tab's, a pinned page's
    /// (loaded or not), a favorite's, a space's, picked rows' and the +'s.
    @Test func everySidebarMenuShowsTheMenuBarsKeysForTheSameAction() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, space in
            typealias C = BrowserWindowController
            let manager = controller.tabManager
            manager.bookmarkTab(tabs[2], in: space)
            let pin = try #require(tabs[2].bookmarkID.flatMap { Library.shared.bookmark($0) })
            let resting = Library.shared.addBookmark(url: URL(string: "https://example.com/menu/resting")!, title: "Resting", to: space)
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/favorite")!, title: "Favorite", in: manager.profile.id)
            let actions: [String: Selector] = [
                "Reload Page": #selector(C.reloadPage(_:)), "Duplicate Tab": #selector(C.duplicateTab(_:)), "Suspend Page": #selector(C.suspendPage(_:)),
                "Mute Tab": #selector(C.toggleMute(_:)), "Unmute Tab": #selector(C.toggleMute(_:)), "Copy Link": #selector(C.copyPageURL(_:)),
                "Pin Tab": #selector(C.toggleBookmark(_:)), "Unpin Tab": #selector(C.toggleBookmark(_:)), "Move to Tabs": #selector(C.toggleBookmark(_:)),
                "Add to Favorites": #selector(C.addToFavorites(_:)), "Close Tab": #selector(C.closeTab(_:)), "Close Tabs Below": #selector(C.closeTabsBelow(_:)),
                "Close Other Tabs": #selector(C.closeOtherTabs(_:)), "Edit Space…": #selector(C.renameSpace(_:)), "New Space": #selector(C.newSpace(_:)),
                "New Tab": #selector(C.newTab(_:)),
            ]
            var menus: [[MenuPanel.Entry]] = [
                SidebarMenus.tabMenu(for: tabs[0], controller: controller), SidebarMenus.tabMenu(for: tabs[1], controller: controller),
                SidebarMenus.bookmarkMenu(for: pin, controller: controller), SidebarMenus.favoriteMenu(for: favorite, controller: controller),
                SidebarMenus.spaceMenu(for: space, controller: controller),
                SidebarMenus.markedMenu(for: [.tab(tabs[0].id), .tab(tabs[1].id)], controller: controller),
            ].map { MenuPanel.entries(from: $0) }
            if let resting { menus.append(MenuPanel.entries(from: SidebarMenus.bookmarkMenu(for: resting, controller: controller))) }
            menus += [SidebarMenus.addPanel(controller: controller), SidebarMenus.blankPanel(controller: controller)]
            @MainActor func items(_ entries: [MenuPanel.Entry]) -> [MenuPanel.Item] {
                entries.flatMap { entry -> [MenuPanel.Item] in
                    guard case .item(let item) = entry else { return [] }
                    return [item] + items(item.submenu ?? [])
                }
            }
            var checked = Set<String>()
            for item in menus.flatMap(items) {
                guard let action = actions[item.title] else { continue }
                #expect(item.shortcut == Shortcuts.keys(for: action), "\(item.title)")
                checked.insert(item.title)
            }
            #expect(checked.isSuperset(of: ["Copy Link", "Unpin Tab", "Move to Tabs", "Close Tab", "New Tab", "Edit Space…"]))
        }
    }

    /// A right-click on a tab's row opens the drawn menu and gives AppKit none.
    @Test func aRightClickOnARowOpensTheDrawnMenu() throws {
        try inWindow(["A", "B"]) { controller, tabs, _ in
            controller.sidebar.list.reload(animated: false)
            controller.window?.contentView?.layoutSubtreeIfNeeded()
            let row = try #require(controller.sidebar.list.tabRow(tabs[1].id) as? InteractiveView)
            #expect(row.drawsMenu)
            let point = row.convert(NSPoint(x: 20, y: row.bounds.midY), to: nil)
            let click = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
                                                        windowNumber: controller.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            #expect(row.menu(for: click) == nil)
            row.rightMouseDown(with: click)
            let menu = try #require(MenuPanel.current)
            defer { menu.close(animated: false) }
            #expect(menu.anchor === row)
            #expect(menu.itemTitles.first == "Reload Page")
            #expect(menu.itemTitles.last == "Delete Tab")
        }
    }

    // MARK: Holding Back or Forward (#509)

    /// A Back button in a window, listing three pages the way `showsHistory` does.
    private func heldBack(_ chosen: @escaping (String) -> Void) -> (NSWindow, IconButton) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        window.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let button = IconButton(symbol: "chevron.left", toolTip: "Back")
        button.frame = NSRect(x: 40, y: 500, width: 28, height: 28)
        window.contentView?.addSubview(button)
        BrowserWindowController.showsHistory(button, back: true) { nil }
        // Held still on the button, whatever this Mac's own mouse is doing.
        let held = window.convertPoint(toScreen: NSPoint(x: button.frame.midX, y: button.frame.midY))
        button.heldPointer = { (held, true) }
        button.onRightClick = { _ in
            let menu = NSMenu()
            for title in ["One", "Two", "Three"] { menu.addItem(SidebarMenus.Item(title) { chosen(title) }) }
            return menu
        }
        return (window, button)
    }

    private func mouse(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func middle(of view: NSView) -> NSPoint { view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil) }

    private func until(_ seconds: Double = 10, _ condition: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func holdingBackOpensItsListUnderItAfterTheDelay() async throws {
        var chosen: [String] = []
        let (window, button) = heldBack { chosen.append($0) }
        button.mouseDown(with: mouse(.leftMouseDown, at: middle(of: button), in: window))
        #expect(MenuPanel.current == nil)
        // Held past the delay; a busy Mac can show it later.
        try await Task.sleep(for: .seconds(InteractiveView.holdMenuDelay))
        try #require(await until { MenuPanel.current != nil })
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        #expect(menu.anchor === button)
        #expect(menu.itemTitles == ["One", "Two", "Three"])
        // Under the button.
        #expect(menu.convert(menu.bounds, to: nil).maxY <= button.convert(button.bounds, to: nil).minY)
        // Let go on the button: it stays open to click, and doesn't go back a step.
        var clicked = false
        button.onClick = { _ in clicked = true }
        button.mouseUp(with: mouse(.leftMouseUp, at: middle(of: button), in: window))
        #expect(MenuPanel.current === menu)
        #expect(!clicked && chosen.isEmpty)
    }

    @Test func aQuickClickOnBackGoesOneStepWithNoList() {
        let (window, button) = heldBack { _ in }
        var clicks = 0
        button.onClick = { _ in clicks += 1 }
        button.mouseDown(with: mouse(.leftMouseDown, at: middle(of: button), in: window))
        button.mouseUp(with: mouse(.leftMouseUp, at: middle(of: button), in: window))
        #expect(clicks == 1)
        // The hold that never came stays away.
        button.holdElapsed()
        #expect(MenuPanel.current == nil)
    }

    @Test func pressDragAndReleaseOnAPageGoesThere() throws {
        var chosen: [String] = []
        var clicks = 0
        let (window, button) = heldBack { chosen.append($0) }
        button.onClick = { _ in clicks += 1 }
        button.mouseDown(with: mouse(.leftMouseDown, at: middle(of: button), in: window))
        button.holdElapsed()
        let menu = try #require(MenuPanel.current)
        button.mouseDragged(with: mouse(.leftMouseDragged, at: menu.debugItemPoint(1), in: window))
        #expect(menu.highlightedIndex == 1)
        button.mouseUp(with: mouse(.leftMouseUp, at: menu.debugItemPoint(1), in: window))
        #expect(chosen == ["Two"])
        #expect(clicks == 0)
        #expect(MenuPanel.current == nil)
    }

    @Test func aDisabledBackOpensNothing() {
        let (window, button) = heldBack { _ in }
        button.isEnabled = false
        button.mouseDown(with: mouse(.leftMouseDown, at: middle(of: button), in: window))
        button.holdElapsed()
        #expect(MenuPanel.current == nil)
        // With no pages that way there's no list either.
        BrowserWindowController.showsHistory(button, back: false) { nil }
        button.isEnabled = true
        button.mouseDown(with: mouse(.leftMouseDown, at: middle(of: button), in: window))
        button.holdElapsed()
        #expect(MenuPanel.current == nil)
        button.mouseUp(with: mouse(.leftMouseUp, at: middle(of: button), in: window))
    }

    @Test func aFingerHeldOnBackOpensTheSameList() throws {
        var chosen: [String] = []
        let (_, button) = heldBack { chosen.append($0) }
        let hold = try #require(button.beginTouchHold(at: middle(of: button)))
        hold.showMenu()
        let menu = try #require(MenuPanel.current)
        #expect(menu.anchor === button && menu.itemTitles == ["One", "Two", "Three"])
        hold.moved(to: menu.debugItemPoint(2))
        hold.lifted(at: menu.debugItemPoint(2))
        #expect(chosen == ["Three"])
    }

    @Test func everyBackAndForwardInAWindowListsItsPages() {
        inWindow(["A"]) { controller, _, _ in
            for button in [controller.sidebar.backButton, controller.sidebar.forwardButton] {
                #expect(button.drawsMenu && button.holdOpensMenu && button.offersMenu)
            }
            for card in controller.root.paneCards {
                #expect(card.header.back.holdOpensMenu && card.header.forward.holdOpensMenu)
            }
        }
    }

    // MARK: Unloading a pick (#I6)

    /// A mixed pick of a favorite, a pinned tile, a pinned row and a live folder page offers one Unload item that
    /// unloads every open page and keeps every card and its feed.
    @Test func aMixedPickUnloadsFavoritesPinsTilesRowsAndLivePages() throws {
        try inWindow(["G"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/unload-fav")!, title: "Fav", in: profile)
            let tile = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/unload-tile")!, title: "Tile", to: space))
            let row = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/unload-row")!, title: "Row", to: space))
            let folder = try #require(Library.shared.addFolder(named: "Rows", with: [row.id], in: space))
            let (_, pages) = try livePages(["Live"], in: space)
            let manager = controller.tabManager
            for mark in [favorite, tile, row] { manager.openBookmark(mark) }
            manager.openBookmark(try #require(Library.shared.bookmark(pages[0])))
            reloadCards(controller)
            controller.sidebar.list.reload(animated: false)

            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: tile.id, event: cardClick(.command))
            controller.sidebar.list.mark(pins: [row.id, pages[0]])
            #expect(controller.sidebar.list.marked.count == 2)

            let menu = SidebarMenus.bookmarkMenu(for: tile, controller: controller)
            let unload = try #require(menu.items.first { $0.title.hasPrefix("Unload") }, "\(menu.items.map(\.title))")
            #expect(unload.title == "Unload 4 Pages")
            try run(unload)

            for id in [favorite.id, tile.id, row.id, pages[0]] { #expect(manager.bookmarkTab(for: id) == nil) }
            #expect(Library.shared.isFavorite(favorite.id))
            #expect(Library.shared.bookmark(tile.id) != nil)
            #expect(Library.shared.bookmark(row.id) != nil)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == [row.id])
            #expect(Library.shared.bookmark(pages[0]) != nil)
        }
    }

    /// Unloading a pick changes no card, folder or feed: only the open pages go.
    @Test func anUnloadPickKeepsEveryCardAndItsFeed() throws {
        try inWindow(["G"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/keep-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/keep-pin")!, title: "Pin", to: space))
            let (_, pages) = try livePages(["Live"], in: space)
            let manager = controller.tabManager
            manager.openBookmark(favorite)
            manager.openBookmark(pin)
            manager.openBookmark(try #require(Library.shared.bookmark(pages[0])))
            reloadCards(controller)
            controller.sidebar.list.reload(animated: false)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))
            controller.sidebar.list.mark(pins: pages)
            let setup = Library.shared.snapshot

            let menu = SidebarMenus.bookmarkMenu(for: pin, controller: controller)
            try run(menu.items.first { $0.title == "Unload 3 Pages" })

            #expect(manager.bookmarkTab(for: favorite.id) == nil)
            #expect(manager.bookmarkTab(for: pin.id) == nil)
            #expect(manager.bookmarkTab(for: pages[0]) == nil)
            #expect(Library.shared.snapshot == setup)
        }
    }

    /// The Unload title counts every open page, a split's both.
    @Test func theUnloadTitleCountsEveryPage() throws {
        try inWindow(["G", "H", "I"]) { controller, tabs, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let manager = controller.tabManager
            manager.makeSplit(tabs[0], with: tabs[1])
            manager.bookmarkTab(tabs[0], in: space)
            manager.bookmarkTab(tabs[2], in: space, keepingGroup: false)
            let split = try #require(tabs[0].bookmarkID)
            let single = try #require(tabs[2].bookmarkID)
            reloadCards(controller)
            controller.sidebar.layoutSubtreeIfNeeded()
            _ = controller.cardClicked(.pinned, id: split, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: single, event: cardClick(.command))

            let pin = try #require(Library.shared.bookmark(split))
            let menu = SidebarMenus.bookmarkMenu(for: pin, controller: controller)
            #expect(titles(menu).contains("Unload 3 Pages"), "\(titles(menu))")
        }
    }

    /// A pick with no open page offers no Unload item.
    @Test func aPickWithNoOpenPageOffersNoUnload() throws {
        try inWindow(["G"]) { controller, _, space in
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            let profile = controller.tabManager.profile.id
            let favorite = Library.shared.addFavorite(url: URL(string: "https://example.com/menu/closed-fav")!, title: "Fav", in: profile)
            let pin = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/menu/closed-pin")!, title: "Pin", to: space))
            reloadCards(controller)
            _ = controller.cardClicked(.favorite, id: favorite.id, event: cardClick(.command))
            _ = controller.cardClicked(.pinned, id: pin.id, event: cardClick(.command))

            for menu in [SidebarMenus.favoriteMenu(for: favorite, controller: controller),
                         SidebarMenus.bookmarkMenu(for: pin, controller: controller)] {
                #expect(!titles(menu).contains { $0.hasPrefix("Unload") }, "\(titles(menu))")
            }
        }
    }
}

/// Back held with the mouse through the window's own event path, onto a real page's history (#509).
@MainActor
struct BackHoldEventTests {
    private func pages(_ names: [String], _ body: ([URL]) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("hold-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let urls = try names.map { name in
            let url = folder.appendingPathComponent("\(name).html")
            try "<title>\(name)</title><p>\(name)".write(to: url, atomically: true, encoding: .utf8)
            return url
        }
        try await body(urls)
    }

    private func until(_ seconds: Double = 10, _ condition: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }

    /// A window whose tab went through `urls`, on the last.
    private func inWindow(_ urls: [URL], _ body: (BrowserWindowController, Tab) async throws -> Void) async throws {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let tab = Tab(url: urls[0], title: "0", spaceID: space)
        manager.adopt([tab], in: space)
        manager.select(tab)
        // Off screen, out of the pointer's way, and in front of this process's other windows only.
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: -6000, y: 200, width: 1000, height: 700))
        defer { controller.window?.close() }
        let window = try #require(controller.window)
        if let top = NSApp.orderedWindows.first(where: { $0 !== window }) {
            window.order(.above, relativeTo: top.windowNumber)
        } else {
            window.orderBack(nil)
        }
        window.setFrameOrigin(NSPoint(x: -6000, y: 200))
        #expect(MenuPanel.current == nil, "a menu left open by an earlier test")
        for url in urls {
            if url != urls[0] { tab.load(url) }
            #expect(await until { tab.webView?.url == url && tab.webView?.isLoading == false })
        }
        window.layoutIfNeeded()
        try await body(controller, tab)
    }

    /// The pointer and left button the control reads, moved by the events sent.
    private final class Pointer {
        var location = NSPoint.zero
        var leftDown = false
    }

    /// Straight to the window, as AppKit hands it a click; `delivered` false drops the drags and release, as the window server can.
    private func send(_ type: NSEvent.EventType, at point: NSPoint, to window: NSWindow, pointer: Pointer, delivered: Bool = true) {
        pointer.location = window.convertPoint(toScreen: point)
        pointer.leftDown = type != .leftMouseUp
        guard delivered || type == .leftMouseDown,
              let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        else { return }
        if type == .leftMouseDown, let frame = window.contentView?.superview {
            let hit = frame.hitTest(frame.convert(point, from: nil))
            #expect(hit is InteractiveView, "the press lands on \(hit.map { "\(Swift.type(of: $0))" } ?? "nothing")")
        }
        window.sendEvent(event)
    }

    private func middle(of view: NSView) -> NSPoint { view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil) }

    /// Down on Back, held past the delay, dragged onto the second page in the list and let go there.
    private func pressDragRelease(_ button: InteractiveView, in window: NSWindow, delivered: Bool = true) async throws {
        let pointer = Pointer()
        button.heldPointer = { (pointer.location, pointer.leftDown) }
        let start = middle(of: button)
        send(.leftMouseDown, at: start, to: window, pointer: pointer)
        // Held past the delay; a busy Mac can show it later.
        try await Task.sleep(for: .seconds(InteractiveView.holdMenuDelay))
        try #require(await until { MenuPanel.current != nil })
        let menu = try #require(MenuPanel.current)
        #expect(menu.anchor === button)
        #expect(menu.itemTitles == ["two", "one"])
        send(.leftMouseDragged, at: NSPoint(x: start.x + 2, y: start.y - 6), to: window, pointer: pointer, delivered: delivered)
        send(.leftMouseDragged, at: menu.debugItemPoint(1), to: window, pointer: pointer, delivered: delivered)
        // The row under the pointer lights as it does under a finger.
        #expect(await until { menu.highlightedIndex == 1 })
        send(.leftMouseUp, at: menu.debugItemPoint(1), to: window, pointer: pointer, delivered: delivered)
    }

    @Test func pressDragAndReleaseOnTheSidebarsBackGoesThere() async throws {
        try await pages(["one", "two", "three"]) { urls in
            try await inWindow(urls) { controller, tab in
                let window = try #require(controller.window)
                let button = controller.sidebar.backButton
                #expect(button.isEnabled)
                try await pressDragRelease(button, in: window)
                #expect(await until { tab.webView?.url == urls[0] && tab.webView?.isLoading == false })
                #expect(MenuPanel.current == nil)
            }
        }
    }

    /// Back and Forward sit in the title bar's band: a press held and slid from them never moves the window.
    @Test func backAndForwardAreNotWindowDragArea() async throws {
        try await pages(["one", "two"]) { urls in
            try await inWindow(urls) { controller, _ in
                let window = try #require(controller.window)
                window.orderFrontRegardless()
                window.setFrameOrigin(NSPoint(x: -6000, y: 200))
                window.displayIfNeeded()
                @MainActor func moves(_ point: NSPoint) -> Bool? {
                    RunLoop.current.run(until: Date().addingTimeInterval(0.3))
                    return DebugBridge.windowServerMoves(window, at: point)
                }
                let back = middle(of: controller.sidebar.backButton)
                // AppKit's own region, unpublished: where it can't be read, nothing to check.
                guard let backMoves = moves(back) else { return }
                #expect(backMoves == false)
                #expect(moves(middle(of: controller.sidebar.forwardButton)) == false)
            }
        }
    }

    /// The window server counts the sidebar's top row as window drag area, so the drag may never arrive.
    @Test func pressDragAndReleaseGoesThereWhenTheDragNeverArrives() async throws {
        try await pages(["one", "two", "three"]) { urls in
            try await inWindow(urls) { controller, tab in
                let window = try #require(controller.window)
                try await pressDragRelease(controller.sidebar.backButton, in: window, delivered: false)
                #expect(await until { tab.webView?.url == urls[0] && tab.webView?.isLoading == false })
                #expect(MenuPanel.current == nil)
            }
        }
    }

    @Test func holdAndReleaseOnBackLeavesTheListOpen() async throws {
        try await pages(["one", "two", "three"]) { urls in
            try await inWindow(urls) { controller, tab in
                let window = try #require(controller.window)
                let button = controller.sidebar.backButton
                let pointer = Pointer()
                button.heldPointer = { (pointer.location, pointer.leftDown) }
                let point = middle(of: button)
                send(.leftMouseDown, at: point, to: window, pointer: pointer)
                try await Task.sleep(for: .seconds(InteractiveView.holdMenuDelay))
                try #require(await until { MenuPanel.current != nil })
                let menu = try #require(MenuPanel.current)
                defer { menu.close(animated: false) }
                send(.leftMouseUp, at: point, to: window, pointer: pointer)
                try await Task.sleep(for: .milliseconds(200))
                #expect(MenuPanel.current === menu)
                #expect(tab.webView?.url == urls[2])
            }
        }
    }

    @Test func pressDragAndReleaseOnTheTopBarsBackGoesThere() async throws {
        let place = BrowserRootView.addressBarPlace
        defer { BrowserRootView.addressBarPlace = place }
        BrowserRootView.addressBarPlace = .always
        try await pages(["one", "two", "three"]) { urls in
            try await inWindow(urls) { controller, tab in
                controller.placeAddress()
                controller.window?.layoutIfNeeded()
                let window = try #require(controller.window)
                let button = controller.sidebar.backButton
                #expect(button.isDescendant(of: controller.root.topBar))
                try await pressDragRelease(button, in: window, delivered: false)
                #expect(await until { tab.webView?.url == urls[0] && tab.webView?.isLoading == false })
                #expect(MenuPanel.current == nil)
            }
        }
    }

    /// A right-press on Back in the title bar's strip opens its list at once; slide onto a page and let go.
    @Test func aRightPressOnTheSidebarsBackSlidesToAPage() async throws {
        try await pages(["one", "two", "three"]) { urls in
            try await inWindow(urls) { controller, tab in
                let window = try #require(controller.window)
                func right(_ type: NSEvent.EventType, at point: NSPoint) {
                    window.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
                }
                right(.rightMouseDown, at: middle(of: controller.sidebar.backButton))
                let menu = try #require(MenuPanel.current)
                defer { menu.close(animated: false) }
                #expect(menu.itemTitles == ["two", "one"])
                right(.rightMouseDragged, at: menu.debugItemPoint(0))
                right(.rightMouseDragged, at: menu.debugItemPoint(1))
                #expect(menu.highlightedIndex == 1)
                try await Task.sleep(for: .milliseconds(250))
                right(.rightMouseUp, at: menu.debugItemPoint(1))
                #expect(await until { tab.webView?.url == urls[0] && tab.webView?.isLoading == false })
                #expect(MenuPanel.current == nil)
            }
        }
    }

    @Test func aPlainClickOnTheSidebarsBackGoesOneStep() async throws {
        try await pages(["one", "two", "three"]) { urls in
            try await inWindow(urls) { controller, tab in
                let window = try #require(controller.window)
                let pointer = Pointer()
                let point = middle(of: controller.sidebar.backButton)
                send(.leftMouseDown, at: point, to: window, pointer: pointer)
                send(.leftMouseUp, at: point, to: window, pointer: pointer)
                #expect(await until { tab.webView?.url == urls[1] && tab.webView?.isLoading == false })
                #expect(MenuPanel.current == nil)
            }
        }
    }
}

/// A press held into a drawn menu, slid onto an item and let go, as in every Mac menu: a right-press (a two-finger
/// click held on the trackpad), a Control-press, or a press on a menu button.
@MainActor
struct MenuPressTests {
    private final class Log {
        var chosen: [String] = []
        var clicks = 0
    }

    private func window() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: -6000, y: 200, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        window.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        return window
    }

    /// A window with a row whose right-click opens One, Two, a line, Off (dimmed) and More, with Inner in it.
    private func host(_ log: Log) -> (NSWindow, InteractiveView) {
        let window = window()
        let row = InteractiveView(frame: NSRect(x: 100, y: 300, width: 200, height: 30))
        row.drawsMenu = true
        row.onClick = { _ in log.clicks += 1 }
        row.onRightClick = { _ in
            let menu = NSMenu()
            menu.autoenablesItems = false
            menu.addItem(SidebarMenus.Item("One") { log.chosen.append("One") })
            menu.addItem(SidebarMenus.Item("Two") { log.chosen.append("Two") })
            menu.addItem(.separator())
            menu.addItem(SidebarMenus.Item("Off", enabled: false) { log.chosen.append("Off") })
            let more = SidebarMenus.Item("More") {}
            let inner = NSMenu()
            inner.addItem(SidebarMenus.Item("Inner") { log.chosen.append("Inner") })
            more.submenu = inner
            menu.addItem(more)
            return menu
        }
        window.contentView?.addSubview(row)
        return (window, row)
    }

    private func mouse(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow, flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func middle(of view: NSView) -> NSPoint { view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil) }

    /// Long enough held that letting go is a choice, not a click.
    private func hold() async throws { try await Task.sleep(for: .milliseconds(250)) }

    @Test func aRightPressSlidOntoAnItemAndLetGoChoosesIt() async throws {
        let log = Log()
        let (window, row) = host(log)
        let start = middle(of: row)
        row.rightMouseDown(with: mouse(.rightMouseDown, at: start, in: window))
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        #expect(menu.anchor === row)
        row.rightMouseDragged(with: mouse(.rightMouseDragged, at: NSPoint(x: start.x + 3, y: start.y - 8), in: window))
        row.rightMouseDragged(with: mouse(.rightMouseDragged, at: menu.debugItemPoint(1), in: window))
        // The item under the pointer lights while the press is down.
        #expect(menu.highlightedIndex == 1)
        try await hold()
        row.rightMouseUp(with: mouse(.rightMouseUp, at: menu.debugItemPoint(1), in: window))
        #expect(log.chosen == ["Two"])
        #expect(log.clicks == 0)
        #expect(MenuPanel.current == nil)
    }

    @Test func aRightClickInPlaceLeavesTheMenuOpenToClick() async throws {
        let log = Log()
        let (window, row) = host(log)
        let start = middle(of: row)
        row.rightMouseDown(with: mouse(.rightMouseDown, at: start, in: window))
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        try await hold()
        row.rightMouseUp(with: mouse(.rightMouseUp, at: start, in: window))
        #expect(MenuPanel.current === menu)
        #expect(log.chosen.isEmpty && log.clicks == 0)
    }

    @Test func aQuickWobblyClickLeavesTheMenuOpen() throws {
        let log = Log()
        let (window, row) = host(log)
        let start = middle(of: row)
        row.rightMouseDown(with: mouse(.rightMouseDown, at: start, in: window))
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        // Up at once, a few points down onto the first item: a click, not a choice.
        row.rightMouseDragged(with: mouse(.rightMouseDragged, at: menu.debugItemPoint(0), in: window))
        row.rightMouseUp(with: mouse(.rightMouseUp, at: menu.debugItemPoint(0), in: window))
        #expect(MenuPanel.current === menu)
        #expect(log.chosen.isEmpty)
    }

    @Test func lettingGoOnALineOrADimmedItemLeavesItOpenAndOutsideClosesIt() async throws {
        for target in ["line", "dimmed", "outside"] {
            let log = Log()
            let (window, row) = host(log)
            row.rightMouseDown(with: mouse(.rightMouseDown, at: middle(of: row), in: window))
            let menu = try #require(MenuPanel.current)
            defer { menu.close(animated: false) }
            let frame = menu.convert(menu.bounds, to: nil)
            let two = menu.debugItemPoint(1), off = menu.debugItemPoint(2)
            let point = switch target {
            case "line": NSPoint(x: two.x, y: (two.y + off.y) / 2)
            case "dimmed": off
            default: NSPoint(x: frame.maxX + 60, y: frame.midY)
            }
            row.rightMouseDragged(with: mouse(.rightMouseDragged, at: menu.debugItemPoint(0), in: window))
            row.rightMouseDragged(with: mouse(.rightMouseDragged, at: point, in: window))
            try await hold()
            row.rightMouseUp(with: mouse(.rightMouseUp, at: point, in: window))
            #expect(log.chosen.isEmpty, "\(target)")
            if target == "outside" {
                #expect(MenuPanel.current == nil, "\(target)")
            } else {
                #expect(MenuPanel.current === menu, "\(target)")
            }
        }
    }

    @Test func slidingOntoASubmenuOpensItAndLettingGoInItChooses() async throws {
        let log = Log()
        let (window, row) = host(log)
        row.rightMouseDown(with: mouse(.rightMouseDown, at: middle(of: row), in: window))
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        row.rightMouseDragged(with: mouse(.rightMouseDragged, at: menu.debugItemPoint(0), in: window))
        row.rightMouseDragged(with: mouse(.rightMouseDragged, at: menu.debugItemPoint(3), in: window))
        #expect(menu.highlightedIndex == 3)
        try await Task.sleep(for: .milliseconds(400))
        let sub = try #require(menu.openSubmenu)
        #expect(sub.itemTitles == ["Inner"])
        row.rightMouseDragged(with: mouse(.rightMouseDragged, at: sub.debugItemPoint(0), in: window))
        #expect(sub.highlightedIndex == 0)
        #expect(menu.highlightedIndex == 3)
        row.rightMouseUp(with: mouse(.rightMouseUp, at: sub.debugItemPoint(0), in: window))
        #expect(log.chosen == ["Inner"])
        #expect(MenuPanel.current == nil)
    }

    @Test func aControlPressSlidOntoAnItemChoosesItWithoutAClick() async throws {
        let log = Log()
        let (window, row) = host(log)
        row.mouseDown(with: mouse(.leftMouseDown, at: middle(of: row), in: window, flags: .control))
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        row.mouseDragged(with: mouse(.leftMouseDragged, at: menu.debugItemPoint(0), in: window, flags: .control))
        #expect(menu.highlightedIndex == 0)
        try await hold()
        row.mouseUp(with: mouse(.leftMouseUp, at: menu.debugItemPoint(0), in: window, flags: .control))
        #expect(log.chosen == ["One"])
        #expect(log.clicks == 0)
    }

    /// The window server can keep a press's drags and release: the menu reads the pointer and the button instead.
    @Test func aPressWhoseDragsNeverArriveStillChooses() async throws {
        let saved = MenuPanel.pressPointer
        defer { MenuPanel.pressPointer = saved }
        let log = Log()
        let (window, row) = host(log)
        let start = middle(of: row)
        var pointer = (location: window.convertPoint(toScreen: start), buttons: 2)
        MenuPanel.pressPointer = { pointer }
        row.rightMouseDown(with: mouse(.rightMouseDown, at: start, in: window))
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        #expect(menu.debugFollowsPress)
        pointer.location = window.convertPoint(toScreen: menu.debugItemPoint(1))
        try await hold()
        #expect(menu.highlightedIndex == 1)
        pointer.buttons = 0
        try await Task.sleep(for: .milliseconds(150))
        #expect(log.chosen == ["Two"])
        #expect(MenuPanel.current == nil)
        // The release that comes late goes nowhere.
        row.rightMouseUp(with: mouse(.rightMouseUp, at: menu.debugItemPoint(1), in: window))
        #expect(log.chosen == ["Two"] && log.clicks == 0)
    }

    /// A finger's hold has its own slide and lift (`TouchHold`); a press of the mouse doesn't take its menu.
    @Test func aMenuAFingerOpensDoesntFollowAPress() throws {
        let log = Log()
        let (_, row) = host(log)
        let hold = try #require(row.beginTouchHold(at: middle(of: row)))
        hold.showMenu()
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        #expect(!menu.debugFollowsPress)
    }

    @Test func aDropdownPressedSlidAndLetGoChoosesOnce() async throws {
        let window = window()
        let dropdown = DropdownButton()
        dropdown.options = ["Red", "Green", "Blue"].map { DropdownButton.Option(title: $0) }
        dropdown.frame = NSRect(x: 200, y: 300, width: 160, height: Tokens.Page.controlHeight)
        window.contentView?.addSubview(dropdown)
        var picked: [Int] = []
        dropdown.onSelect = { picked.append($0) }
        dropdown.mouseDown(with: mouse(.leftMouseDown, at: middle(of: dropdown), in: window))
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        dropdown.mouseDragged(with: mouse(.leftMouseDragged, at: menu.debugItemPoint(2), in: window))
        #expect(menu.highlightedIndex == 2)
        try await hold()
        dropdown.mouseUp(with: mouse(.leftMouseUp, at: menu.debugItemPoint(2), in: window))
        #expect(picked == [2])
        #expect(dropdown.selectedIndex == 2)
        #expect(MenuPanel.current == nil)
    }

    @Test func aMenuButtonPressedSlidAndLetGoChoosesOnce() async throws {
        let window = window()
        let button = IconButton(symbol: "ellipsis", toolTip: "More")
        button.frame = NSRect(x: 200, y: 300, width: 28, height: 28)
        window.contentView?.addSubview(button)
        var chosen: [String] = []
        var opened = 0
        button.clicksOnMouseDown = true
        button.onClick = { _ in
            opened += 1
            MenuPanel.show(["Copy", "Paste"].map { title in .item(MenuPanel.Item(title: title) { chosen.append(title) }) }, from: button)
        }
        button.mouseDown(with: mouse(.leftMouseDown, at: middle(of: button), in: window))
        let menu = try #require(MenuPanel.current)
        defer { menu.close(animated: false) }
        button.mouseDragged(with: mouse(.leftMouseDragged, at: menu.debugItemPoint(1), in: window))
        #expect(menu.highlightedIndex == 1)
        try await hold()
        button.mouseUp(with: mouse(.leftMouseUp, at: menu.debugItemPoint(1), in: window))
        #expect(chosen == ["Paste"])
        #expect(opened == 1)
        #expect(MenuPanel.current == nil)
        #expect(!button.isPressed)
    }

    /// A window over a fresh manager with one blank tab; the library is restored after.
    private func inWindow(_ body: (BrowserWindowController, NSWindow) async throws -> Void) async throws {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        manager.select(manager.newTab(url: URL(string: "about:blank"), spaceID: space))
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: -6000, y: 200, width: 900, height: 600))
        defer { controller.window?.close() }
        let window = try #require(controller.window)
        // Off screen, out of the pointer's way, and in front of this process's other windows only.
        if let top = NSApp.orderedWindows.first(where: { $0 !== window }) {
            window.order(.above, relativeTo: top.windowNumber)
        } else {
            window.orderBack(nil)
        }
        window.setFrameOrigin(NSPoint(x: -6000, y: 200))
        window.layoutIfNeeded()
        try await body(controller, window)
    }

    private func enabledItem(after index: Int, in menu: MenuPanel) -> Int? {
        menu.itemTitles.indices.first { $0 > index && menu.debugIsEnabled(menu.itemTitles[$0]) == true }
    }

    /// The sidebar's +, a pane's …, the address bar's translate button and the rest open their menu as the press goes
    /// down. The camera and microphone buttons are plain toggles rather than menus, so they are not in this list.
    @Test func menuButtonsOpenOnThePress() async throws {
        try await inWindow { controller, _ in
            let sidebar = controller.sidebar
            for button in [sidebar.newSpaceButton, sidebar.address.translateButton] {
                #expect(button.clicksOnMouseDown)
            }
            for card in controller.root.paneCards { #expect(card.header.more.clicksOnMouseDown) }
        }
    }

    @Test func aRightPressOnTheSidebarsEmptySpaceSlidesThroughItsMenu() async throws {
        try await inWindow { controller, window in
            let sidebar = controller.sidebar
            let point = sidebar.convert(NSPoint(x: sidebar.bounds.midX, y: sidebar.bounds.maxY - 80), to: nil)
            sidebar.rightMouseDown(with: mouse(.rightMouseDown, at: point, in: window))
            let menu = try #require(MenuPanel.current)
            defer { menu.close(animated: false) }
            #expect(menu.anchor === sidebar)
            let index = try #require(enabledItem(after: 0, in: menu))
            sidebar.rightMouseDragged(with: mouse(.rightMouseDragged, at: menu.debugItemPoint(index), in: window))
            #expect(menu.highlightedIndex == index)
            let frame = menu.convert(menu.bounds, to: nil)
            try await hold()
            sidebar.rightMouseUp(with: mouse(.rightMouseUp, at: NSPoint(x: frame.maxX + 200, y: frame.midY), in: window))
            #expect(MenuPanel.current == nil)
        }
    }

    /// A tab row in a real window, through the window's own event path: the drags and the release reach the menu.
    @Test func aTabRowsMenuFollowsAPressThroughTheWindow() async throws {
        try await inWindow { controller, window in
            controller.sidebar.list.reload(animated: false)
            window.contentView?.layoutSubtreeIfNeeded()
            let tab = try #require(controller.tabManager.selectedTab)
            let row = try #require(controller.sidebar.list.tabRow(tab.id))
            let start = row.convert(NSPoint(x: 20, y: row.bounds.midY), to: nil)
            window.sendEvent(mouse(.rightMouseDown, at: start, in: window))
            let menu = try #require(MenuPanel.current)
            defer { menu.close(animated: false) }
            #expect(menu.anchor === row)
            window.sendEvent(mouse(.rightMouseDragged, at: menu.debugItemPoint(0), in: window))
            let index = try #require(enabledItem(after: 0, in: menu))
            window.sendEvent(mouse(.rightMouseDragged, at: menu.debugItemPoint(index), in: window))
            #expect(menu.highlightedIndex == index)
            let frame = menu.convert(menu.bounds, to: nil)
            try await hold()
            window.sendEvent(mouse(.rightMouseUp, at: NSPoint(x: frame.maxX + 100, y: frame.midY), in: window))
            #expect(MenuPanel.current == nil)
        }
    }
}
