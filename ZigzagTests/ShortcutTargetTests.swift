import AppKit
import Testing
import WebKit
@testable import Zigzag

/// The menu bar's page actions with a row picked in the sidebar: the picked row always wins over the tab on screen.
@MainActor
struct ShortcutTargetTests {
    /// A window over a fresh manager with tabs `titles` in the first space; the library is restored after.
    private func inWindow(_ titles: [String], _ body: (BrowserWindowController, [Tab], UUID) throws -> Void) rethrows {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        for folder in Library.shared.folders(in: space) { Library.shared.removeFolder(folder.id) }
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let tabs = titles.enumerated().map { i, title in
            Tab(url: URL(string: "https://example.com/shortcut/\(i)")!, title: title, spaceID: space)
        }
        manager.adopt(tabs, in: space)
        manager.select(tabs[0])
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        defer { controller.window?.close() }
        controller.sidebar.list.reload(animated: false)
        try body(controller, tabs, space)
    }

    @Test func aMarkedTabIsPinnedAndTheActiveTabIsLeftAlone() throws {
        try inWindow(["A", "B"]) { controller, tabs, _ in
            #expect(controller.tabManager.selectedTab === tabs[0])
            controller.sidebar.list.mark(pages: [tabs[1]])
            #expect(controller.sidebar.list.marked == [.tab(tabs[1].id)])

            controller.toggleBookmark(nil)

            #expect(tabs[1].bookmarkID != nil)
            #expect(tabs[0].bookmarkID == nil)
        }
    }

    @Test func copyPageURLCopiesTheMarkedTabsAddress() throws {
        try inWindow(["A", "B"]) { controller, tabs, _ in
            let board = NSPasteboard.general
            // Fresh copies: an item the general pasteboard already owns cannot be written back to it.
            let saved = (board.pasteboardItems ?? []).map { item in
                let copy = NSPasteboardItem()
                for type in item.types {
                    if let data = item.data(forType: type) { copy.setData(data, forType: type) }
                }
                return copy
            }
            defer {
                board.clearContents()
                if !saved.isEmpty { board.writeObjects(saved) }
            }
            board.clearContents()
            controller.sidebar.list.mark(pages: [tabs[1]])

            controller.copyPageURL(nil)

            let text = board.string(forType: .string)
            #expect(text == tabs[1].url?.absoluteString)
            #expect(text != tabs[0].url?.absoluteString)
        }
    }

    @Test func toggleMuteMutesTheMarkedTab() throws {
        try inWindow(["A", "B"]) { controller, tabs, _ in
            controller.sidebar.list.mark(pages: [tabs[1]])

            controller.toggleMute(nil)

            #expect(tabs[1].isMuted)
            #expect(!tabs[0].isMuted)
        }
    }

    @Test func closeTabClosesTheMarkedTab() throws {
        try inWindow(["A", "B"]) { controller, tabs, _ in
            controller.sidebar.list.mark(pages: [tabs[1]])

            controller.closeTab(nil)

            #expect(controller.tabManager.tab(with: tabs[1].id) == nil)
            #expect(controller.tabManager.tab(with: tabs[0].id) === tabs[0])
        }
    }

    @Test func withTheMarkClearedTheActiveTabIsPinnedAgain() throws {
        try inWindow(["A", "B"]) { controller, tabs, _ in
            controller.sidebar.list.mark(pages: [tabs[1]])
            controller.sidebar.list.clearMarks()
            #expect(controller.sidebar.list.marked.isEmpty)

            controller.toggleBookmark(nil)

            #expect(tabs[0].bookmarkID != nil)
            #expect(tabs[1].bookmarkID == nil)
        }
    }

    @Test func aMixedMarkPinsItsTabAndUnpinsItsPinnedPage() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, space in
            controller.bookmarkWithUndo(tabs[2], at: nil, in: space)
            controller.sidebar.list.reload(animated: false)
            let pin = try #require(tabs[2].bookmarkID)
            controller.sidebar.list.mark(pages: [tabs[1]], pins: [pin])
            #expect(controller.sidebar.list.marked.count == 2)

            controller.toggleBookmark(nil)

            #expect(tabs[1].bookmarkID != nil)
            #expect(Library.shared.bookmark(pin) == nil)
            #expect(tabs[2].bookmarkID == nil)
            #expect(tabs[0].bookmarkID == nil)
        }
    }

    // MARK: Live folder pages

    /// A live folder in `space` with a page per title, each new to the folder.
    private func livePages(_ titles: [String], in space: UUID) throws -> (folder: BookmarkFolder, pages: [UUID]) {
        let source = LiveSource.feed(URL(string: "https://example.com/shortcut/live/\(UUID().uuidString)")!)
        let folder = try #require(Library.shared.addLiveFolder(named: "News", source: source, limit: 25, namedByFeed: false, in: space))
        LiveFolders.shared.apply(.entries(titles.enumerated().map { i, title in
            LiveFeed.Entry(key: "page-\(i)", url: URL(string: "https://example.com/shortcut/live/\(folder.id)/\(i)")!, title: title)
        }, title: nil, feed: nil, validators: .init()), to: folder.id)
        return (try #require(Library.shared.folder(folder.id)), try #require(Library.shared.folder(folder.id)).bookmarkIDs)
    }

    private func menuItem(_ action: Selector) -> NSMenuItem {
        NSMenuItem(title: "", action: action, keyEquivalent: "")
    }

    @Test func aMarkedLiveFolderPageIsNotPinned() throws {
        try inWindow(["A"]) { controller, tabs, space in
            let (folder, pages) = try livePages(["One"], in: space)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pins: pages)

            controller.toggleBookmark(nil)

            #expect(tabs[0].bookmarkID == nil)
            #expect(Library.shared.bookmark(pages[0]) != nil)
            #expect(Library.shared.folderID(containing: pages[0]) == folder.id)
            // A live page is not a pin, so Pin Tab is off for it.
            #expect(!controller.validateMenuItem(menuItem(#selector(BrowserWindowController.toggleBookmark(_:)))))
        }
    }

    @Test func aMarkedLiveFolderPageIsNotFiled() throws {
        try inWindow(["A"]) { controller, _, space in
            let (folder, pages) = try livePages(["One"], in: space)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pins: pages)

            controller.savePageToFolder(nil)

            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages)
            #expect(Library.shared.folderID(containing: pages[0]) == folder.id)
            #expect(!controller.validateMenuItem(menuItem(#selector(BrowserWindowController.savePageToFolder(_:)))))
        }
    }

    @Test func aMixedLiveAndTabFileLeavesTheLivePageInItsFeed() throws {
        try inWindow(["A", "B", "C"]) { controller, tabs, space in
            let (folder, pages) = try livePages(["One"], in: space)
            controller.sidebar.list.reload(animated: false)
            controller.sidebar.list.mark(pages: [tabs[1], tabs[2]], pins: pages)

            controller.savePageToFolder(nil)

            #expect(tabs[1].bookmarkID != nil)
            #expect(tabs[2].bookmarkID != nil)
            #expect(Library.shared.folderID(containing: pages[0]) == folder.id)
            #expect(Library.shared.folder(folder.id)?.bookmarkIDs == pages)
        }
    }
}
