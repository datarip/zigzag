import AppKit
import Testing
@testable import Zigzag

/// Tab groups picked with the other sidebar rows (PR 8). A group is a row like a folder, and the tabs it carries
/// leave the picked set so they move once. The cases are the first two in docs/plans/sidebar-tab-group-cross-window.md.
@MainActor
struct TabGroupPickingTests {
    /// ⌘-click picks a group row on its own, and ⇧-click extends through it and the rows below, in list order.
    @Test func aGroupIsPickableWithCommandClickAndShiftClick() {
        let group = UUID()
        let inside = [UUID(), UUID()]
        let below = UUID()
        let all: [SidebarItem] = [.tabGroup(group), .tab(inside[0]), .tab(inside[1]), .tab(below)]

        #expect(SidebarItem.tabGroup(group).isPickable)
        let one = SidebarListView.markedRows([], clicking: .tabGroup(group), anchor: nil, extending: false,
                                             all: all, folders: [], groups: [group: Set(inside)])
        #expect(one == [.tabGroup(group)])

        let through = SidebarListView.markedRows([], clicking: .tab(below), anchor: .tabGroup(group),
                                                 extending: true, all: all, folders: [],
                                                 groups: [group: Set(inside)])
        #expect(through == [.tabGroup(group), .tab(below)])
    }

    /// A group and a tab pick together, and the tabs inside the group leave the set: the group carries them.
    @Test func aGroupAndATabPickTogetherAndTheTabsInsideTheGroupLeaveTheSet() {
        let group = UUID()
        let inside = [UUID(), UUID()]
        let below = UUID()
        let above = UUID()
        let all: [SidebarItem] = [.tab(above), .tabGroup(group), .tab(inside[0]), .tab(inside[1]), .tab(below)]

        let picked = SidebarListView.markedRows([.tab(above)], clicking: .tabGroup(group), anchor: .tab(above),
                                                extending: true, all: all, folders: [],
                                                groups: [group: Set(inside)])
        #expect(picked == [.tab(above), .tabGroup(group)])

        let withBelow = SidebarListView.markedRows(picked, clicking: .tab(below), anchor: .tabGroup(group),
                                                   extending: true, all: all, folders: [],
                                                   groups: [group: Set(inside)])
        #expect(withBelow == [.tab(above), .tabGroup(group), .tab(below)])
        for id in inside { #expect(!withBelow.contains(.tab(id))) }
    }
}

@MainActor
struct TabGroupCrossWindowTests {
    /// Runs `body` against a fresh library, putting the saved one back afterwards.
    private func withLibrary(_ body: () throws -> Void) rethrows {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        try body()
    }

    private func window(_ manager: TabManager, x: CGFloat) -> BrowserWindowController {
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: x, y: 0, width: 900, height: 700))
        controller.window?.orderFront(nil)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.list.layoutSubtreeIfNeeded()
        return controller
    }

    private func rows(_ list: SidebarListView) -> [String: NSRect] {
        Dictionary(uniqueKeysWithValues: list.debugRows().map { ($0.0, $0.1) })
    }

    /// A screen point just above a row, where a drop lands before it.
    private func above(_ name: String, in list: SidebarListView, window: NSWindow) -> NSPoint {
        let frame = rows(list)[name]!
        return window.convertPoint(toScreen: NSPoint(x: frame.midX, y: window.frame.height - (frame.minY + 2)))
    }

    /// A row's middle, where a group row takes a drop whole.
    private func middle(_ name: String, in list: SidebarListView, window: NSWindow) -> NSPoint {
        let frame = rows(list)[name]!
        return window.convertPoint(toScreen: NSPoint(x: frame.midX, y: window.frame.height - frame.midY))
    }

    /// The short line just below a row, set in to the group's own tab level.
    private func belowSetIn(_ name: String, groupRow: String, in list: SidebarListView, window: NSWindow) -> NSPoint {
        let frame = rows(list)[name]!
        let group = rows(list)[groupRow]!
        let x = group.minX + SidebarListView.indent(depth: 1) + 2
        return window.convertPoint(toScreen: NSPoint(x: x, y: window.frame.height - (frame.maxY + 2)))
    }

    /// J, T1 under it and T2 under T1, then S. The first three are the picked run.
    private func makeNestedRun(_ manager: TabManager, in space: UUID)
        -> (parent: Tab, child: Tab, grandchild: Tab, sibling: Tab) {
        let parent = Tab(url: URL(string: "https://example.com/run/j")!, title: "J", spaceID: space)
        let child = Tab(url: URL(string: "https://example.com/run/t1")!, title: "T1", spaceID: space)
        let grandchild = Tab(url: URL(string: "https://example.com/run/t2")!, title: "T2", spaceID: space)
        let sibling = Tab(url: URL(string: "https://example.com/run/s")!, title: "S", spaceID: space)
        manager.adopt([parent, child, grandchild, sibling], in: space)
        manager.move(child, to: 1, nesting: .under(parent.id))
        manager.move(grandchild, to: 2, nesting: .under(child.id))
        return (parent, child, grandchild, sibling)
    }

    private func expectNestedRunInside(_ group: UUID, after before: [UUID],
                                       run: (parent: Tab, child: Tab, grandchild: Tab),
                                       open: Bool, in manager: TabManager) {
        #expect(manager.tabs(inGroup: group).map(\.id) == before + [run.parent.id, run.child.id, run.grandchild.id],
                "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
        #expect(manager.tab(with: run.parent.id)?.parentID == nil)
        #expect(manager.tab(with: run.child.id)?.parentID == run.parent.id)
        #expect(manager.tab(with: run.grandchild.id)?.parentID == run.child.id)
        #expect(manager.group(group)?.isOpen == open)
    }

    /// A group with two tabs, the second nested under the first, folded shut.
    @discardableResult
    private func makeGroup(_ manager: TabManager, in space: UUID, name: String) -> UUID? {
        let tabs = ["One", "Two", "Three"].compactMap { title in
            manager.newTab(url: URL(string: "https://example.com/\(title.lowercased())")!, spaceID: space, select: false)
        }
        guard tabs.count == 3, let group = manager.makeGroup(with: [tabs[0], tabs[1]], name: name) else { return nil }
        manager.move(tabs[1], to: 1, nesting: .under(tabs[0].id))
        manager.setGroupOpen(group, false)
        return group
    }

    /// The same, with each row's own title, so the rows on show can be read by name in a test.
    @discardableResult
    private func makeTitledGroup(_ manager: TabManager, in space: UUID, name: String) -> UUID? {
        let titles = ["One", "Two", "Three"]
        let tabs = titles.map { Tab(url: URL(string: "https://example.com/\($0.lowercased())")!, title: $0, spaceID: space) }
        manager.adopt(tabs, in: space)
        guard let group = manager.makeGroup(with: [tabs[0], tabs[1]], name: name) else { return nil }
        manager.move(tabs[1], to: 1, nesting: .under(tabs[0].id))
        manager.setGroupOpen(group, false)
        return group
    }

    private func drag(_ list: SidebarListView, _ row: String, to screen: NSPoint) -> Bool {
        let finger = TouchCarry()
        TouchCarry.starting = finger
        guard list.debugBeginDrag(row) else { return false }
        finger.move(to: screen)
        finger.release(at: screen)
        return true
    }

    /// ⌘-click marks a group without opening it, and ⇧-click extends the mark through it. A plain click still opens it.
    @Test func aCommandClickMarksAGroupAndAPlainClickOpensIt() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeGroup(manager, in: space, name: "Reading"))
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            let folded = try #require(list.groupRow(group) as? FolderRowView)
            let win = try #require(controller.window)
            func click(_ flags: NSEvent.ModifierFlags) -> NSEvent {
                NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: flags,
                                   timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: win.windowNumber, context: nil, eventNumber: 0,
                                   clickCount: 1, pressure: 1)!
            }

            folded.onClick?(click(.command))
            #expect(manager.group(group)?.isOpen == false, "⌘-click leaves the group folded")
            #expect(list.marked.contains(.tabGroup(group)))
            #expect(folded.isMarked, "the group row draws the blue mark")

            list.debugMark(0, shift: true)
            #expect(list.marked.contains(.tabGroup(group)), "⇧-click keeps the group in the range")

            folded.onClick?(click([]))
            #expect(list.marked.contains(.tabGroup(group)), "a plain click on the marked group keeps the picks")
            #expect(manager.group(group)?.isOpen == true, "a plain click opens the group")
        }
    }

    /// A group dropped in another window's Tabs section lands as one group. It keeps its name, fold state, order and
    /// nested tabs. One undo puts it back in both windows.
    @Test func aPickedGroupToAnotherWindowsTabsKeepsItsNameOpenStateAndOrder() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            let order = sourceManager.tabs(inGroup: group).map(\.id)
            let parent = sourceManager.tabs(inGroup: group).last?.parentID
            _ = targetManager.newTab(url: URL(string: "https://example.com/existing")!, spaceID: space, select: false)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            let row = try #require(rows(targetList).first { $0.key.hasPrefix("tab:") }?.key)

            #expect(drag(source.sidebar.list, "group:Reading", to: above(row, in: targetList, window: try #require(target.window))))
            #expect(targetManager.group(group)?.name == "Reading")
            #expect(targetManager.group(group)?.isOpen == false)
            #expect(targetManager.tabs(inGroup: group).map(\.id) == order)
            #expect(targetManager.tabs(inGroup: group).last?.parentID == parent)
            #expect(sourceManager.tabs(inGroup: group).isEmpty)

            source.sidebarUndo.undo()
            #expect(sourceManager.group(group)?.name == "Reading")
            #expect(sourceManager.tabs(inGroup: group).map(\.id) == order)
            #expect(targetManager.group(group) == nil)
        }
    }

    /// A folded group moved to another window leaves that window on the tab it was showing. It does not select the
    /// group's first tab, which would peek out under the closed row.
    @Test func aFoldedGroupLeavesTheTargetWindowsTabSelected() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: space)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            let existing = try #require(targetManager.newTab(url: URL(string: "https://example.com/existing")!,
                                                             spaceID: space))
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            let row = try #require(rows(targetList).first { $0.key.hasPrefix("tab:") }?.key)

            #expect(drag(source.sidebar.list, "group:Reading", to: above(row, in: targetList, window: try #require(target.window))))
            #expect(targetManager.group(group)?.isOpen == false)
            #expect(targetManager.selectedTab?.id == existing.id, "the target stays on the tab it was showing")
        }
    }

    /// A folded group moved to another window's pinned rows also leaves the target on its own tab.
    @Test func aFoldedGroupPinnedElsewhereLeavesTheTargetWindowsTabSelected() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let targetSpace = Library.shared.addSpace(name: "Folded pin target").id
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: targetSpace)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            let existing = try #require(targetManager.newTab(url: URL(string: "https://example.com/existing")!,
                                                             spaceID: targetSpace))
            _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "Pin", to: targetSpace))
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            let pinRow = try #require(rows(targetList)["pin:Pin"])
            let win = try #require(target.window)
            let point = win.convertPoint(toScreen: NSPoint(x: pinRow.midX, y: win.frame.height - (pinRow.minY + 2)))

            #expect(drag(source.sidebar.list, "group:Reading", to: point))
            #expect(Library.shared.folders(in: targetSpace).contains { $0.groupID == group })
            #expect(targetManager.selectedTab?.id == existing.id, "the target stays on the tab it was showing")
        }
    }

    /// A picked nested run from Personal, dropped on a closed group's row in Other: it lands inside, last, with every
    /// parent, and the group stays closed. One undo puts the run back and leaves the group as it was.
    @Test func aNestedRunDroppedOnAClosedGroupFromAnotherWindowLandsInside() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Closed group run target").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let run = makeNestedRun(sourceManager, in: personal)
            let group = try #require(makeTitledGroup(targetManager, in: other, name: "Reading"))
            let before = targetManager.tabs(inGroup: group).map(\.id)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            let point = middle("group:Reading", in: targetList, window: try #require(target.window))
            source.sidebar.list.mark(pages: [run.parent, run.child, run.grandchild])

            #expect(drag(source.sidebar.list, "tab:J", to: point))
            expectNestedRunInside(group, after: before, run: (run.parent, run.child, run.grandchild), open: false, in: targetManager)
            #expect(sourceManager.tabs(in: personal).map(\.id) == [run.sibling.id], "the whole run leaves Personal")

            target.sidebarUndo.undo()
            #expect(sourceManager.tabs(in: personal).map(\.id)
                    == [run.parent.id, run.child.id, run.grandchild.id, run.sibling.id],
                    "actual \(sourceManager.tabs(in: personal).map(\.displayTitle))")
            #expect(sourceManager.tab(with: run.parent.id)?.parentID == nil)
            #expect(sourceManager.tab(with: run.child.id)?.parentID == run.parent.id)
            #expect(sourceManager.tab(with: run.grandchild.id)?.parentID == run.child.id)
            #expect(targetManager.tabs(inGroup: group).map(\.id) == before)
            #expect(targetManager.group(group)?.isOpen == false)
        }
    }

    /// The same on an open group's row: the run lands last inside, and the group stays open.
    @Test func aNestedRunDroppedOnAnOpenGroupFromAnotherWindowLandsInside() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Open group run target").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let run = makeNestedRun(sourceManager, in: personal)
            let group = try #require(makeTitledGroup(targetManager, in: other, name: "Reading"))
            targetManager.setGroupOpen(group, true)
            let before = targetManager.tabs(inGroup: group).map(\.id)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            targetList.reload(animated: false)
            targetList.layoutSubtreeIfNeeded()
            let point = middle("group:Reading", in: targetList, window: try #require(target.window))
            source.sidebar.list.mark(pages: [run.parent, run.child, run.grandchild])

            #expect(drag(source.sidebar.list, "tab:J", to: point))
            expectNestedRunInside(group, after: before, run: (run.parent, run.child, run.grandchild), open: true, in: targetManager)

            target.sidebarUndo.undo()
            #expect(sourceManager.tabs(in: personal).map(\.id)
                    == [run.parent.id, run.child.id, run.grandchild.id, run.sibling.id])
            #expect(targetManager.tabs(inGroup: group).map(\.id) == before)
            #expect(targetManager.group(group)?.isOpen == true, "the open group stays open")
        }
    }

    /// A run let go on the short line below the open group's last member, set in to the group's own level, joins as
    /// the group's last member.
    @Test func aNestedRunDroppedOnAGroupsInsertionLineFromAnotherWindowLandsInside() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Group line run target").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let run = makeNestedRun(sourceManager, in: personal)
            let group = try #require(makeTitledGroup(targetManager, in: other, name: "Reading"))
            targetManager.setGroupOpen(group, true)
            let before = targetManager.tabs(inGroup: group).map(\.id)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            targetList.reload(animated: false)
            targetList.layoutSubtreeIfNeeded()
            let point = belowSetIn("tab:Two", groupRow: "group:Reading", in: targetList,
                                   window: try #require(target.window))
            source.sidebar.list.mark(pages: [run.parent, run.child, run.grandchild])

            #expect(drag(source.sidebar.list, "tab:J", to: point))
            expectNestedRunInside(group, after: before, run: (run.parent, run.child, run.grandchild), open: true, in: targetManager)

            target.sidebarUndo.undo()
            #expect(sourceManager.tabs(in: personal).map(\.id)
                    == [run.parent.id, run.child.id, run.grandchild.id, run.sibling.id])
            #expect(targetManager.tabs(inGroup: group).map(\.id) == before)
            #expect(targetManager.group(group)?.isOpen == true)
        }
    }

    /// Undo after the cross-window landing: one step restores the source run and the group's own members.
    @Test func undoAfterANestedRunLandsInAGroupRestoresTheSourceAndTheGroup() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Undo group run target").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let run = makeNestedRun(sourceManager, in: personal)
            let group = try #require(makeTitledGroup(targetManager, in: other, name: "Reading"))
            let before = targetManager.tabs(inGroup: group).map(\.id)
            let oldOrder = targetManager.tabs(in: other).map(\.id)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let point = middle("group:Reading", in: target.sidebar.list, window: try #require(target.window))
            source.sidebar.list.mark(pages: [run.parent, run.child, run.grandchild])

            #expect(drag(source.sidebar.list, "tab:J", to: point))
            #expect(targetManager.tabs(inGroup: group).count == before.count + 3)

            target.sidebarUndo.undo()
            #expect(sourceManager.tabs(in: personal).map(\.id)
                    == [run.parent.id, run.child.id, run.grandchild.id, run.sibling.id])
            #expect(sourceManager.tab(with: run.child.id)?.parentID == run.parent.id)
            #expect(sourceManager.tab(with: run.grandchild.id)?.parentID == run.child.id)
            #expect(targetManager.tabs(inGroup: group).map(\.id) == before)
            #expect(targetManager.tabs(in: other).map(\.id) == oldOrder)
            #expect(targetManager.group(group)?.isOpen == false)
        }
    }

    /// A group dropped in another window's pinned rows lands as one folder with its pages in order, and one undo puts
    /// the group back.
    @Test func aPickedGroupToAnotherWindowsPinnedRowsBecomesOneFolder() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let targetSpace = Library.shared.addSpace(name: "Pinned group target").id
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: targetSpace)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            let pages = sourceManager.tabs(inGroup: group).map(\.displayTitle)
            _ = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!, title: "Pin", to: targetSpace))
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            let row = try #require(rows(targetList)["pin:Pin"])
            let point = try #require(target.window).convertPoint(toScreen: NSPoint(x: row.midX, y: try #require(target.window).frame.height - (row.minY + 2)))

            #expect(drag(source.sidebar.list, "group:Reading", to: point))
            let folder = try #require(Library.shared.folders(in: targetSpace).first { $0.groupID == group })
            #expect(folder.name == "Reading")
            let ids = Library.shared.allBookmarkIDs(inFolder: folder.id)
            #expect(ids.compactMap { Library.shared.bookmark($0)?.title } == pages)
            #expect(sourceManager.tabs(inGroup: group).isEmpty)

            source.sidebarUndo.undo()
            #expect(Library.shared.folders(in: targetSpace).contains { $0.groupID == group } == false)
            #expect(sourceManager.tabs(inGroup: group).map(\.displayTitle) == pages)
        }
    }

    /// A group moves to a window showing another space, and its tabs are in that space there.
    @Test func aGroupMovesToAnotherWindowOnAnotherSpace() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Another space").id
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            _ = targetManager.newTab(url: URL(string: "https://example.com/existing")!, spaceID: other, select: false)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            let row = try #require(rows(targetList).first { $0.key.hasPrefix("tab:") }?.key)

            #expect(drag(source.sidebar.list, "group:Reading", to: above(row, in: targetList, window: try #require(target.window))))
            #expect(targetManager.tabs(inGroup: group).count == 2)
            #expect(targetManager.tabs(inGroup: group).allSatisfy { $0.spaceID == other })
        }
    }

    /// Two windows sharing one list: the group shows in both, no tab is copied, and one undo moves it back.
    @Test func aGroupMovesToAnotherWindowOnTheSameSpaceWithoutASecondCopy() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let store = TabStore()
            let sourceManager = TabManager(spaceID: space, store: store)
            let targetManager = TabManager(spaceID: space, store: store)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            let all = sourceManager.tabs(in: space).map(\.id)
            let order = sourceManager.tabs(inGroup: group).map(\.id)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            targetList.reload(animated: false)
            targetList.layoutSubtreeIfNeeded()
            let row = try #require(rows(targetList).first { $0.key.hasPrefix("tab:") }?.key)

            #expect(drag(source.sidebar.list, "group:Reading", to: above(row, in: targetList, window: try #require(target.window))))
            #expect(targetManager.group(group)?.name == "Reading")
            #expect(Set(targetManager.tabs(in: space).map(\.id)) == Set(all))
            #expect(targetManager.tabs(in: space).count == all.count)
            #expect(targetManager.tabs(inGroup: group).map(\.id) == order)

            source.sidebarUndo.undo()
            #expect(Set(sourceManager.tabs(in: space).map(\.id)) == Set(all))
            #expect(sourceManager.tabs(inGroup: group).map(\.id) == order)
        }
    }

    /// Across profiles the question is asked once, for the group's open pages, and one undo works in both windows.
    @Test func aGroupAcrossProfilesAsksOnceAndUndoesInBothWindows() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Group Profile")
            let other = Library.shared.addSpace(name: "Group Elsewhere", profile: profile.id).id
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            let order = sourceManager.tabs(inGroup: group).map(\.id)
            _ = targetManager.newTab(url: URL(string: "https://example.com/existing")!, spaceID: other, select: false)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let targetList = target.sidebar.list
            let row = try #require(rows(targetList).first { $0.key.hasPrefix("tab:") }?.key)

            #expect(drag(source.sidebar.list, "group:Reading", to: above(row, in: targetList, window: try #require(target.window))))
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked once")
            try #require(sheets.first).debugConfirm()
            #expect(targetManager.tabs(inGroup: group).map(\.id) == order)

            source.sidebarUndo.undo()
            #expect(sourceManager.tabs(inGroup: group).map(\.id) == order)
            #expect(targetManager.group(group) == nil)
        }
    }

    /// A picked group and a tab move together, in list order, and one undo takes both back in either window.
    @Test func aPickedGroupAndATabMoveTogetherInOneUndo() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Picked group target").id
            let sourceManager = TabManager(spaceID: space)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            let extra = try #require(sourceManager.newTab(url: URL(string: "https://example.com/four")!,
                                                          spaceID: space, select: false))
            sourceManager.move(extra, to: sourceManager.tabs(in: space).count)
            #expect(extra.groupID == nil)
            _ = targetManager.newTab(url: URL(string: "https://example.com/existing")!, spaceID: other, select: false)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let sourceList = source.sidebar.list
            let targetList = target.sidebar.list
            sourceList.mark(pages: [extra], groups: [group])
            #expect(sourceList.marked.count == 2, "marked=\(sourceList.marked)")

            let targetRow = try #require(rows(targetList).first { $0.key.hasPrefix("tab:") }?.key)
            #expect(drag(sourceList, "group:Reading", to: above(targetRow, in: targetList, window: try #require(target.window))))
            #expect(targetManager.group(group)?.name == "Reading")
            #expect(targetManager.tab(with: extra.id) != nil)

            source.sidebarUndo.undo()
            #expect(sourceManager.tabs(inGroup: group).count == 2)
            #expect(sourceManager.tab(with: extra.id) != nil)
            #expect(targetManager.group(group) == nil)
            #expect(targetManager.tab(with: extra.id) == nil)
        }
    }

    /// A private window neither takes a group nor gives one.
    @Test func aPrivateWindowNeitherTakesNorGivesAGroup() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let sourceManager = TabManager(spaceID: space)
            let privateTarget = TabManager(spaceID: space, isPrivate: true)
            let privateSource = TabManager(spaceID: space, isPrivate: true)
            let publicTarget = TabManager(spaceID: space)
            defer {
                sourceManager.invalidate(); privateTarget.invalidate()
                privateSource.invalidate(); publicTarget.invalidate()
            }
            let group = try #require(makeGroup(sourceManager, in: space, name: "Reading"))
            _ = privateSource.newTab(url: URL(string: "https://example.com/private")!, spaceID: space, select: false)
            let privateGroup = try #require(privateSource.makeGroup(with: privateSource.tabs(in: space), name: "Private"))
            _ = publicTarget.newTab(url: URL(string: "https://example.com/public")!, spaceID: space, select: false)
            let source = window(sourceManager, x: 0)
            let target = window(publicTarget, x: 950)
            let privateWindow = window(privateTarget, x: 1900)
            let privateSourceWindow = window(privateSource, x: 2850)
            defer {
                source.window?.close(); target.window?.close()
                privateWindow.window?.close(); privateSourceWindow.window?.close()
            }
            let drop = SidebarDrop(section: .tabs, index: 0, folder: nil,
                                   place: .gap(above: nil, below: nil, depth: 0))
            #expect(privateWindow.takeGroup(group, from: source, to: drop, at: .zero) == nil)
            #expect(target.takeGroup(privateGroup, from: privateSourceWindow, to: drop, at: .zero) == nil)
            #expect(privateTarget.group(group) == nil)
            #expect(publicTarget.group(privateGroup) == nil)
        }
    }

    /// Inside one window a group still moves among the tabs and pins as one folder, undoably, as before.
    @Test func aGroupDragInsideOneWindowStillReordersAndPinsAsBefore() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeGroup(manager, in: space, name: "Reading"))
            let original = manager.tabs(in: space).map(\.id)
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }

            controller.listMoveGroup(group, to: 0, in: space)
            #expect(manager.tabs(in: space).first?.groupID == group)
            controller.sidebarUndo.undo()
            #expect(manager.tabs(in: space).map(\.id) == original)

            controller.listPinGroup(group, at: 0, in: space, folder: nil)
            let folder = try #require(Library.shared.folders(in: space).first { $0.groupID == group })
            #expect(folder.name == "Reading")
            #expect(manager.tabs(inGroup: group).isEmpty)
            controller.sidebarUndo.undo()
            #expect(manager.tabs(inGroup: group).count == 2)

            // A picked group with a tab: one folder and one pin, one undo.
            let extra = try #require(manager.newTab(url: URL(string: "https://example.com/four")!,
                                                    spaceID: space, select: false))
            manager.move(extra, to: manager.tabs(in: space).count)
            let drop = SidebarDrop(section: .bookmarks, index: 0, folder: nil,
                                   place: .gap(above: nil, below: nil, depth: 0))
            let before = manager.tabs(in: space).map(\.id)
            controller.listMovePicked([.tabGroup(group), .tab(extra.id)], around: .tabGroup(group),
                                      to: drop, in: space)
            #expect(Library.shared.folders(in: space).contains { $0.groupID == group })
            #expect(extra.bookmarkID.flatMap(Library.shared.bookmark) != nil)
            controller.sidebarUndo.undo()
            #expect(manager.tabs(inGroup: group).count == 2)
            #expect(manager.tabs(in: space).map(\.id) == before)
        }
    }

    /// A regular tab from another profile asks before it leaves its window to pin in this one.
    @Test func aTabPinnedAcrossProfilesAsksBeforeItMoves() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Pin Tab Profile")
            let other = Library.shared.addSpace(name: "Pin Tab Elsewhere", profile: profile.id).id
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: personal)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let tab = try #require(sourceManager.newTab(url: URL(string: "https://example.com/pin-ask")!,
                                                        spaceID: other, select: false))
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let drop = SidebarDrop(section: .bookmarks, index: 0, folder: nil,
                                   place: .gap(above: nil, below: nil, depth: 0))
            _ = target.listPinTabToWindow([tab], from: source, at: drop)
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked")
            #expect(sourceManager.tab(with: tab.id) === tab, "the tab stays in its window until the question is answered")
            #expect(targetManager.tab(with: tab.id) == nil)
        }
    }

    /// A tab from another profile dropped on Favorites asks before it leaves its window.
    @Test func aTabFavoritedAcrossProfilesAsksBeforeItMoves() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Favorite Ask Profile")
            let other = Library.shared.addSpace(name: "Favorite Ask Elsewhere", profile: profile.id).id
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: personal)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let tab = try #require(sourceManager.newTab(url: URL(string: "https://example.com/favorite-ask")!,
                                                        spaceID: other, select: false))
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            #expect(target.listFavoriteTabInWindow(tab, controller: source))
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked")
            #expect(sourceManager.tab(with: tab.id) === tab, "the tab stays in its window until the question is answered")
            #expect(targetManager.tab(with: tab.id) == nil)
        }
    }

    /// A tab from another profile dropped on pinned tiles asks before it leaves its window.
    @Test func aTabPinnedToTilesAcrossProfilesAsksBeforeItMoves() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Tile Ask Profile")
            let other = Library.shared.addSpace(name: "Tile Ask Elsewhere", profile: profile.id).id
            let sourceManager = TabManager(spaceID: other)
            let targetManager = TabManager(spaceID: personal)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let tab = try #require(sourceManager.newTab(url: URL(string: "https://example.com/tile-ask")!,
                                                        spaceID: other, select: false))
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            target.sidebar.pinnedTiles.isDropTarget = true
            #expect(target.listPinTabInWindowToTiles(tab, from: source))
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked")
            #expect(sourceManager.tab(with: tab.id) === tab, "the tab stays in its window until the question is answered")
            #expect(targetManager.tab(with: tab.id) == nil)
        }
    }

    /// A live folder's pages, newest first, in this space.
    private func makeLiveFolder(in space: UUID, titles: [String]) throws -> (folder: BookmarkFolder, pages: [Bookmark]) {
        let folder = try #require(Library.shared.addLiveFolder(named: "Feed", source: .feed(URL(string: "https://example.com/feed")!),
                                                              limit: 25, namedByFeed: false, in: space))
        let items = titles.enumerated().map { index, title in
            LiveItem(key: "p\(index)", url: URL(string: "https://example.com/live/\(index)")!, title: title, bookmarkID: UUID())
        }
        Library.shared.setLiveItems(items, ofFolder: folder.id)
        let pages = Library.shared.allBookmarkIDs(inFolder: folder.id).compactMap { Library.shared.bookmark($0) }
        return (folder, pages)
    }

    /// The live folder's page titles, newest first.
    private func liveTitles(_ folder: UUID) -> [String] {
        Library.shared.allBookmarkIDs(inFolder: folder).compactMap { Library.shared.bookmark($0)?.title }
    }

    /// Draws the spaces and the list, for the window on `space`.
    private func show(_ controller: BrowserWindowController) {
        controller.sidebar.reloadSpaces(current: controller.tabManager.currentSpaceID)
        controller.sidebar.list.reload(animated: false)
        controller.sidebar.layoutSubtreeIfNeeded()
    }

    /// Picks up a row and switches the window to `space` by its dot, as the spring does. The caller moves the finger
    /// to the drop point and lets go.
    private func pickUpAndSwitch(_ title: String, to space: UUID,
                                 in controller: BrowserWindowController) throws -> TouchCarry {
        let dot = try #require(controller.sidebar.dot(for: space))
        let point = dot.convert(NSPoint(x: dot.bounds.midX, y: dot.bounds.midY), to: nil)
        let finger = TouchCarry()
        TouchCarry.starting = finger
        #expect(controller.sidebar.list.debugBeginDrag(title))
        finger.move(to: point)
        controller.listSwitchSpaceDuringDrag(space)
        #expect(controller.tabManager.currentSpaceID == space, "the dot switches before the release")
        show(controller)
        controller.sidebar.list.refreshDuringDrag()
        return finger
    }

    /// Moves a finger to a screen point: the finger's moves are in window points.
    private func move(_ finger: TouchCarry, to screen: NSPoint, in window: NSWindow) {
        finger.move(to: window.convertPoint(fromScreen: screen))
    }

    /// Drags a row to a screen point, moving the finger in the window's own points.
    private func dragScreen(_ list: SidebarListView, _ row: String, to screen: NSPoint) -> Bool {
        guard let window = list.window else { return false }
        let finger = TouchCarry()
        TouchCarry.starting = finger
        guard list.debugBeginDrag(row) else { return false }
        let point = window.convertPoint(fromScreen: screen)
        finger.move(to: point)
        finger.release(at: point)
        return true
    }

    /// One undo takes the whole drop back: the group's members and open state as they were, the space's tab list as
    /// it was, and the live feed as it was.
    private func expectOneUndoRestores(_ controller: BrowserWindowController, _ manager: TabManager,
                                       group: UUID, groupBefore: [String], tabsBefore: [UUID],
                                       open: Bool, feed: UUID, feedBefore: [UUID]) {
        controller.sidebarUndo.undo()
        #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore,
                "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
        #expect(manager.tabs(in: manager.currentSpaceID).map(\.id) == tabsBefore)
        #expect(manager.group(group)?.isOpen == open)
        #expect(Library.shared.allBookmarkIDs(inFolder: feed) == feedBefore)
    }

    /// A live folder page dropped on an open group's row middle becomes its last tab, and the group stays open.
    @Test func aLivePageDroppedOnAnOpenGroupsMiddleLandsInside() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeTitledGroup(manager, in: space, name: "Reading"))
            manager.setGroupOpen(group, true)
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: space).map(\.id)
            let live = try makeLiveFolder(in: space, titles: ["L1", "L2"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let page = live.pages[0]

            #expect(drag(list, "pin:\(page.title)", to: middle("group:Reading", in: list, window: try #require(controller.window))))
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + [page.title],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(manager.group(group)?.isOpen == true)
            #expect(manager.tabs(in: space).map(\.displayTitle) == ["One", "Two", page.title, "Three"])

            expectOneUndoRestores(controller, manager, group: group, groupBefore: groupBefore, tabsBefore: tabsBefore,
                                  open: true, feed: live.folder.id, feedBefore: feedBefore)
        }
    }

    /// A live folder page dropped on a closed group's row middle joins it and the group stays closed.
    @Test func aLivePageDroppedOnAClosedGroupsMiddleLandsInside() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeTitledGroup(manager, in: space, name: "Reading"))
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: space).map(\.id)
            let live = try makeLiveFolder(in: space, titles: ["L1", "L2"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let page = live.pages[0]

            #expect(drag(list, "pin:\(page.title)", to: middle("group:Reading", in: list, window: try #require(controller.window))))
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + [page.title],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(manager.group(group)?.isOpen == false, "the closed group stays closed")
            #expect(manager.tabs(in: space).map(\.displayTitle) == ["One", "Two", page.title, "Three"])

            expectOneUndoRestores(controller, manager, group: group, groupBefore: groupBefore, tabsBefore: tabsBefore,
                                  open: false, feed: live.folder.id, feedBefore: feedBefore)
        }
    }

    /// A live page carried to a group's row middle in its own window lights the group, as another window's does.
    @Test func aLivePageOverAGroupsMiddleLightsTheGroupInTheSameWindow() async throws {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        let space = Library.shared.spaces[0].id
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let group = try #require(makeTitledGroup(manager, in: space, name: "Reading"))
        manager.setGroupOpen(group, true)
        let live = try makeLiveFolder(in: space, titles: ["L1", "L2"])
        let controller = window(manager, x: 0)
        defer { controller.window?.close() }
        let list = controller.sidebar.list
        let win = try #require(controller.window)
        list.reload(animated: false)
        list.layoutSubtreeIfNeeded()
        let page = live.pages[0]
        let groupFrame = try #require(rows(list)["group:Reading"])
        let point = win.convertPoint(toScreen: list.convert(NSPoint(x: groupFrame.midX, y: groupFrame.midY), to: nil))

        let finger = TouchCarry()
        TouchCarry.starting = finger
        defer { finger.cancel() }
        #expect(list.debugBeginDrag("pin:\(page.title)"))
        // The test holds still to let the row light; no edge autoscroll may move the rows under it meanwhile.
        finger.autoscrolls = nil
        finger.move(to: point)
        try await Task.sleep(for: .milliseconds(200))
        let groupRow = try #require(list.groupRow(group) as? FolderRowView)
        #expect(groupRow.isDropTarget, "the group row lights as the drop target")
        // The landing itself is the other same-window group tests'; here the row lighting is the point.
        finger.cancel()
    }

    /// Any pinned page dropped on a group's row middle becomes its last tab.
    @Test func aPinnedPageDroppedOnAGroupsMiddleLandsInside() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeTitledGroup(manager, in: space, name: "Reading"))
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: space).map(\.id)
            let page = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin")!,
                                                              title: "Pin", to: space))
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()

            #expect(drag(list, "pin:Pin", to: middle("group:Reading", in: list, window: try #require(controller.window))))
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + ["Pin"],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(manager.group(group)?.isOpen == false)

            controller.sidebarUndo.undo()
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore)
            #expect(manager.tabs(in: space).map(\.id) == tabsBefore)
            #expect(manager.group(group)?.isOpen == false)
            #expect(Library.shared.bookmark(page.id) != nil, "the page is pinned again")
            #expect(Library.shared.spaceID(ofBookmark: page.id) == space)
        }
    }

    /// A live folder page carried from another window onto a group's row middle lands inside it.
    @Test func aLivePageFromAnotherWindowLandsInsideTheGroup() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Live page window target").id
            let sourceManager = TabManager(spaceID: personal)
            let targetManager = TabManager(spaceID: other)
            defer { sourceManager.invalidate(); targetManager.invalidate() }
            let live = try makeLiveFolder(in: personal, titles: ["L1", "L2"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let group = try #require(makeTitledGroup(targetManager, in: other, name: "Reading"))
            let groupBefore = targetManager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = targetManager.tabs(in: other).map(\.id)
            let source = window(sourceManager, x: 0)
            let target = window(targetManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let page = live.pages[0]

            #expect(drag(source.sidebar.list, "pin:\(page.title)",
                         to: middle("group:Reading", in: target.sidebar.list, window: try #require(target.window))))
            #expect(targetManager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + [page.title],
                    "actual \(targetManager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(targetManager.group(group)?.isOpen == false)
            #expect(sourceManager.tabs(in: personal).isEmpty, "the page never was a tab in its own window")

            target.sidebarUndo.undo()
            #expect(targetManager.tabs(inGroup: group).map(\.displayTitle) == groupBefore)
            #expect(targetManager.tabs(in: other).map(\.id) == tabsBefore)
            #expect(targetManager.group(group)?.isOpen == false)
            #expect(Library.shared.allBookmarkIDs(inFolder: live.folder.id) == feedBefore)
        }
    }

    /// One undo after the page lands in the group puts it back in the feed and leaves the group as it was.
    @Test func undoAfterALivePageLandsInAGroupRestoresTheFeedAndTheGroup() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeTitledGroup(manager, in: space, name: "Reading"))
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: space).map(\.id)
            let live = try makeLiveFolder(in: space, titles: ["L1", "L2", "L3"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let page = live.pages[1]
            // The page is open, so the open copy is the one that comes down into the group.
            manager.openBookmark(page)
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()

            #expect(drag(list, "pin:\(page.title)", to: middle("group:Reading", in: list, window: try #require(controller.window))))
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + [page.title])
            #expect(manager.group(group)?.isOpen == false)
            #expect(liveTitles(live.folder.id) == ["L1", "L2", "L3"], "the feed keeps its copy")

            expectOneUndoRestores(controller, manager, group: group, groupBefore: groupBefore, tabsBefore: tabsBefore,
                                  open: false, feed: live.folder.id, feedBefore: feedBefore)
            #expect(Library.shared.bookmark(page.id) != nil, "the undo puts the same page back in the feed")
        }
    }

    /// A live page let go just below a closed group stays outside it, as a regular tab after the group.
    @Test func aLivePageDroppedBelowTheGroupStaysOutside() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeTitledGroup(manager, in: space, name: "Reading"))
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: space).map(\.id)
            let live = try makeLiveFolder(in: space, titles: ["L1", "L2"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let page = live.pages[0]
            let window = try #require(controller.window)
            let frame = try #require(rows(list)["group:Reading"])
            // Just below the closed group's row, at its left edge: the gap after the group, not set in.
            let point = window.convertPoint(toScreen: NSPoint(x: frame.minX + 4,
                                                             y: window.frame.height - (frame.maxY + 3)))

            #expect(drag(list, "pin:\(page.title)", to: point))
            let landed = try #require(manager.tabs(in: space).first { $0.displayTitle == page.title })
            #expect(landed.groupID == nil, "the page stays outside the group")
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore)
            #expect(manager.group(group)?.isOpen == false)
            #expect(manager.tabs(in: space).map(\.displayTitle) == ["One", "Two", page.title, "Three"])

            expectOneUndoRestores(controller, manager, group: group, groupBefore: groupBefore, tabsBefore: tabsBefore,
                                  open: false, feed: live.folder.id, feedBefore: feedBefore)
        }
    }

    /// A plain tab on a group's row middle still joins the group as its last tab.
    @Test func aPlainTabOnAGroupsMiddleStillLandsInside() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeTitledGroup(manager, in: space, name: "Reading"))
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: space).map(\.id)
            let extra = try #require(manager.newTab(url: URL(string: "https://example.com/four")!,
                                                   spaceID: space, select: false))
            manager.move(extra, to: manager.tabs(in: space).count)
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()

            #expect(drag(list, "tab:\(extra.displayTitle)", to: middle("group:Reading", in: list, window: try #require(controller.window))))
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + [extra.displayTitle],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(manager.group(group)?.isOpen == false)

            controller.sidebarUndo.undo()
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore)
            #expect(manager.tabs(in: space).map(\.id) == tabsBefore + [extra.id])
            #expect(manager.group(group)?.isOpen == false)
        }
    }

    /// A live page on a group's insertion line, set in to the group's step, still lands inside as its last tab.
    @Test func aLivePageOnAGroupsInsertionLineStillLandsInside() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let manager = TabManager(spaceID: space)
            defer { manager.invalidate() }
            let group = try #require(makeTitledGroup(manager, in: space, name: "Reading"))
            manager.setGroupOpen(group, true)
            let groupBefore = manager.tabs(inGroup: group).map(\.displayTitle)
            let tabsBefore = manager.tabs(in: space).map(\.id)
            let live = try makeLiveFolder(in: space, titles: ["L1", "L2"])
            let feedBefore = Library.shared.allBookmarkIDs(inFolder: live.folder.id)
            let controller = window(manager, x: 0)
            defer { controller.window?.close() }
            let list = controller.sidebar.list
            list.reload(animated: false)
            list.layoutSubtreeIfNeeded()
            let page = live.pages[0]
            // Below the group's last shown tab, moved one step in from where the page was picked up: the short line
            // at the group's tab level. The page is picked up at its row's middle, so the pointer carries that start.
            let frames = rows(list)
            let pin = try #require(frames["pin:\(page.title)"])
            let last = try #require(frames["tab:Two"])
            let point = try #require(controller.window).convertPoint(
                toScreen: NSPoint(x: pin.midX + SidebarListView.indent(depth: 1) + 2,
                                  y: try #require(controller.window).frame.height - (last.maxY + 2)))

            #expect(drag(list, "pin:\(page.title)", to: point))
            #expect(manager.tabs(inGroup: group).map(\.displayTitle) == groupBefore + [page.title],
                    "actual \(manager.tabs(inGroup: group).map(\.displayTitle))")
            #expect(manager.group(group)?.isOpen == true)

            expectOneUndoRestores(controller, manager, group: group, groupBefore: groupBefore, tabsBefore: tabsBefore,
                                  open: true, feed: live.folder.id, feedBefore: feedBefore)
        }
    }

    /// The same group shape in two spaces takes a live page the same way.
    @Test func aGroupMiddleDropWorksTheSameInEverySpace() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Same shape other").id
            let personalManager = TabManager(spaceID: personal)
            let otherManager = TabManager(spaceID: other)
            defer { personalManager.invalidate(); otherManager.invalidate() }
            let personalGroup = try #require(makeTitledGroup(personalManager, in: personal, name: "Reading"))
            personalManager.setGroupOpen(personalGroup, true)
            let otherGroup = try #require(makeTitledGroup(otherManager, in: other, name: "Reading"))
            otherManager.setGroupOpen(otherGroup, true)
            let personalLive = try makeLiveFolder(in: personal, titles: ["L1", "L2"])
            let otherLive = try makeLiveFolder(in: other, titles: ["L1", "L2"])
            let personalBefore = personalManager.tabs(in: personal).map(\.id)
            let otherBefore = otherManager.tabs(in: other).map(\.id)
            let personalFeed = Library.shared.allBookmarkIDs(inFolder: personalLive.folder.id)
            let otherFeed = Library.shared.allBookmarkIDs(inFolder: otherLive.folder.id)
            let personalWindow = window(personalManager, x: 0)
            let otherWindow = window(otherManager, x: 950)
            defer { personalWindow.window?.close(); otherWindow.window?.close() }

            #expect(dragScreen(personalWindow.sidebar.list, "pin:L1",
                               to: middle("group:Reading", in: personalWindow.sidebar.list,
                                          window: try #require(personalWindow.window))))
            let personalInside = personalManager.tabs(inGroup: personalGroup).map(\.displayTitle)
            let personalTabs = personalManager.tabs(in: personal).map(\.displayTitle)
            #expect(personalInside == ["One", "Two", "L1"], "actual \(personalInside)")
            #expect(personalManager.group(personalGroup)?.isOpen == true)
            #expect(personalTabs == ["One", "Two", "L1", "Three"])
            expectOneUndoRestores(personalWindow, personalManager, group: personalGroup,
                                  groupBefore: ["One", "Two"], tabsBefore: personalBefore, open: true,
                                  feed: personalLive.folder.id, feedBefore: personalFeed)

            #expect(dragScreen(otherWindow.sidebar.list, "pin:L1",
                               to: middle("group:Reading", in: otherWindow.sidebar.list,
                                          window: try #require(otherWindow.window))))
            let otherInside = otherManager.tabs(inGroup: otherGroup).map(\.displayTitle)
            let otherTabs = otherManager.tabs(in: other).map(\.displayTitle)
            #expect(otherInside == personalInside, "Personal \(personalInside) vs Other \(otherInside)")
            #expect(otherManager.group(otherGroup)?.isOpen == true)
            #expect(otherTabs == personalTabs, "Personal \(personalTabs) vs Other \(otherTabs)")
            expectOneUndoRestores(otherWindow, otherManager, group: otherGroup,
                                  groupBefore: ["One", "Two"], tabsBefore: otherBefore, open: true,
                                  feed: otherLive.folder.id, feedBefore: otherFeed)
        }
    }

    /// A live page crosses from Personal to Other and back to Personal by the dot, and lands inside in both directions.
    @Test func aLivePageDroppedOnAGroupsMiddleWorksInPersonalAndOther() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let other = Library.shared.addSpace(name: "Live page other").id
            // Personal page into Other's group.
            let toOtherManager = TabManager(spaceID: personal)
            defer { toOtherManager.invalidate() }
            let otherGroup = try #require(makeTitledGroup(toOtherManager, in: other, name: "Reading"))
            let otherBefore = toOtherManager.tabs(in: other).map(\.id)
            let toOtherLive = try makeLiveFolder(in: personal, titles: ["L1", "L2"])
            let toOtherFeed = Library.shared.allBookmarkIDs(inFolder: toOtherLive.folder.id)
            let toOtherWindow = window(toOtherManager, x: 0)
            defer { toOtherWindow.window?.close() }
            show(toOtherWindow)
            var finger = try pickUpAndSwitch("pin:L1", to: other, in: toOtherWindow)
            var point = middle("group:Reading", in: toOtherWindow.sidebar.list, window: try #require(toOtherWindow.window))
            var win = try #require(toOtherWindow.window)
            move(finger, to: point, in: win)
            finger.release(at: win.convertPoint(fromScreen: point))
            let otherInside = toOtherManager.tabs(inGroup: otherGroup).map(\.displayTitle)
            #expect(otherInside == ["One", "Two", "L1"], "actual \(otherInside)")
            #expect(toOtherManager.group(otherGroup)?.isOpen == false)
            expectOneUndoRestores(toOtherWindow, toOtherManager, group: otherGroup,
                                  groupBefore: ["One", "Two"], tabsBefore: otherBefore, open: false,
                                  feed: toOtherLive.folder.id, feedBefore: toOtherFeed)

            // Other's page into Personal's group.
            let toPersonalManager = TabManager(spaceID: other)
            defer { toPersonalManager.invalidate() }
            let personalGroup = try #require(makeTitledGroup(toPersonalManager, in: personal, name: "Reading"))
            let personalBefore = toPersonalManager.tabs(in: personal).map(\.id)
            let toPersonalLive = try makeLiveFolder(in: other, titles: ["L1", "L2"])
            let toPersonalFeed = Library.shared.allBookmarkIDs(inFolder: toPersonalLive.folder.id)
            let toPersonalWindow = window(toPersonalManager, x: 950)
            defer { toPersonalWindow.window?.close() }
            show(toPersonalWindow)
            finger = try pickUpAndSwitch("pin:L1", to: personal, in: toPersonalWindow)
            point = middle("group:Reading", in: toPersonalWindow.sidebar.list, window: try #require(toPersonalWindow.window))
            win = try #require(toPersonalWindow.window)
            move(finger, to: point, in: win)
            finger.release(at: win.convertPoint(fromScreen: point))
            let personalInside = toPersonalManager.tabs(inGroup: personalGroup).map(\.displayTitle)
            #expect(personalInside == otherInside, "Personal \(personalInside) vs Other \(otherInside)")
            #expect(toPersonalManager.group(personalGroup)?.isOpen == false)
            expectOneUndoRestores(toPersonalWindow, toPersonalManager, group: personalGroup,
                                  groupBefore: ["One", "Two"], tabsBefore: personalBefore, open: false,
                                  feed: toPersonalLive.folder.id, feedBefore: toPersonalFeed)
        }
    }

    /// A private window refuses a live page carried into its group.
    @Test func aPrivateWindowRefusesALivePageIntoAGroup() throws {
        try withLibrary {
            let space = Library.shared.spaces[0].id
            let sourceManager = TabManager(spaceID: space)
            let privateManager = TabManager(spaceID: space, isPrivate: true)
            defer { sourceManager.invalidate(); privateManager.invalidate() }
            let live = try makeLiveFolder(in: space, titles: ["L1", "L2"])
            let group = try #require(makeTitledGroup(privateManager, in: space, name: "Reading"))
            let groupBefore = privateManager.tabs(inGroup: group).map(\.displayTitle)
            let source = window(sourceManager, x: 0)
            let target = window(privateManager, x: 950)
            defer { source.window?.close(); target.window?.close() }
            let page = live.pages[0]

            _ = drag(source.sidebar.list, "pin:\(page.title)",
                     to: middle("group:Reading", in: target.sidebar.list, window: try #require(target.window)))
            #expect(privateManager.tabs(inGroup: group).map(\.displayTitle) == groupBefore)
            #expect(privateManager.group(group)?.isOpen == false)
            #expect(Library.shared.bookmark(page.id) != nil, "the page stays in the feed")
        }
    }

    /// A pinned page from another profile dropped on Favorites asks before it leaves its space.
    @Test func aPinnedPageFavoritedAcrossProfilesAsksBeforeItMoves() throws {
        try withLibrary {
            let personal = Library.shared.spaces[0].id
            let profile = Library.shared.addProfile(name: "Pin Favorite Ask Profile")
            let other = Library.shared.addSpace(name: "Pin Favorite Ask Elsewhere", profile: profile.id).id
            let page = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/pin-favorite-ask")!,
                                                                title: "Pin Favorite Ask", to: other))
            let targetManager = TabManager(spaceID: personal)
            defer { targetManager.invalidate() }
            let target = window(targetManager, x: 950)
            defer { target.window?.close() }
            target.sidebar.favorites.isDropTarget = true
            #expect(target.listDropOnFavorites([.bookmark(page.id)], dragged: .bookmark(page.id)))
            let sheets = target.root.overlay.subviews.compactMap { $0 as? ConfirmSheet }
            #expect(sheets.count == 1, "the profile question is asked")
            #expect(Library.shared.spaceID(ofBookmark: page.id) == other, "the pin stays in its space until the question is answered")
            #expect(!Library.shared.isFavorite(page.id))
        }
    }
}
