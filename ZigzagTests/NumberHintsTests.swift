import AppKit
import Testing
@testable import Zigzag

/// ⌘1–⌘9 and the numbers holding ⌘ shows on the favorites: every favorite's place, and only ⌘ held alone a moment
/// shows them.
@MainActor
struct NumberHintsTests {
    private var space: UUID { Library.shared.spaces[0].id }

    /// Runs `body` against a fresh library, putting the saved one back afterwards.
    private func withLibrary(_ body: () throws -> Void) rethrows {
        let before = Library.shared.snapshot
        defer { Library.shared.restore(before) }
        try body()
    }

    private func addFavorites(_ count: Int, in profile: UUID) -> [Bookmark] {
        (1...count).map { n in
            Library.shared.addFavorite(url: URL(string: "https://example.com/favorite-\(n)")!, title: "Favorite \(n)", in: profile)
        }
    }

    /// A window over its own tabs, closed afterwards.
    private func inWindow(_ body: (BrowserWindowController) throws -> Void) throws {
        let manager = TabManager(spaceID: space)
        defer { manager.invalidate() }
        let controller = BrowserWindowController(tabManager: manager, frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        defer { controller.window?.close() }
        try body(controller)
    }

    /// With the numbers up, their own keys keep them up while the modifier is held; any other key hides them.
    @Test func theNumbersOwnKeysKeepThemShown() {
        let one: UInt16 = 18, five: UInt16 = 23, zero: UInt16 = 29, t: UInt16 = 17
        #expect(NumberHints.keepsShown(keyCode: one, flags: .command, tabsShown: true, spacesShown: false))
        #expect(NumberHints.keepsShown(keyCode: five, flags: .control, tabsShown: false, spacesShown: true))
        // 0 continues a favorite's number; the spaces have no zeroth.
        #expect(NumberHints.keepsShown(keyCode: zero, flags: .command, tabsShown: true, spacesShown: false))
        #expect(!NumberHints.keepsShown(keyCode: zero, flags: .control, tabsShown: false, spacesShown: true))
        // Another key, another modifier with it, or numbers not up yet: they go.
        #expect(!NumberHints.keepsShown(keyCode: t, flags: .command, tabsShown: true, spacesShown: false))
        #expect(!NumberHints.keepsShown(keyCode: one, flags: [.command, .shift], tabsShown: true, spacesShown: false))
        #expect(!NumberHints.keepsShown(keyCode: one, flags: .command, tabsShown: false, spacesShown: false))
        #expect(!NumberHints.keepsShown(keyCode: one, flags: .control, tabsShown: true, spacesShown: false))
    }

    @Test func labelsShowEveryFavoritePlace() {
        #expect(TabNumbers.labels(count: 0).isEmpty)
        #expect(TabNumbers.labels(count: 3).compactMap { $0 } == [1, 2, 3])
        #expect(TabNumbers.labels(count: 9).compactMap { $0 } == Array(1...9))
        #expect(TabNumbers.labels(count: 12).compactMap { $0 } == Array(1...12))
    }

    @Test func aThirteenthFavoriteShowsThirteen() {
        let labels = TabNumbers.labels(count: 13)
        #expect(labels.count == 13)
        #expect(labels[12] == 13)
        #expect(labels.compactMap { $0 } == Array(1...13))
    }

    @Test func aHundredthFavoriteShowsOneHundred() {
        let labels = TabNumbers.labels(count: 100)
        #expect(labels.count == 100)
        #expect(labels[9] == 10)
        #expect(labels[99] == 100)
        #expect(labels.compactMap { $0 } == Array(1...100))
    }

    @Test func indexesGoToTheirOwnPlace() {
        #expect(TabNumbers.index(for: 8, count: 12) == 7)
        #expect(TabNumbers.index(for: 9, count: 12) == 8)
        #expect(TabNumbers.index(for: 1, count: 12) == 0)
    }

    @Test func aNumberPastTheLastFavoriteDoesNothing() {
        #expect(TabNumbers.index(for: 1, count: 0) == nil)
        #expect(TabNumbers.index(for: 4, count: 3) == nil)
        #expect(TabNumbers.index(for: 9, count: 3) == nil)
        #expect(TabNumbers.index(for: 13, count: 12) == nil)
        #expect(TabNumbers.index(for: 0, count: 3) == nil)
    }

    @Test func tenToTwelveNeedThatManyFavorites() {
        #expect(TabNumbers.index(for: 10, count: 9) == nil)
        #expect(TabNumbers.index(for: 10, count: 12) == 9)
        #expect(TabNumbers.index(for: 11, count: 12) == 10)
        #expect(TabNumbers.index(for: 12, count: 12) == 11)
        #expect(TabNumbers.index(for: 12, count: 11) == nil)
    }

    @Test func oneThenZeroSelectsTen() {
        var entry = NumberEntry()
        #expect(entry.press(1, count: 12, at: 0) == .pending)
        #expect(entry.press(0, count: 12, at: 0.1) == .selected(10))
        #expect(!entry.isPending)
    }

    @Test func oneThenOneSelectsEleven() {
        var entry = NumberEntry()
        #expect(entry.press(1, count: 12, at: 0) == .pending)
        #expect(entry.press(1, count: 12, at: 0.1) == .selected(11))
    }

    @Test func oneThenTwoSelectsTwelve() {
        var entry = NumberEntry()
        #expect(entry.press(1, count: 12, at: 0) == .pending)
        #expect(entry.press(2, count: 12, at: 0.1) == .selected(12))
    }

    @Test func oneThenThreeSelectsThirteen() {
        var entry = NumberEntry()
        #expect(entry.press(1, count: 13, at: 0) == .pending)
        #expect(entry.press(3, count: 13, at: 0.1) == .selected(13))
    }

    @Test func twoThenFiveSelectsTwentyFive() {
        var entry = NumberEntry()
        #expect(entry.press(2, count: 25, at: 0) == .pending)
        #expect(entry.press(5, count: 25, at: 0.1) == .selected(25))
    }

    @Test func oneThenZeroThenFiveSelectsOneHundredAndFive() {
        var entry = NumberEntry()
        #expect(entry.press(1, count: 105, at: 0) == .pending)
        #expect(entry.press(0, count: 105, at: 0.1) == .pending)
        #expect(entry.press(5, count: 105, at: 0.2) == .selected(105))
    }

    @Test func aDigitResolvesAtOnceWhenNoLongerNumberFits() {
        var nine = NumberEntry()
        #expect(nine.press(9, count: 12, at: 0) == .selected(9))
        var three = NumberEntry()
        #expect(three.press(3, count: 3, at: 0) == .selected(3))
        var zero = NumberEntry()
        #expect(zero.press(0, count: 12, at: 0) == .none)
        #expect(!zero.isPending)
    }

    @Test func oneWaitsWhenTenOrMoreFavoritesFit() {
        var ten = NumberEntry()
        #expect(ten.press(1, count: 10, at: 0) == .pending)
        #expect(ten.dueAt == 0 + NumberEntry.wait)
        var twelve = NumberEntry()
        #expect(twelve.press(1, count: 12, at: 0) == .pending)
    }

    @Test func oneAloneSelectsOneAfterTheWait() {
        var entry = NumberEntry()
        #expect(entry.press(1, count: 12, at: 0) == .pending)
        #expect(entry.resolve(at: 0.3) == nil)
        #expect(entry.resolve(at: 0.35) == 1)
        #expect(entry.resolve(at: 0.4) == nil)
    }

    @Test func releasingCommandResolvesAPendingNumber() {
        var entry = NumberEntry()
        #expect(entry.press(1, count: 12, at: 0) == .pending)
        #expect(entry.release() == 1)
        #expect(entry.release() == nil)
        #expect(!entry.isPending)
    }

    @Test func anInvalidContinuationClearsThePendingDigits() {
        var entry = NumberEntry()
        #expect(entry.press(1, count: 12, at: 0) == .pending)
        #expect(entry.press(5, count: 12, at: 0.1) == .cleared)
        #expect(!entry.isPending)
        #expect(entry.release() == nil)
        // The next digit starts a fresh number rather than continuing the one that went.
        #expect(entry.press(2, count: 12, at: 0.2) == .selected(2))
    }

    @Test func typingQuicklyBeforeTheNumbersShowKeepsTheMenuBehavior() throws {
        let item = try #require(MainMenu.build().items.flatMap { $0.submenu?.items ?? [] }.first {
            $0.tag == 1 && $0.action == #selector(BrowserWindowController.selectTabByNumber(_:))
        })
        #expect(item.title == "Favorite 1")
        #expect(item.keyEquivalent == "1")
        // Numbers not up yet: the key is the menu's, so a quick ⌘1 still opens the first favorite.
        #expect(!NumberHints.keepsShown(keyCode: 18, flags: .command, tabsShown: false, spacesShown: false))
    }

    @Test func nineOpensTheNinthFavoriteWhenThereAreTwelve() throws {
        try withLibrary {
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = addFavorites(12, in: profile)
            try inWindow { controller in
                _ = controller.tabManager.newTab(url: URL(string: "https://example.com/plain")!, spaceID: space, select: true)
                controller.selectPlace(number: 9)
                #expect(controller.tabManager.selectedTab?.bookmarkID == favorites[8].id)
            }
        }
    }

    @Test func commandFourWithThreeFavoritesDoesNothing() throws {
        try withLibrary {
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = addFavorites(3, in: profile)
            try inWindow { controller in
                let plain = controller.tabManager.newTab(url: URL(string: "https://example.com/plain")!, spaceID: space, select: true)
                controller.selectPlace(number: 4)
                #expect(controller.tabManager.selectedTab === plain)
                for favorite in favorites { #expect(controller.tabManager.bookmarkTab(for: favorite.id) == nil) }
            }
        }
    }

    @Test func commandNineWithThreeFavoritesDoesNothing() throws {
        try withLibrary {
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = addFavorites(3, in: profile)
            try inWindow { controller in
                let plain = controller.tabManager.newTab(url: URL(string: "https://example.com/plain")!, spaceID: space, select: true)
                controller.selectPlace(number: 9)
                #expect(controller.tabManager.selectedTab === plain)
                for favorite in favorites { #expect(controller.tabManager.bookmarkTab(for: favorite.id) == nil) }
            }
        }
    }

    @Test func commandThirteenWithTwelveFavoritesDoesNothing() throws {
        try withLibrary {
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = addFavorites(12, in: profile)
            try inWindow { controller in
                let plain = controller.tabManager.newTab(url: URL(string: "https://example.com/plain")!, spaceID: space, select: true)
                controller.selectPlace(number: 13)
                #expect(controller.tabManager.selectedTab === plain)
                #expect(controller.tabManager.bookmarkTab(for: favorites[11].id) == nil)
            }
        }
    }

    @Test func commandNineDoesNotOpenTheLastTab() throws {
        try withLibrary {
            let profile = Library.shared.profileID(ofSpace: space)
            let favorites = addFavorites(3, in: profile)
            try inWindow { controller in
                let first = controller.tabManager.newTab(url: URL(string: "https://example.com/first")!, spaceID: space, select: true)
                let last = controller.tabManager.newTab(url: URL(string: "https://example.com/last")!, spaceID: space, select: false)
                controller.selectPlace(number: 9)
                #expect(controller.tabManager.selectedTab === first)
                #expect(controller.tabManager.selectedTab !== last)
                #expect(controller.tabManager.bookmarkTab(for: favorites[2].id) == nil)
            }
        }
    }

    @Test func pinnedTilesFoldersPinnedRowsAndTabsShowNoNumbers() throws {
        try withLibrary {
            let profile = Library.shared.profileID(ofSpace: space)
            let favorite = try #require(addFavorites(9, in: profile).first)
            let root = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/root")!, title: "Root", to: space))
            let nested = try #require(Library.shared.addBookmark(url: URL(string: "https://example.com/nested")!, title: "Nested", to: space))
            let folder = try #require(Library.shared.addFolder(named: "Work", with: [nested.id], in: space))
            let saved = SidebarView.pinnedTabsAsTiles
            defer { SidebarView.pinnedTabsAsTiles = saved }
            SidebarView.pinnedTabsAsTiles = true
            try inWindow { controller in
                let tab = Tab(url: URL(string: "https://example.com/tab")!, title: "Tab", spaceID: space)
                controller.tabManager.adopt([tab], in: space)
                controller.window?.orderFront(nil)
                controller.reloadPinnedTiles()
                controller.sidebar.list.reload(animated: false)
                controller.sidebar.layoutSubtreeIfNeeded()
                controller.numberHints?.show(force: true)
                let favoriteTile = try #require(controller.sidebar.favorites.tile(for: favorite.id) as? FavoriteTile)
                #expect(favoriteTile.number == 1)
                let pinnedTile = try #require(controller.sidebar.pinnedTiles.tile(for: root.id) as? FavoriteTile)
                #expect(pinnedTile.number == nil)
                let pinnedRow = try #require(controller.sidebar.list.row(forBookmark: nested.id) as? TabRowView)
                #expect(pinnedRow.number == nil)
                let tabRow = try #require(controller.sidebar.list.row(for: tab) as? TabRowView)
                #expect(tabRow.number == nil)
                let folderRow = try #require(controller.sidebar.list.folderRow(folder.id))
                #expect(!folderRow.subviews.contains { $0 is NumberHintView })
            }
        }
    }

    @Test func everyShownNumberGoesWhereItsShown() {
        for count in 0...20 {
            for (index, label) in TabNumbers.labels(count: count).enumerated() {
                guard let label else { continue }
                #expect(TabNumbers.index(for: label, count: count) == index)
            }
        }
    }

    @Test func holdingCommandAloneShowsAfterTheDelay() {
        var hold = ModifierHold(.command)
        hold.modifiersChanged(to: .command, at: 10)
        #expect(!hold.isDue(at: 10.3))
        #expect(hold.isDue(at: 10 + ModifierHold.delay))
        // Caps Lock on doesn't count as another modifier.
        var capsOn = ModifierHold(.command)
        capsOn.modifiersChanged(to: [.command, .capsLock], at: 0)
        #expect(capsOn.isDue(at: 1))
        hold.modifiersChanged(to: [], at: 10.6)
        #expect(hold.dueAt == nil)
    }

    @Test func aShortcutTypedQuicklyNeverShows() {
        var hold = ModifierHold(.command)
        hold.modifiersChanged(to: .command, at: 0)
        // ⌘T pressed while ⌘ is down: no numbers, even if ⌘ stays held after.
        hold.interrupted(holding: .command)
        #expect(hold.dueAt == nil)
        hold.modifiersChanged(to: .command, at: 0.2)
        #expect(!hold.isDue(at: 5))
        // Let go and press ⌘ again: it counts afresh.
        hold.modifiersChanged(to: [], at: 1)
        hold.modifiersChanged(to: .command, at: 2)
        #expect(hold.isDue(at: 2.5))
    }

    @Test func anotherModifierSpoilsTheHoldUntilAllAreLetGo() {
        var hold = ModifierHold(.command)
        hold.modifiersChanged(to: [.command, .shift], at: 0)
        #expect(hold.dueAt == nil)
        // ⇧ let go, ⌘ still down: still nothing.
        hold.modifiersChanged(to: .command, at: 0.1)
        #expect(!hold.isDue(at: 3))
        hold.modifiersChanged(to: [], at: 3)
        hold.modifiersChanged(to: .command, at: 4)
        #expect(hold.isDue(at: 4.5))
        // ⌥ added on top of a held ⌘ ends it too.
        hold.modifiersChanged(to: [.command, .option], at: 4.6)
        #expect(hold.dueAt == nil)
    }

    @Test func aClickWithNothingHeldLeavesTheNextPressFree() {
        var hold = ModifierHold(.command)
        hold.modifiersChanged(to: .command, at: 0)
        // The window went to the back with ⌘ down; it came back with a plain click.
        hold.interrupted(holding: .command)
        hold.interrupted(holding: [])
        hold.modifiersChanged(to: .command, at: 1)
        #expect(hold.isDue(at: 1.5))
    }

    @Test func holdingControlAloneShowsTheSpacesAfterTheDelay() {
        var hold = ModifierHold(.control)
        hold.modifiersChanged(to: .control, at: 10)
        #expect(!hold.isDue(at: 10.3))
        #expect(hold.isDue(at: 10 + ModifierHold.delay))
        #expect(hold.isAlone([.control, .capsLock]))
        #expect(!hold.isAlone([.control, .command]))
        hold.modifiersChanged(to: [], at: 10.6)
        #expect(hold.dueAt == nil)
    }

    @Test func eachHoldWaitsOnlyForItsOwnModifier() {
        var control = ModifierHold(.control), command = ModifierHold(.command)
        control.modifiersChanged(to: .command, at: 0)
        command.modifiersChanged(to: .control, at: 0)
        #expect(control.dueAt == nil)
        #expect(command.dueAt == nil)
        // ⌘ held first spoils ⌃ until both are up, even after ⌘ is let go with ⌃ still down.
        control.modifiersChanged(to: [.command, .control], at: 0.1)
        control.modifiersChanged(to: .control, at: 0.2)
        #expect(!control.isDue(at: 5))
        control.modifiersChanged(to: [], at: 5)
        control.modifiersChanged(to: .control, at: 6)
        #expect(control.isDue(at: 6.5))
        // ⌥ alone shows nothing for either.
        var underOption = ModifierHold(.control)
        underOption.modifiersChanged(to: .option, at: 0)
        #expect(underOption.dueAt == nil)
    }

    @Test func controlTabOrAControlClickNeverShowsTheSpaces() {
        var hold = ModifierHold(.control)
        hold.modifiersChanged(to: .control, at: 0)
        // ⌃Tab (the tab switcher), ⌃1, or a ⌃-click: spoiled while ⌃ stays down.
        hold.interrupted(holding: .control)
        #expect(hold.dueAt == nil)
        hold.modifiersChanged(to: .control, at: 0.2)
        #expect(!hold.isDue(at: 5))
        // ⇧ added and let go on the way back doesn't free it either.
        hold.modifiersChanged(to: [.control, .shift], at: 5)
        hold.modifiersChanged(to: .control, at: 5.1)
        #expect(!hold.isDue(at: 9))
        hold.modifiersChanged(to: [], at: 9)
        hold.modifiersChanged(to: .control, at: 10)
        #expect(hold.isDue(at: 10.5))
    }

    @Test func spaceNumbersGoToTheirOwnSpaceAndNinthIsTheNinth() {
        #expect(SpaceNumbers.index(for: 1, count: 0) == nil)
        #expect(SpaceNumbers.index(for: 1, count: 3) == 0)
        #expect(SpaceNumbers.index(for: 3, count: 3) == 2)
        // Unlike ⌘9, ⌃9 is the ninth space, and a number with no space goes nowhere.
        #expect(SpaceNumbers.index(for: 9, count: 12) == 8)
        #expect(SpaceNumbers.index(for: 9, count: 3) == nil)
        #expect(SpaceNumbers.index(for: 4, count: 3) == nil)
        #expect(SpaceNumbers.index(for: 0, count: 3) == nil)
        #expect(SpaceNumbers.index(for: 10, count: 12) == nil)
        #expect(SpaceNumbers.labels(count: 0).isEmpty)
        #expect(SpaceNumbers.labels(count: 3) == [1, 2, 3])
        #expect(SpaceNumbers.labels(count: 11) == [1, 2, 3, 4, 5, 6, 7, 8, 9, nil, nil])
        for count in 0...14 {
            for (index, label) in SpaceNumbers.labels(count: count).enumerated() {
                guard let label else { continue }
                #expect(SpaceNumbers.index(for: label, count: count) == index)
            }
        }
    }
}
