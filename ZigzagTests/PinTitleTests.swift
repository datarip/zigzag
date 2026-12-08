import AppKit
import Foundation
import Testing
@testable import Zigzag

/// A pin's name carried into the tab it becomes (PR 10, `docs/plans/sidebar-pin-title-to-tab.md`): the pin `D` stays
/// `D` after its page reports the lowercase `d`, a pinned folder and a split keep every page's name, and the page's
/// own title comes back only when asked for. Checked away from the saved library.
@MainActor
struct PinTitleTests {
    private var space: UUID { Library.shared.spaces[0].id }

    /// A pinned page in this test's own corner of the library.
    private func pin(_ title: String, path: String? = nil) throws -> Bookmark {
        let url = URL(string: "https://example.com/\(path ?? UUID().uuidString)")!
        return try #require(Library.shared.addBookmark(url: url, title: title, to: space))
    }

    /// Lets the page report `title`, as WebKit does once it loads.
    private func reportPageTitle(_ title: String, for tab: Tab, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        tab.ensureWebView().loadHTMLString("<!doctype html><html><head><title>\(title)</title></head><body>page</body></html>",
                                           baseURL: URL(string: "https://example.com/")!)
        let end = Date().addingTimeInterval(10)
        while tab.title != title, Date() < end { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(tab.title == title, "the page reported \(title)", sourceLocation: sourceLocation)
    }

    /// The menu's Use Page Title, when the tab offers it.
    private func usePageTitle(in menu: NSMenu) -> NSMenuItem? {
        menu.items.first { $0.title == String(localized: "Use Page Title", comment: "Item in a tab's context menu in the sidebar. The tab shows the name of the pin it came from; this shows the page's own title instead.") }
    }

    // MARK: One pin

    /// The user's case: the pin `D` becomes a tab, and the page's own lowercase `d` does not replace it.
    @Test func aPinTurnedIntoATabKeepsItsNameAfterThePageLoads() async throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let mark = try pin("D")
        let tab = try #require(manager.unbookmark(mark.id, toIndex: 0))
        #expect(tab.customTitle == "D", "the pin's name comes with the tab")
        try await reportPageTitle("d", for: tab)
        #expect(tab.displayTitle == "D", "the page's own lowercase title does not replace the pin's name")
    }

    // MARK: A folder and a split

    /// A pinned folder moved to another window's Tabs section: every page keeps its pin name once loaded.
    @Test func aPinnedFolderMovedToTabsKeepsEveryPageName() async throws {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let target = Library.shared.addSpace(name: "Pin title tabs").id
        let one = try pin("One", path: "one"), two = try pin("Two", path: "two")
        let folder = try #require(Library.shared.addFolder(named: "Docs", with: [one.id, two.id], in: space))
        let source = TabManager(spaceID: space), destination = TabManager(spaceID: target)
        defer { source.invalidate(); destination.invalidate() }
        let sourceWindow = BrowserWindowController(tabManager: source, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        let targetWindow = BrowserWindowController(tabManager: destination, frame: NSRect(x: 900, y: 0, width: 900, height: 700))
        defer { sourceWindow.window?.close(); targetWindow.window?.close() }
        let drop = SidebarDrop(section: .tabs, index: 0, folder: nil, place: .gap(above: nil, below: nil, depth: 0))
        _ = targetWindow.listMovePickedToWindow([.folder(folder.id)], around: .folder(folder.id), to: drop, from: sourceWindow)
        #expect(Library.shared.folder(folder.id) == nil, "the folder leaves Pinned")
        let tabs = destination.tabs(in: target)
        #expect(tabs.map(\.customTitle) == ["One", "Two"], "every page keeps its pin name")
        for (tab, own) in zip(tabs, ["one", "two"]) { try await reportPageTitle(own, for: tab) }
        #expect(tabs.map(\.displayTitle) == ["One", "Two"])
    }

    /// A pinned split unpinned to tabs keeps both pages' names.
    @Test func aPinnedSplitKeepsBothPageNames() async throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let left = try pin("Q4 plan", path: "q4"), right = try pin("Budget", path: "budget")
        Library.shared.addPinnedSplit([left, right], as: PinnedSplit(left: left.id, right: right.id), to: space)
        _ = try #require(manager.unbookmark(left.id, toIndex: 0))
        let tabs = manager.tabs(in: space)
        #expect(tabs.map(\.customTitle) == ["Q4 plan", "Budget"])
        for (tab, own) in zip(tabs, ["q4 planning", "budget"]) { try await reportPageTitle(own, for: tab) }
        #expect(tabs.map(\.displayTitle) == ["Q4 plan", "Budget"])
    }

    // MARK: Going back to the page's own title

    /// Use Page Title shows only while the tab carries a name, and clears it so the page's own title comes back.
    @Test func usePageTitleClearsTheCarriedPinName() async throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let mark = try pin("D")
        let tab = try #require(manager.unbookmark(mark.id, toIndex: 0))
        manager.select(tab)
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        try await reportPageTitle("d", for: tab)
        #expect(tab.displayTitle == "D")
        let menu = SidebarMenus.tabMenu(for: tab, controller: controller)
        #expect(usePageTitle(in: menu) != nil, "the tab carries a pin's name, so it offers the page's own title")
        (try #require(usePageTitle(in: menu)).representedObject as? SidebarMenus.Handler)?.run()
        #expect(tab.customTitle == nil, "the carried name is cleared")
        #expect(tab.displayTitle == "d", "the page's own title shows")
        #expect(usePageTitle(in: SidebarMenus.tabMenu(for: tab, controller: controller)) == nil, "nothing left to take back")
    }

    /// Renaming to an empty name clears the carried pin name, and the page's title shows.
    @Test func renamingTheTabToNothingBringsThePageTitleBack() async throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let mark = try pin("D")
        let tab = try #require(manager.unbookmark(mark.id, toIndex: 0))
        manager.select(tab)
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        try await reportPageTitle("d", for: tab)
        #expect(tab.displayTitle == "D")
        controller.sidebar.list.reload(animated: false)
        controller.window?.layoutIfNeeded()
        let row = try #require(controller.sidebar.list.row(for: tab) as? TabRowView)
        row.onRename?("")
        #expect(tab.customTitle == nil)
        #expect(tab.displayTitle == "d")
    }

    // MARK: Undo, relaunch and reopening

    /// One ⌘Z puts the pin back with the name it had, and redoing the unpin carries the name again.
    @Test func undoRestoresThePinAndItsName() throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let mark = try pin("D")
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        controller.listUnbookmark(mark.id, to: 0, under: nil, group: nil)
        #expect(Library.shared.bookmark(mark.id) == nil)
        #expect(manager.tabs(in: space).map(\.customTitle) == ["D"])
        controller.sidebarUndo.undo()
        #expect(Library.shared.bookmark(mark.id)?.title == "D", "the pin is back with its name")
        #expect(manager.tabs(in: space).isEmpty, "the tab is the pin again")
        controller.sidebarUndo.redo()
        #expect(Library.shared.bookmark(mark.id) == nil)
        #expect(manager.tabs(in: space).map(\.customTitle) == ["D"], "redoing the unpin carries the name again")
    }


    /// The session keeps the carried name, and a restored tab takes it back over the page's own title.
    @Test func aRelaunchKeepsTheCarriedPinName() throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let mark = try pin("D")
        let tab = try #require(manager.unbookmark(mark.id, toIndex: 0))
        let saved = SessionState.TabState(tab)
        #expect(saved.customTitle == "D")
        let read = try JSONDecoder().decode(SessionState.TabState.self, from: JSONEncoder().encode(saved))
        let restored = Tab(id: read.id, url: read.url, title: "d", spaceID: space)
        read.apply(to: restored)
        #expect(restored.displayTitle == "D")
    }

    /// ⇧⌘T brings the tab back with the carried name.
    @Test func aReopenedTabKeepsTheCarriedPinName() throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let mark = try pin("D")
        let tab = try #require(manager.unbookmark(mark.id, toIndex: 0))
        let closed = TabManager.ClosedTab(tab, at: 0)
        #expect(closed.customTitle == "D")
        let back = Tab(url: closed.url, title: "d", spaceID: space)
        closed.apply(to: back)
        #expect(back.displayTitle == "D")
    }

    // MARK: A tab that is already open

    /// The user's drag: the pin is open, and unpinning it keeps the name it was pinned with, not the page's title.
    @Test func anOpenPinKeepsItsNameWhenItBecomesATab() throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let mark = try pin("D")
        let open = Tab(url: mark.url, title: "d", spaceID: space)
        manager.adoptBookmarkTab(open, bookmarkID: mark.id)
        #expect(manager.unbookmark(mark.id, toIndex: 0) === open)
        #expect(open.customTitle == "D")
        #expect(open.displayTitle == "D")
    }

    /// A tab that is already open keeps its own name, and a regular tab open at the pin's page is not renamed.
    @Test func aPinNameIsNotPutOnATabThatIsAlreadyOpen() throws {
        let before = Library.shared.snapshot
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate(); Library.shared.restore(before) }
        let renamed = try pin("D")
        let namedTab = Tab(url: renamed.url, title: "d", spaceID: space)
        namedTab.customTitle = "Mine"
        manager.adoptBookmarkTab(namedTab, bookmarkID: renamed.id)
        #expect(manager.unbookmark(renamed.id, toIndex: 0) === namedTab)
        #expect(namedTab.customTitle == "Mine")
        #expect(namedTab.displayTitle == "Mine")

        // A regular tab already open at the same page is not the pin: it keeps its name, and the pin's tab gets its own.
        let plain = try pin("E", path: "e")
        let regular = Tab(url: plain.url, title: "e", spaceID: space)
        regular.customTitle = "My tab"
        manager.adopt([regular], in: space)
        let made = try #require(manager.unbookmark(plain.id, toIndex: 0))
        #expect(made !== regular)
        #expect(regular.customTitle == "My tab")
        #expect(made.customTitle == "E")
    }
}
