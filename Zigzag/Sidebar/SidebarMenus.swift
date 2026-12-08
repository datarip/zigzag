import AppKit

/// Right-click menus for sidebar rows and spaces, built as AppKit menus and shown as Zigzag's own (`MenuPanel`).
enum SidebarMenus {
    /// Menu items that run a closure. The handler object rides along as the item's represented object, with the
    /// item's symbol for its drawn row.
    final class Handler: NSObject, MenuItemStyle {
        let run: () -> Void
        let symbol: String?
        let isDestructive: Bool
        init(symbol: String? = nil, destructive: Bool = false, _ run: @escaping () -> Void) {
            self.symbol = symbol; self.isDestructive = destructive; self.run = run
        }
        @objc func runAction(_ sender: Any?) { run() }
    }

    /// One symbol per action, the same in every sidebar menu and matching the command bar and the + menu.
    enum Symbol {
        static let newTab = "plus", newFolder = "folder.badge.plus", newSpace = "plus.square", edit = "pencil"
        static let defaultColors = "arrow.counterclockwise", largeNames = "textformat.size"
        static let collapse = "rectangle.compress.vertical", expand = "rectangle.expand.vertical"
        static let showPins = "eye", hidePins = "eye.slash"
        static let reload = "arrow.clockwise", suspend = "moon.zzz", duplicate = "plus.square.on.square", copyLink = "link"
        static let mute = "speaker.slash", unmute = "speaker.wave.2", play = "play", pause = "pause"
        static let pin = "star", unpin = "star.slash", favorite = "heart", toTabs = "arrow.down.square", bookmark = "bookmark"
        static let group = "rectangle.stack.badge.plus", ungroup = "rectangle.stack.badge.minus"
        static let split = "rectangle.split.2x1", separateSplit = "rectangle.split.2x1.slash", leaveSplit = "rectangle.badge.minus"
        static let moveTo = "arrow.right.square", newWindow = "macwindow.badge.plus", mini = "macwindow"
        static let outOfFolder = "arrow.turn.up.left", removeFromFolder = "folder.badge.minus", openAll = "plus.rectangle.on.rectangle"
        static let back = "arrow.uturn.backward", setCurrent = "checkmark.circle", separate = "rectangle.portrait.and.arrow.right"
        // The outline face: macOS draws face.smiling filled in dark mode.
        static let changeIcon = "face.dashed", folder = "folder", showTab = "arrow.forward.square"
        static let pageTitle = "textformat"
        static let close = "xmark", closeSplit = "xmark.rectangle", closeBelow = "arrow.down.to.line", closeOthers = "xmark.circle"
        static let remove = "trash", showAsTile = "square.grid.2x2", showAsRow = "list.bullet", sort = "arrow.up.arrow.down"
    }

    /// The spaces to move something to, as a submenu's items: under their profiles' names once there's more than
    /// one profile, since moving to another profile's space is a bigger step.
    static func addSpaces(to menu: NSMenu, excluding current: UUID?, _ move: @escaping (SpaceInfo) -> Void) {
        let groups = Library.shared.spaceGroups(excluding: current)
        for group in groups {
            if Library.shared.hasManyOfYourProfiles { menu.addItem(.sectionHeader(title: group.profile.displayName)) }
            for space in group.spaces {
                let item = Item(space.name, symbol: space.icon.flatMap { IconChoice.isSymbol($0) ? $0 : nil }) { move(space) }
                if item.image == nil { item.image = space.icon.map { IconChoice.image($0, size: DropdownButton.iconSide) } ?? swatch(space.swatch) }
                menu.addItem(item)
            }
        }
    }

    static func Item(_ title: String, symbol: String? = nil, destructive: Bool = false, enabled: Bool = true, _ handler: @escaping () -> Void) -> NSMenuItem {
        let target = Handler(symbol: symbol, destructive: destructive, handler)
        let item = NSMenuItem(title: title, action: #selector(Handler.runAction(_:)), keyEquivalent: "")
        item.target = target
        item.representedObject = target
        item.isEnabled = enabled
        if let symbol { item.image = Tokens.Symbol.image(symbol) }
        return item
    }

    /// Sections in order, a separator between those that have items.
    static func menu(_ sections: [[NSMenuItem]]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for section in sections where !section.isEmpty {
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            section.forEach(menu.addItem)
        }
        return menu
    }

    static func Submenu(_ title: String, symbol: String? = nil, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        if let symbol {
            item.image = Tokens.Symbol.image(symbol)
            item.representedObject = Handler(symbol: symbol) {}
        }
        let sub = NSMenu(title: title)
        items.forEach(sub.addItem)
        item.submenu = sub
        return item
    }

    /// The menu bar's shortcut for `action`, as it is now, shown on the item.
    static func withShortcut(_ item: NSMenuItem, of action: Selector) -> NSMenuItem {
        guard let bar = Shortcuts.item(for: action), !bar.keyEquivalent.isEmpty else { return item }
        item.keyEquivalent = bar.keyEquivalent
        item.keyEquivalentModifierMask = bar.keyEquivalentModifierMask
        return item
    }

    /// The spaces to move to, as submenu items.
    static func spaceItems(excluding current: UUID?, _ move: @escaping (SpaceInfo) -> Void) -> [NSMenuItem] {
        let menu = NSMenu()
        addSpaces(to: menu, excluding: current, move)
        let items = menu.items
        menu.removeAllItems()
        return items
    }

    /// "Add to New Folder" while the space has no other folder; else "Add to Folder" with New Folder first.
    private static func folderItems(new newTitle: String, add addTitle: String, folders: [BookmarkFolder],
                                    new: @escaping () -> Void, into: @escaping (BookmarkFolder) -> Void) -> [NSMenuItem] {
        guard !folders.isEmpty else { return [Item(newTitle, symbol: Symbol.newFolder, new)] }
        let newFolder = Item(String(localized: "New Folder", comment: "Item in a space's context menu."), symbol: Symbol.newFolder, new)
        return [Submenu(addTitle, symbol: Symbol.newFolder, [newFolder, .separator()] + folders.map { folder in folderItem(folder) { into(folder) } })]
    }

    /// A folder in a list of folders, with the icon its row shows.
    private static func folderItem(_ folder: BookmarkFolder, _ handler: @escaping () -> Void) -> NSMenuItem {
        guard let icon = folder.icon else { return Item(folder.name, symbol: Symbol.folder, handler) }
        let item = Item(folder.name, handler)
        item.image = IconChoice.folder(icon, open: false, size: DropdownButton.iconSide)
        return item
    }

    static var separateSplitTitle: String {
        String(localized: "Separate Tabs", comment: "View menu item.")
    }

    static var removeFromSplitTitle: String {
        String(localized: "Remove from Split View", comment: "Item at the top of a tab's context menu in the sidebar, for one page of a split view of three or four: takes just this page out; the others stay side by side.")
    }

    static var showAsTileTitle: String {
        String(localized: "Show as Tile", comment: "Item in a pinned tab's context menu in the sidebar, and its undo action name: shows the pinned tab as a small tile under the favorites instead of a row.")
    }

    static var showAsRowTitle: String {
        String(localized: "Show as Row", comment: "Item in a pinned tile's context menu in the sidebar, and its undo action name: shows the pinned tab as a row with its name again instead of a tile.")
    }

    static var moveToTitle: String {
        String(localized: "Move To", comment: "Item in a tab's context menu in the sidebar. Opens a list: New Window, Zigzag Mini, then the spaces.")
    }

    /// For several picked rows: what makes sense for all of them at once, each item saying how many it acts on.
    /// With pinned pages and tabs picked together, each acts on the rows it makes sense for. The rows stay picked
    /// after it, wherever they now are, so the next one applies to the same set. A live folder's pages read, copy and
    /// favorite; the pin items count only the real pins, and filing or moving leaves the live pages in their feed.
    static func markedMenu(for items: [SidebarItem], controller: BrowserWindowController) -> NSMenu {
        let manager = controller.tabManager
        let rows = controller.markedTabRows(items)
        // Close and ⌘W close a picked group's tabs too, although the group row keeps them out of the pick.
        let closeTabs = controller.markedCloseTabs(items)
        let pins = controller.markedPinRows(items)
        // A live folder's pages are its feed's: they read and copy, but never unpin or file, and never move.
        let live = pins.filter { Library.shared.isLivePage($0) }
        let realPins = pins.filter { !Library.shared.isLivePage($0) }
        let movable = items.filter { item in
            if case .bookmark(let id) = item { return !Library.shared.isLivePage(id) }
            return true
        }
        let folders = controller.markedFolderRows(items)
        let picked = controller.pickedSidebarItems(with: movable)
        // Folders have no tile in the favorites grid, so the item counts only the rows it can take. A live folder's
        // page stays in it: a favorite is a copy of the page.
        let favoritesCount = items.filter(\.canBeFavorite).count
        // A private window's tabs never join the pins and favorites every window shares.
        let isPrivate = manager.isPrivate
        var reading: [NSMenuItem] = []
        let unread = live.filter { LiveFolders.shared.isUnread(bookmark: $0) }
        if !unread.isEmpty {
            reading.append(Item(String(localized: "Mark as Read", comment: "Item in the menu of a live folder's page in the sidebar: takes its dot off."),
                                symbol: "checkmark.circle") { controller.setLivePagesRead(unread, true) })
        }
        let read = live.filter { !LiveFolders.shared.isUnread(bookmark: $0) }
        if !read.isEmpty {
            reading.append(Item(String(localized: "Mark as Unread", comment: "Item in the menu of a live folder's page in the sidebar: gives it the dot of a new page again."),
                                symbol: "circle.fill") { controller.setLivePagesRead(read, false) })
        }
        var page: [NSMenuItem] = []
        let sleepers = controller.markedTabs(items).filter(manager.maySuspend)
        if !sleepers.isEmpty {
            page.append(Item(suspendTitle(sleepers.count), symbol: Symbol.suspend) { controller.suspendWithToast(sleepers) })
        }
        if !live.isEmpty {
            let links = live.compactMap(Library.shared.bookmark).map { (url: $0.url, title: $0.title) }
            page.append(Item(live.count == 1 ? String(localized: "Copy Link", comment: "Item in a pinned tab's context menu in the sidebar.")
                                             : String(localized: "Copy \(live.count) Links", comment: "Menu item for several picked live folder pages: copies their addresses without tracking parameters, each on a line of its own."),
                            symbol: Symbol.copyLink) { controller.copyLinks(links) })
        }
        var organize: [NSMenuItem] = []
        if !rows.isEmpty, !isPrivate {
            organize.append(Item(rows.count == 1 ? String(localized: "Pin Tab", comment: "Menu item for one picked tab: pins the page into Pinned, at the end of it.")
                                 : String(localized: "Pin \(rows.count) Tabs", comment: "Menu item for several picked tabs: pins them into Pinned, at the end of it."), symbol: Symbol.pin) {
                controller.pinMarked(rows)
            })
        }
        // Pinned pages are shared by every window: a private one doesn't take them away.
        if !realPins.isEmpty, !isPrivate {
            organize.append(Item(realPins.count == 1 ? String(localized: "Unpin Tab", comment: "Menu item")
                                 : String(localized: "Unpin \(realPins.count) Tabs", comment: "Menu item for several picked pinned pages"), symbol: Symbol.unpin) {
                controller.unpinMarked(realPins)
            })
        }
        if !isPrivate, favoritesCount > 0 {
            organize.append(Item(String(localized: "Add \(favoritesCount) to Favorites", comment: "Menu item for several picked sidebar rows"), symbol: Symbol.favorite) {
                controller.favoriteMarked(items)
            })
        }
        if !isPrivate, !movable.isEmpty {
            // A folder cannot go inside itself or a folder inside it, so neither is offered.
            let blocked = Set(folders + folders.flatMap { Library.shared.subfolderIDs(of: $0) })
            organize += folderItems(new: String(localized: "Add \(movable.count) to New Folder", comment: "Menu item for several picked sidebar rows"),
                                    add: String(localized: "Add \(movable.count) to Folder", comment: "Menu item for several picked sidebar rows"),
                                    folders: Library.shared.folders(in: manager.currentSpaceID).filter { !blocked.contains($0.id) },
                                    new: { controller.fileMarked(movable, in: nil) }, into: { controller.fileMarked(movable, in: $0.id) })
        }
        if !rows.isEmpty {
            // New tab group from the selection (#209), placed at the first tab.
            organize.append(Item(rows.count == 1 ? String(localized: "New Group with Tab", comment: "Item in a tab's context menu in the sidebar: puts the tab in a new group of tabs, a folder among the tabs.")
                                 : String(localized: "Group \(rows.count) Tabs", comment: "Menu item for several picked tabs: puts them in a new group of tabs, a folder among the tabs."), symbol: Symbol.group) {
                controller.groupWithUndo(rows)
            })
        }
        if !isPrivate, picked.contains(where: { item in
            switch item {
            case .bookmark, .folder: true
            default: false
            }
        }) {
            organize.append(Item(String(localized: "Move to Tabs", comment: "Menu item for picked pinned pages and cards: turns them into plain tabs of the space you're in."), symbol: Symbol.toTabs) {
                controller.movePickedSidebarSetToTabs(picked)
            })
        }
        if Library.shared.yourSpaces.count > 1, !picked.isEmpty, !(isPrivate && !realPins.isEmpty) {
            organize.append(Submenu(String(localized: "Move \(picked.count) to Space", comment: "Menu item for several picked sidebar rows"), symbol: Symbol.moveTo,
                                    spaceItems(excluding: manager.currentSpaceID) { controller.movePickedSidebarSet(picked, to: $0.id) }))
        }
        // What goes, last, as in a single row's menu.
        var close: [NSMenuItem] = []
        // One set for the whole pick: favourites, pinned tiles and rows, a split's or group's every page, and a live
        // folder's page. A split or group counts every open page.
        let unload = controller.pickedUnloadPages(controller.pickedSidebarItems(with: items))
        if !unload.isEmpty {
            close.append(Item(unloadTitle(unload.count), symbol: Symbol.close) { controller.closeManyWithUndo(unload) })
        }
        if !closeTabs.isEmpty {
            // ⌘W closes the picked rows too, so the item shows it. A picked group counts every tab it closes.
            close.append(withShortcut(Item(closeTabs.count == 1 ? String(localized: "Close Tab", comment: "Menu item")
                              : String(localized: "Close \(closeTabs.count) Tabs", comment: "Menu item for several picked tabs"), symbol: Symbol.close) {
                controller.closeManyWithUndoToast(closeTabs)
            }, of: #selector(BrowserWindowController.closeTab(_:))))
        }
        let removalCards = controller.pickedRemovalCards(in: picked)
        let deleteCards = controller.pickedDeleteCards(in: picked)
        if !removalCards.isEmpty, !isPrivate {
            close.append(Item(removalTitle(for: removalCards), symbol: Symbol.remove) { removePicked(removalCards, controller: controller) })
        }
        if !deleteCards.isEmpty {
            let title = deleteTitle(for: deleteCards, nestedTabs: controller.pickedNestedTabCount(in: deleteCards))
            close.append(Item(title, symbol: Symbol.remove, destructive: true) {
                controller.deleteCardsWithUndo(deleteCards, title: title)
            })
        }
        return menu([reading, page, organize, close])
    }

    /// "Suspend Page", or for several, how many (#342).
    static func suspendTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Suspend Page", comment: "Item in a tab's context menu in the sidebar: puts its page to sleep; it loads again when you click the tab.")
            : String(localized: "Suspend \(count) Pages", comment: "Menu item for several picked tabs: puts their pages to sleep; each loads again when you click it.")
    }

    /// "Unload Page" for one open page, or "Unload n Pages" for a picked split, group or mixed set.
    static func unloadTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Unload Page", comment: "Item in a pinned tab's context menu in the sidebar. Unloads the page; the pinned tab stays.")
            : String(localized: "Unload \(count) Pages", comment: "Menu item for several picked cards and live pages: unloads their open pages; every card and feed page stays.")
    }

    static var changeIconTitle: String {
        String(localized: "Change Icon…", comment: "Item in the context menu of a folder, a tab, a pinned tab or a favorite in the sidebar. Opens the icon choices.")
    }

    static var useSiteIconTitle: String {
        String(localized: "Use Site Icon", comment: "Button at the foot of the icon choices of a tab, a pinned tab or a favorite that has an icon you chose: puts the site's own icon back. Also the tooltip of that choice among the icons.")
    }

    static var chooseImageTitle: String {
        String(localized: "Choose Image…", comment: "Button at the foot of the icon choices of a tab, a pinned tab or a favorite in the sidebar: opens the open panel to pick an image file (SVG, PNG and others) as its icon.")
    }

    static var unpinGroupTitle: String {
        String(localized: "Unpin Group", comment: "Item in a pinned tab's context menu in the sidebar. The tab is in a pinned group; the whole group goes back to the tabs.")
    }

    /// "Remove Pinned Page", or for several, how many.
    static func removePinsTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Remove Pinned Page", comment: "Menu item: takes a pinned page out of the sidebar")
            : String(localized: "Remove \(count) Pinned Pages", comment: "Menu item: takes several picked pinned pages out of the sidebar")
    }

    /// "Remove from Favorites" for one card, or for several, how many.
    static func removeFavoritesTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Remove from Favorites", comment: "Item in a favorite's context menu.")
            : String(localized: "Remove \(count) Favorites", comment: "Menu item: takes several picked favorites out of Favorites")
    }

    /// "Remove Card" for a mixed pick's one card, or "Remove n Cards" for several.
    static func removeCardsTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Remove Card", comment: "Menu item: takes one picked card out of the sidebar.")
            : String(localized: "Remove \(count) Cards", comment: "Menu item: takes several picked favorites and pinned pages out of the sidebar in one step.")
    }

    /// The removal title for a picked set: the one kind it holds keeps its own title, a mixed pick says Remove n Cards.
    static func removalTitle(for cards: [BrowserWindowController.RemovalCard]) -> String {
        let favorites = cards.filter(\.isFavorite).count
        // A pinned split or group goes as one card, but its title counts every page the removal takes.
        let pins = cards.filter { !$0.isFavorite }.reduce(0) { total, card in
            total + (Library.shared.pinnedSplit(containing: card.id)?.ids.count
                     ?? Library.shared.pinnedGroup(containing: card.id)?.bookmarkIDs.count ?? 1)
        }
        if favorites > 0, pins > 0 { return removeCardsTitle(cards.count) }
        return favorites > 0 ? removeFavoritesTitle(favorites) : removePinsTitle(pins)
    }

    /// "Delete Favorite" for one card, or for several, how many.
    static func deleteFavoritesTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Delete Favorite", comment: "Item in a favorite's context menu: takes the card out of the sidebar without opening it as a tab.")
            : String(localized: "Delete \(count) Favorites", comment: "Menu item: takes several picked favorites out of the sidebar without opening them as tabs.")
    }

    /// "Delete Pinned Page" for one card, or for several, how many.
    static func deletePinsTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Delete Pinned Page", comment: "Item in a pinned page's context menu: takes the card out of the sidebar without opening it as a tab.")
            : String(localized: "Delete \(count) Pinned Pages", comment: "Menu item: takes several picked pinned pages out of the sidebar without opening them as tabs.")
    }

    /// "Delete Folder" for one folder, or for several, how many.
    static func deleteFoldersTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Delete Folder", comment: "Item in a folder's context menu: takes the folder and everything inside it out of the sidebar.")
            : String(localized: "Delete \(count) Folders", comment: "Menu item: takes several picked folders and everything inside them out of the sidebar.")
    }

    /// "Delete n items" for a mixed pick that includes a folder.
    static func deleteItemsTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Delete 1 item", comment: "Menu item: takes one picked card or folder out of the sidebar.")
            : String(localized: "Delete \(count) items", comment: "Menu item: takes several picked favorites, pinned pages and folders out of the sidebar in one step.")
    }

    /// "Delete Live Folder" for one live folder, or for several, how many.
    static func deleteLiveFoldersTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Delete Live Folder", comment: "Item in a live folder's context menu: the folder and its pages go.")
            : String(localized: "Delete \(count) Live Folders", comment: "Menu item: takes several picked live folders and their pages out of the sidebar.")
    }

    /// "Delete Tab" for one regular tab or tab group row, or for several, how many.
    static func deleteTabsTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Delete Tab", comment: "Item in a tab's context menu in the sidebar: closes the tab as Close Tab does, with one undo.")
            : String(localized: "Delete \(count) Tabs", comment: "Menu item: closes several picked tabs and tab groups as Close Tab does, with one undo.")
    }

    /// "Delete Card" for a mixed pick's one card, or "Delete n Cards" for several.
    static func deleteCardsTitle(_ count: Int) -> String {
        count == 1 ? String(localized: "Delete Card", comment: "Menu item: takes one picked card out of the sidebar without opening it as a tab.")
            : String(localized: "Delete \(count) Cards", comment: "Menu item: takes several picked favorites and pinned pages out of the sidebar without opening them as tabs.")
    }

    /// The Delete title for a picked set: one kind says which. A tab or group row among other kinds says Delete n items.
    /// `nestedTabs` counts picked tabs that sit under another picked tab, so a nested run counts once at its top tab.
    /// Tabs and groups alone say Delete n Tabs unless a group or a nested run is in the pick, then Delete n items.
    static func deleteTitle(for cards: [BrowserWindowController.RemovalCard], nestedTabs: Int = 0) -> String {
        let count = max(0, cards.count - nestedTabs)
        let tabs = cards.filter(\.isTabKind).count
        if tabs > 0 {
            guard tabs == cards.count else { return deleteItemsTitle(count) }
            guard count > 1 else { return deleteTabsTitle(1) }
            if cards.contains(where: \.isTabGroup) || nestedTabs > 0 { return deleteItemsTitle(count) }
            return deleteTabsTitle(count)
        }
        let live = cards.filter(\.isLiveFolder).count
        let folders = cards.filter { $0.isFolder && !$0.isLiveFolder }.count
        let favorites = cards.filter { !$0.isFolder && $0.isFavorite }.count
        let pins = cards.count - live - folders - favorites
        if live > 0 || folders > 0 {
            if live == cards.count { return deleteLiveFoldersTitle(live) }
            if folders == cards.count { return deleteFoldersTitle(folders) }
            return deleteItemsTitle(count)
        }
        if favorites > 0, pins > 0 { return deleteCardsTitle(count) }
        return favorites > 0 ? deleteFavoritesTitle(favorites) : deletePinsTitle(pins)
    }

    /// Removes a picked set: one kind keeps its own path, a mixed pick goes as one Remove n Cards.
    private static func removePicked(_ cards: [BrowserWindowController.RemovalCard], controller: BrowserWindowController) {
        if cards.allSatisfy({ !$0.isFavorite }) {
            controller.removePinnedWithUndo(cards.map(\.id))
        } else if cards.allSatisfy(\.isFavorite) {
            controller.removeFavoritesWithUndo(cards.map(\.id))
        } else {
            controller.removeCardsWithUndo(cards)
        }
    }

    /// A tab's menu, or one page's of a split row. What only this tab has comes first (its split, its sound), then the
    /// page, where it's kept, where it's shown, its name and icon, and closing last. Translate is the page's own, in
    /// View › Translate Page, Site Controls and the page's menu.
    static func tabMenu(for tab: Tab, controller: BrowserWindowController) -> NSMenu {
        typealias C = BrowserWindowController
        let manager = controller.tabManager
        let isPrivate = manager.isPrivate
        // Every tab's menu shows the menu bar's keys, as Chrome's does.
        func keyed(_ item: NSMenuItem, _ action: Selector) -> NSMenuItem { withShortcut(item, of: action) }

        var context: [NSMenuItem] = []
        if let split = manager.split(for: tab) {
            // One page of three or four can leave; the rest stay side by side.
            if split.isGroup, tab.bookmarkID == nil { context.append(Item(removeFromSplitTitle, symbol: Symbol.leaveSplit) { controller.leaveGroupWithUndo(tab) }) }
            context.append(keyed(Item(separateSplitTitle, symbol: Symbol.separateSplit) { controller.unsplitWithUndo(tab) }, #selector(C.closeSplitView(_:))))
        }
        let mute = keyed(Item(tab.isMuted ? String(localized: "Unmute Tab", comment: "Item in a tab's context menu in the sidebar.") : String(localized: "Mute Tab", comment: "Item in a tab's context menu in the sidebar."), symbol: tab.isMuted ? Symbol.unmute : Symbol.mute) { tab.setMuted(!tab.isMuted) }, #selector(C.toggleMute(_:)))
        // At the top while it plays or is muted; with the page's actions otherwise, to mute it before it plays (#490).
        let soundsNow = tab.isPlayingAudio || tab.isMuted
        if soundsNow { context.append(mute) }
        // Only tabs you give them (#607): this tab is given or taken back here.
        if AgentControl.shared.isGiven(tab.id) {
            context.append(Item(GivenTabsWords.takeBack, symbol: GivenTabsWords.symbol) { AgentControl.shared.takeBack(tab.id) })
        } else if controller.mayGiveToAIApps(tab) {
            context.append(Item(GivenTabsWords.give, symbol: GivenTabsWords.symbol) { controller.giveToAIApps(tab) })
        }

        var page: [NSMenuItem] = []
        if tab.url != nil {
            page.append(keyed(Item(String(localized: "Reload Page", comment: "Item in a tab's context menu in the sidebar."), symbol: Symbol.reload) { tab.reload() }, #selector(C.reloadPage(_:))))
        }
        if manager.maySuspend(tab) {
            page.append(keyed(Item(suspendTitle(1), symbol: Symbol.suspend) { controller.suspendWithToast([tab]) }, #selector(C.suspendPage(_:))))
        }
        page.append(keyed(Item(String(localized: "Duplicate Tab", comment: "Item in a tab's context menu in the sidebar."), symbol: Symbol.duplicate) { controller.duplicate(tab) }, #selector(C.duplicateTab(_:))))
        if !soundsNow { page.append(mute) }
        if let url = tab.url {
            page.append(keyed(Item(String(localized: "Copy Link", comment: "Item in a tab's context menu in the sidebar."), symbol: Symbol.copyLink) { controller.copyLink(url, title: tab.displayTitle) }, #selector(C.copyPageURL(_:))))
        }

        var organize: [NSMenuItem] = []
        // Save at the end of Pinned, or with ⇧ held where the picker says (#326). A whole group or a split view saves
        // as one, so the item says which. Pinned pages are shared by every window: a private one's tabs stay out.
        if !isPrivate, tab.bookmarkID == nil, tab.url != nil, manager.canPin(tab) {
            let pinsPair = manager.pinsSplit(tab)
            let saveTitle = manager.pinsGroup(tab) ? String(localized: "Pin Group", comment: "Item in a tab's context menu in the sidebar. The tab is in a group of tabs; the whole group is pinned as a folder.")
                : pinsPair ? String(localized: "Pin Split View", comment: "Item in a tab's context menu in the sidebar. The tab is half of a split view; both pages are pinned together.")
                : String(localized: "Pin Tab", comment: "Item in a tab's context menu in the sidebar: pins the page into Pinned, and with ⇧ held, asks which folder.")
            organize.append(keyed(Item(saveTitle, symbol: Symbol.pin) {
                // ⇧ held asks where, as ⇧⌘D does.
                if C.shiftHeld { controller.save(tab, request: .picker) } else { controller.bookmarkWithUndo(tab, at: nil, in: tab.spaceID) }
            }, #selector(C.toggleBookmark(_:))))
        }
        // Bookmarks, after Pin: the library, apart from the sidebar (#630).
        if !isPrivate, let url = tab.url, BookmarkAddress.canBookmark(url) {
            organize.append(keyed(Item(C.bookmarkPageTitle, symbol: Symbol.bookmark) { controller.bookmark(url, title: tab.displayTitle) }, #selector(C.bookmarkPage(_:))))
        }
        // By its own rule, as the menu bar and the command bar have it: a tab of a group favorites alone.
        if !isPrivate, tab.bookmarkID == nil, tab.url != nil, manager.canPin(tab, keepingGroup: false) {
            organize.append(keyed(Item(String(localized: "Add to Favorites", comment: "Item in a tab's context menu in the sidebar."), symbol: Symbol.favorite) { controller.favoriteWithUndo(tab) }, #selector(C.addToFavorites(_:))))
        }
        if tab.bookmarkID == nil { organize += groupItems(for: tab, controller: controller) }

        var view: [NSMenuItem] = []
        if manager.split(for: tab) == nil, let current = manager.selectedTab, manager.canSplit(current, with: tab) {
            view.append(Item(String(localized: "Open in Split View", comment: "Item in a tab's context menu in the sidebar. Shows this tab beside the current one."), symbol: Symbol.split) { controller.splitWithUndo(current, with: tab) })
        }
        // Another window, Zigzag Mini or another space: one list of where the tab can go.
        var places: [NSMenuItem] = []
        if !isPrivate, tab.bookmarkID == nil {
            places.append(keyed(Item(String(localized: "New Window", comment: "File menu item."), symbol: Symbol.newWindow) { controller.moveToNewWindow(tab) }, #selector(C.moveTabToNewWindow(_:))))
        }
        if controller.canOpenInMini(tab) {
            places.append(Item(String(localized: "Zigzag Mini", comment: "The name of Zigzag's small window for one page, without the sidebar (Arc called it Little Arc). Kept in Latin letters, like the app's name."), symbol: Symbol.mini) { controller.openInMini(tab) })
        }
        // A picked set goes whole, as a drag of it does; one tab keeps its toast.
        let picked = controller.pickedSidebarItems(including: .tab(tab.id))
        // A mixed pick with pins or cards comes down beside it, as dragging the set to the Tabs section does.
        if !isPrivate, picked.count > 1, picked.contains(where: { item in
            switch item {
            case .bookmark, .folder: true
            default: false
            }
        }) {
            organize.append(Item(String(localized: "Move to Tabs", comment: "Item in a tab's context menu in the sidebar. Turns the picked pinned pages and cards into tabs beside it."), symbol: Symbol.toTabs) {
                controller.movePickedSidebarSetToTabs(picked)
            })
        }
        let spaces = Library.shared.yourSpaces.count > 1 ? spaceItems(excluding: tab.spaceID) { space in
            // A tab with tabs under it moves as the run a drag carries, even when only that one row is picked.
            if picked.count > 1 || !manager.nestedTabs(under: tab).isEmpty {
                controller.movePickedSidebarSet(picked, to: space.id)
            } else {
                controller.moveToSpaceWithToast(tab, spaceID: space.id)
            }
        } : []
        if !places.isEmpty, !spaces.isEmpty { places.append(.separator()) }
        places += spaces
        if !places.isEmpty { view.append(Submenu(moveToTitle, symbol: Symbol.moveTo, places)) }

        var edit = [
            Item(String(localized: "Rename", comment: "Item in a tab's context menu in the sidebar."), symbol: Symbol.edit) { controller.sidebar.list.beginRenaming(tab: tab.id) },
            Item(changeIconTitle, symbol: Symbol.changeIcon) { controller.chooseIcon(for: tab) },
        ]
        // A tab carrying a pin's name can go back to the page's own title.
        if tab.customTitle?.isEmpty == false {
            edit.insert(Item(String(localized: "Use Page Title", comment: "Item in a tab's context menu in the sidebar. The tab shows the name of the pin it came from; this shows the page's own title instead."), symbol: Symbol.pageTitle) {
                tab.customTitle = nil
            }, at: 1)
        }

        var close = [keyed(Item(String(localized: "Close Tab", comment: "Item in a tab's context menu in the sidebar."), symbol: Symbol.close) { controller.closeWithUndo(tab) }, #selector(C.closeTab(_:)))]
        // As in the menu bar: the tab's split partner is part of it, so neither closes it.
        let tabs = manager.tabs(in: tab.spaceID)
        let panes = manager.panes(of: tab)
        // Close Tab closes this page alone; this closes every page of the split.
        if panes.count > 1 {
            close.append(Item(String(localized: "Close Split View", comment: "Item in a tab's context menu in the sidebar, for a page of a split view: closes all its pages."), symbol: Symbol.closeSplit) { controller.closeManyWithUndo(panes) })
        }
        if let last = tabs.lastIndex(where: { page in panes.contains { $0 === page } }) {
            let below = Array(tabs.dropFirst(last + 1))
            if !below.isEmpty {
                close.append(keyed(Item(String(localized: "Close Tabs Below", comment: "Item in a tab's context menu in the sidebar."), symbol: Symbol.closeBelow) { controller.closeManyWithUndoToast(below) }, #selector(C.closeTabsBelow(_:))))
            }
            let others = tabs.filter { page in !panes.contains { $0 === page } }
            if !others.isEmpty {
                close.append(keyed(Item(String(localized: "Close Other Tabs", comment: "Item in a tab's context menu in the sidebar."), symbol: Symbol.closeOthers) {
 controller.closeManyWithUndoToast(others) }, #selector(C.closeOtherTabs(_:))))
            }
        }
        let deleteCards = controller.pickedDeleteCards(in: picked)
        if !deleteCards.isEmpty {
            close.append(Item(deleteTitle(for: deleteCards), symbol: Symbol.remove, destructive: true) { controller.deleteCardsWithUndo(deleteCards) })
        }
        return menu([context, page, organize, view, edit, close])
    }

    /// A pinned page's menu. Wandered off its pinned address, going back or keeping where it is now come first; split
    /// beside a tab, ending the split does.
    static func bookmarkMenu(for bookmark: Bookmark, controller: BrowserWindowController) -> NSMenu {
        let manager = controller.tabManager
        let isPrivate = manager.isPrivate
        let live = manager.bookmarkTab(for: bookmark.id)
        let pinned = Library.shared.pinnedSplit(containing: bookmark.id)
        // Every page's menu shows the menu bar's keys, as a tab's does.
        func keyed(_ item: NSMenuItem, _ action: Selector) -> NSMenuItem { withShortcut(item, of: action) }
        if Library.shared.isLivePage(bookmark.id) { return livePageMenu(for: bookmark, controller: controller) }
        // The whole pick this menu acts on: the pinned pages among it, one per tile or row.
        let picked = controller.pickedSidebarItems(including: .bookmark(bookmark.id))
        let removalCards = controller.pickedRemovalCards(in: picked)
        let deleteCards = controller.pickedDeleteCards(in: picked)

        var context: [NSMenuItem] = []
        if let live, let url = live.url, manager.isAway(bookmark.id) {
            context.append(Item(String(localized: "Back to Pinned Page", comment: "Item in a pinned tab's context menu in the sidebar. Goes back to the page the tab was pinned with."), symbol: Symbol.back) { manager.resetBookmarkTab(bookmark.id) })
            // A private window never writes where it's been into your pins.
            if !isPrivate {
                context.append(Item(String(localized: "Set Current Page as Pinned", comment: "Item in a pinned tab's context menu in the sidebar. Makes the page it shows now the pinned one."), symbol: Symbol.setCurrent) {
                    controller.libraryChange(String(localized: "Update Pinned Page", comment: "Undo action name, shown in Edit › Undo.")) { Library.shared.updateBookmark(bookmark.id, url: url) }
                })
            }
            context.append(Item(String(localized: "Separate from Pinned Tab", comment: "Item in a pinned tab's context menu in the sidebar. The page wandered off; this opens it as a tab of its own."), symbol: Symbol.separate) { manager.separateBookmarkTab(bookmark.id) })
        }
        if let pinned {
            // One page of three or four can leave, as from a group of tabs; the rest stay one pinned group.
            if pinned.isGroup, !isPrivate { context.append(Item(removeFromSplitTitle, symbol: Symbol.leaveSplit) { controller.leavePinnedGroupWithUndo(bookmark.id) }) }
            // Both stay pinned, each in a row of its own.
            context.append(Item(separateSplitTitle, symbol: Symbol.separateSplit) {
                let open = pinned.ids.compactMap(manager.bookmarkTab(for:)).first { manager.split(for: $0) != nil }
                if let open {
                    controller.unsplitWithUndo(open)
                } else {
                    controller.libraryChange(String(localized: "Separate Tabs", comment: "Undo action name, shown in Edit › Undo.")) { Library.shared.removePinnedSplit(containing: bookmark.id) }
                }
            })
        } else if let live, manager.split(for: live) != nil {
            // Split beside a tab, its row carries the pair, so it ends the split here as a tab's row does.
            context.append(keyed(Item(separateSplitTitle, symbol: Symbol.separateSplit) { controller.unsplitWithUndo(live) }, #selector(BrowserWindowController.closeSplitView(_:))))
        }
        // At the top while it plays or is muted; with the page's actions otherwise.
        let mute = pinned == nil ? live.map { live in keyed(Item(live.isMuted ? String(localized: "Unmute Tab", comment: "Item in a tab's context menu in the sidebar.") : String(localized: "Mute Tab", comment: "Item in a tab's context menu in the sidebar."), symbol: live.isMuted ? Symbol.unmute : Symbol.mute) { live.setMuted(!live.isMuted) }, #selector(BrowserWindowController.toggleMute(_:))) } : nil
        let soundsNow = live.map { $0.isPlayingAudio || $0.isMuted } ?? false
        if soundsNow, let mute { context.append(mute) }

        var page = [keyed(Item(String(localized: "Copy Link", comment: "Item in a pinned tab's context menu in the sidebar."), symbol: Symbol.copyLink) { controller.copyLink(bookmark.url, title: bookmark.title) }, #selector(BrowserWindowController.copyPageURL(_:)))]
        if !soundsNow, let mute { page.insert(mute, at: 0) }

        var organize: [NSMenuItem] = []
        // Pins are shared by every window: a private one leaves them as they are.
        if !isPrivate {
            let unpin = Library.shared.pinnedGroup(containing: bookmark.id) != nil ? unpinGroupTitle
                : pinned != nil ? String(localized: "Unpin Split View", comment: "Item in a pinned tab's context menu in the sidebar: takes both pages of a pinned split view out of Pinned.")
                : String(localized: "Unpin Tab", comment: "Item in a pinned tab's context menu in the sidebar: takes it out of Pinned, back among the tabs.")
            organize.append(keyed(Item(unpin, symbol: Symbol.unpin) { controller.unbookmarkWithUndo(bookmark.id, to: 0) }, #selector(BrowserWindowController.toggleBookmark(_:))))
            // A pinned page can be bookmarked too: the library keeps its own copy (#630).
            if BookmarkAddress.canBookmark(bookmark.url) {
                organize.append(keyed(Item(BrowserWindowController.bookmarkPageTitle, symbol: Symbol.bookmark) { controller.bookmark(bookmark.url, title: bookmark.title) },
                                      #selector(BrowserWindowController.bookmarkPage(_:))))
            }
            organize.append(keyed(Item(String(localized: "Add to Favorites", comment: "Item in a pinned tab's context menu in the sidebar."), symbol: Symbol.favorite) {
                controller.libraryChange(String(localized: "Add to Favorites", comment: "Undo action name, shown in Edit › Undo.")) { Library.shared.makeFavorite(bookmark.id, in: manager.profile.id) }
                live?.isFavorite = true
            }, #selector(BrowserWindowController.addToFavorites(_:))))
        }
        // Folders of this space's pinned pages.
        let folder = Library.shared.folderID(containing: bookmark.id)
        let spaceFolders = Library.shared.spaceID(ofBookmark: bookmark.id).map { Library.shared.folders(in: $0) } ?? []
        if !isPrivate {
            organize += folderItems(new: String(localized: "Add to New Folder", comment: "Item in a pinned tab's context menu in the sidebar."),
                                    add: String(localized: "Add to Folder", comment: "Item in a pinned tab's context menu in the sidebar. Opens a list of folders."),
                                    folders: spaceFolders.filter { $0.id != folder },
                                    new: { controller.newFolder(with: [bookmark.id]) }, into: { controller.listSetFolder(of: bookmark.id, to: $0.id) })
            if folder != nil {
                organize.append(Item(String(localized: "Remove from Folder", comment: "Item in a pinned tab's context menu in the sidebar."), symbol: Symbol.removeFromFolder) { controller.listSetFolder(of: bookmark.id, to: nil) })
            }
            if picked.count > 1 {
                organize.append(Item(String(localized: "Move to Tabs", comment: "Item in a pinned tab's context menu in the sidebar. Turns the picked cards into plain tabs of the space you're in."), symbol: Symbol.toTabs) {
                    controller.movePickedSidebarSetToTabs(picked)
                })
            }
            if Library.shared.yourSpaces.count > 1 {
                organize.append(Submenu(String(localized: "Move to Space", comment: "Item in a pinned tab's context menu in the sidebar. Opens a list of spaces."), symbol: Symbol.moveTo,
                                        spaceItems(excluding: Library.shared.spaceID(ofBookmark: bookmark.id)) { space in
                    if picked.count > 1 {
                        controller.movePickedSidebarSet(picked, to: space.id)
                        return
                    }
                    // Its open page goes with it: to another profile's space, that's asked first.
                    controller.confirmProfileCrossing([live].compactMap { $0 }, count: 1,
                                                        from: Library.shared.spaceID(ofBookmark: bookmark.id), to: space.id) {
                        controller.libraryChangeEverywhere(String(localized: "Move to Space", comment: "Undo action name, shown in Edit › Undo.")) { Library.shared.moveBookmark(bookmark.id, to: Int.max, in: space.id) }
                    }
                }))
            }
        }

        var view: [NSMenuItem] = []
        // Beside the tab you're on, as a tab opens; not loaded yet, it opens at its pinned address.
        if pinned == nil, let current = manager.selectedTab, current.bookmarkID == nil, live.map({ manager.split(for: $0) == nil }) ?? true {
            view.append(Item(String(localized: "Open in Split View", comment: "Item in a pinned tab's context menu in the sidebar. Shows this pinned tab beside the current one."), symbol: Symbol.split) { controller.splitWithUndo(current, withBookmark: bookmark) })
        }
        // A page in a folder is always a row (#670).
        if !isPrivate, folder == nil, Library.shared.spaceID(ofBookmark: bookmark.id) != nil {
            let tile = Library.shared.isPinnedTile(bookmark.id)
            view.append(Item(tile ? showAsRowTitle : showAsTileTitle, symbol: tile ? Symbol.showAsRow : Symbol.showAsTile) {
                controller.libraryChange(tile ? showAsRowTitle : showAsTileTitle) { Library.shared.showAsTile(!tile, [bookmark.id]) }
            })
        }

        // A pinned split's row is named after both its pages, so renaming one of them from it would be a puzzle.
        var edit: [NSMenuItem] = []
        // A private window never writes a name or an icon into your pins.
        if pinned == nil, !isPrivate {
            edit.append(Item(String(localized: "Rename", comment: "Item in a pinned tab's context menu in the sidebar."), symbol: Symbol.edit) { BookmarkEditor.edit(bookmark.id, in: controller) })
            edit.append(Item(changeIconTitle, symbol: Symbol.changeIcon) { controller.chooseIcon(forBookmark: bookmark.id) })
        }

        var close: [NSMenuItem] = []
        let unload = controller.pickedUnloadPages(picked)
        if !unload.isEmpty {
            close.append(Item(unloadTitle(unload.count), symbol: Symbol.close) { controller.closeManyWithUndo(unload) })
        }
        if !isPrivate, !removalCards.isEmpty {
            close.append(Item(removalTitle(for: removalCards), symbol: Symbol.remove) { removePicked(removalCards, controller: controller) })
        }
        if !deleteCards.isEmpty {
            close.append(Item(deleteTitle(for: deleteCards), symbol: Symbol.remove, destructive: true) { controller.deleteCardsWithUndo(deleteCards) })
        }
        return menu([context, page, organize, view, edit, close])
    }

    static func folderMenu(for folder: BookmarkFolder, controller: BrowserWindowController) -> NSMenu {
        if folder.live != nil { return liveFolderMenu(for: folder, controller: controller) }
        // First item, as in Safari's bookmark folders.
        var open: [NSMenuItem] = []
        if !Library.shared.allBookmarkIDs(inFolder: folder.id).isEmpty {
            open.append(Item(String(localized: "Open All in Tabs", comment: "Item in a folder's context menu in the sidebar: opens every page in the folder and the folders inside it as new tabs."), symbol: Symbol.openAll) { controller.openAllInTabs(folder.id) })
        }
        var view = [Item(folder.isOpen ? String(localized: "Close Folder", comment: "Item in a folder's context menu in the sidebar.") : String(localized: "Open Folder", comment: "Item in a folder's context menu in the sidebar."), symbol: folder.isOpen ? Symbol.collapse : Symbol.expand) { controller.listSetFolderOpen(folder.id, !folder.isOpen) }]
        // Only with subfolders, and only when it would change something.
        let folders = Library.shared.spaces.first { $0.folders?.contains { $0.id == folder.id } == true }?.folders ?? []
        if !folders.descendants(of: folder.id).isEmpty {
            if folders.anyInTree(of: folder.id, isOpen: false) {
                view.append(Item(String(localized: "Expand All", comment: "Item in a folder's context menu in the sidebar: opens the folder and every folder inside it."), symbol: Symbol.expand) { controller.setFolderTreeOpen(folder.id, true) })
            }
            if folders.anyInTree(of: folder.id, isOpen: true) {
                view.append(Item(String(localized: "Collapse All", comment: "Item in a folder's context menu in the sidebar: shuts the folder and every folder inside it."), symbol: Symbol.collapse) { controller.setFolderTreeOpen(folder.id, false) })
            }
        }
        let picked = controller.pickedSidebarItems(including: .folder(folder.id))
        var organize = [Item(String(localized: "New Folder Inside", comment: "Item in a folder's context menu in the sidebar."), symbol: Symbol.newFolder) { controller.newFolder(inside: folder.id) },
                        Item(LiveFolderSheet.newTitle, symbol: LiveFolderSheet.symbol) { controller.newLiveFolder(inside: folder.id) }]
        organize.append(Item(String(localized: "Move to Tabs", comment: "Item in a folder's context menu in the sidebar: opens its pages as tabs in the space you're in."), symbol: Symbol.toTabs) {
            controller.movePickedSidebarSetToTabs(picked)
        })
        if Library.shared.yourSpaces.count > 1, let space = Library.shared.spaceID(ofFolder: folder.id) {
            organize.append(Submenu(String(localized: "Move to Space", comment: "Item in a folder's context menu in the sidebar. Opens a list of spaces."), symbol: Symbol.moveTo,
                                    spaceItems(excluding: space) { controller.movePickedSidebarSet(picked, to: $0.id) }))
        }
        // Out of the folder it's in, to the level above.
        if let parent = folder.parentID {
            organize.append(Item(String(localized: "Move Out of Folder", comment: "Item in a folder's context menu in the sidebar. Moves the folder up a level, out of the folder it's in."), symbol: Symbol.outOfFolder) {
                let up = Library.shared.folder(parent)?.parentID
                // Just after the folder it leaves, counted without its own pages (as moving a folder counts).
                let own = Set(Library.shared.allBookmarkIDs(inFolder: folder.id))
                let after = Library.shared.allBookmarkIDs(inFolder: parent).last { !own.contains($0) }
                let order = Library.shared.bookmarks(in: controller.tabManager.currentSpaceID).map(\.id).filter { !own.contains($0) }
                // Just after the folder it leaves; with nothing else in that folder, where the folder itself sits.
                let first = Library.shared.allBookmarkIDs(inFolder: parent).first { !own.contains($0) }
                let at = after.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 }
                    ?? first.flatMap { order.firstIndex(of: $0) }
                    ?? Library.shared.allBookmarkIDs(inFolder: folder.id).first.flatMap { id in Library.shared.bookmarks(in: controller.tabManager.currentSpaceID).map(\.id).firstIndex(of: id) }
                    ?? 0
                controller.listMoveFolder(folder.id, to: at, in: controller.tabManager.currentSpaceID, parent: up)
            })
        }
        let edit = [
            Item(String(localized: "Rename", comment: "Item in a folder's context menu in the sidebar."), symbol: Symbol.edit) { controller.sidebar.list.renameFolder(folder.id) },
            Item(changeIconTitle, symbol: Symbol.changeIcon) { controller.chooseFolderIcon(folder.id) },
        ]
        // The folder goes; what was in it stays pinned, where it was.
        var close: [NSMenuItem] = []
        // A pinned group's row stands for every page in it; a plain folder has no open pages of its own.
        let unload = controller.pickedUnloadPages(picked)
        if !unload.isEmpty {
            close.append(Item(unloadTitle(unload.count), symbol: Symbol.close) { controller.tabManager.close(unload) })
        }
        // A private window opens, folds and unloads folders but leaves them as they are.
        if controller.tabManager.isPrivate { return menu([open, view, close]) }
        close.append(Item(String(localized: "Remove Folder", comment: "Item in a folder's context menu in the sidebar. The folder goes; its pinned tabs stay."), symbol: Symbol.remove) {
            controller.pageChange(String(localized: "Remove Folder", comment: "Undo action name, shown in Edit › Undo."), puttingBack: true) { Library.shared.removeFolder(folder.id) }
        })
        let deleteCards = controller.pickedDeleteCards(in: picked)
        if !deleteCards.isEmpty {
            close.append(Item(deleteTitle(for: deleteCards), symbol: Symbol.remove, destructive: true) { controller.deleteCardsWithUndo(deleteCards) })
        }
        return menu([open, view, organize, edit, close])
    }

    /// Into a new or existing tab group (#209), or out of one. With no other group, New Group with Tab on its own;
    /// else Add to Group lists them, New Group first.
    private static func groupItems(for tab: Tab, controller: BrowserWindowController) -> [NSMenuItem] {
        let others = controller.tabManager.groups(in: tab.spaceID).filter { $0.id != tab.groupID }
        var items: [NSMenuItem] = []
        let newGroup = { controller.groupWithUndo([tab]) }
        if tab.groupID == nil {
            if others.isEmpty {
                items.append(Item(String(localized: "New Group with Tab", comment: "Item in a tab's context menu in the sidebar: puts the tab in a new group of tabs, a folder among the tabs."), symbol: Symbol.group, newGroup))
            }
        } else {
            items.append(Item(String(localized: "Remove from Group", comment: "Item in a tab's context menu in the sidebar: takes the tab out of its group of tabs."), symbol: Symbol.ungroup) { controller.setGroupWithUndo(of: [tab], to: nil) })
        }
        if !others.isEmpty {
            var list = others.map { group in Item(group.name, symbol: Symbol.folder) { controller.setGroupWithUndo(of: [tab], to: group.id) } }
            if tab.groupID == nil { list = [Item(String(localized: "New Group", comment: "Name a new group of tabs gets, until it's renamed."), symbol: Symbol.group, newGroup), .separator()] + list }
            items.append(Submenu(String(localized: "Add to Group", comment: "Item in a tab's context menu in the sidebar. Opens a list of the space's groups of tabs."), symbol: Symbol.group, list))
        }
        return items
    }

    /// Tab group menu (#209): like a folder's, plus tab actions.
    static func groupMenu(for group: TabGroup, controller: BrowserWindowController) -> NSMenu {
        let view = [Item(group.isOpen ? String(localized: "Collapse Group", comment: "Item in a group of tabs' context menu in the sidebar: folds its tabs away.")
                         : String(localized: "Expand Group", comment: "Item in a group of tabs' context menu in the sidebar: shows its tabs again."), symbol: group.isOpen ? Symbol.collapse : Symbol.expand) {
            controller.listSetGroupOpen(group.id, !group.isOpen)
        }]
        var organize = [Item(String(localized: "Ungroup", comment: "Item in a group of tabs' context menu in the sidebar. The group goes; its tabs stay where they are."), symbol: Symbol.ungroup) { controller.ungroupWithUndo(group.id) }]
        if Library.shared.yourSpaces.count > 1, let space = controller.tabManager.tabs(inGroup: group.id).first?.spaceID {
            organize.append(Submenu(String(localized: "Move to Space", comment: "Item in a group of tabs' context menu in the sidebar. Opens a list of spaces."), symbol: Symbol.moveTo,
                                    spaceItems(excluding: space) { controller.listMoveGroup(group.id, to: Int.max, in: $0.id) }))
        }
        let edit = [Item(String(localized: "Rename", comment: "Item in a group of tabs' context menu in the sidebar."), symbol: Symbol.edit) { controller.sidebar.list.renameGroup(group.id) }]
        let picked = controller.pickedSidebarItems(including: .tabGroup(group.id))
        let deleteCards = controller.pickedDeleteCards(in: picked)
        var close = [Item(String(localized: "Close Group", comment: "Item in a group of tabs' context menu in the sidebar: closes all its tabs, with Undo."), symbol: Symbol.close) { controller.closeGroupWithUndo(group.id) }]
        if !deleteCards.isEmpty {
            close.append(Item(deleteTitle(for: deleteCards), symbol: Symbol.remove, destructive: true) { controller.deleteCardsWithUndo(deleteCards) })
        }
        return menu([view, organize, edit, close])
    }

    /// A favorite's menu, laid out as a pinned page's.
    static func favoriteMenu(for favorite: Bookmark, controller: BrowserWindowController) -> NSMenu {
        let manager = controller.tabManager
        let isPrivate = manager.isPrivate
        let live = manager.bookmarkTab(for: favorite.id)
        let pair = Library.shared.pinnedSplit(containing: favorite.id)
        // Every page's menu shows the menu bar's keys, as a tab's does.
        func keyed(_ item: NSMenuItem, _ action: Selector) -> NSMenuItem { withShortcut(item, of: action) }

        var context: [NSMenuItem] = []
        if let pair {
            // An away page goes back, like a single-page favorite.
            let away = pair.ids.filter(manager.isAway)
            if !away.isEmpty {
                context.append(Item(String(localized: "Back to Favorite’s Page", comment: "Item in a favorite's context menu. Goes back to the page the favorite was saved with."), symbol: Symbol.back) { away.forEach(manager.resetBookmarkTab) })
            }
            // Its pages go and come as one, and part into two favorites.
            context.append(Item(separateSplitTitle, symbol: Symbol.separateSplit) { controller.separateFavoriteSplitWithUndo(favorite.id) })
        } else if let live, let url = live.url, manager.isAway(favorite.id) {
            context.append(Item(String(localized: "Back to Favorite’s Page", comment: "Item in a favorite's context menu. Goes back to the page the favorite was saved with."), symbol: Symbol.back) { manager.resetBookmarkTab(favorite.id) })
            // A private window never writes where it's been into your favorites.
            if !isPrivate {
                context.append(Item(String(localized: "Set Current Page as Favorite", comment: "Item in a favorite's context menu. The page wandered off the favorite's address; this makes the page it shows now the favorite."), symbol: Symbol.setCurrent) {
                    controller.libraryChange(String(localized: "Update Favorite", comment: "Undo action name, shown in Edit › Undo.")) { Library.shared.updateBookmark(favorite.id, url: url) }
                })
            }
            context.append(Item(String(localized: "Separate from Favorite", comment: "Item in a favorite's context menu. The page wandered off; this opens it as a tab of its own."), symbol: Symbol.separate) { manager.separateBookmarkTab(favorite.id) })
        }
        // At the top while it plays or is muted; with the page's actions otherwise.
        let mute = pair == nil ? live.map { live in keyed(Item(live.isMuted ? String(localized: "Unmute Tab", comment: "Item in a favorite's context menu.") : String(localized: "Mute Tab", comment: "Item in a favorite's context menu."), symbol: live.isMuted ? Symbol.unmute : Symbol.mute) { live.setMuted(!live.isMuted) }, #selector(BrowserWindowController.toggleMute(_:))) } : nil
        let soundsNow = live.map { $0.isPlayingAudio || $0.isMuted } ?? false
        if soundsNow, let mute { context.append(mute) }

        var page = [keyed(Item(String(localized: "Copy Link", comment: "Item in a favorite's context menu."), symbol: Symbol.copyLink) { controller.copyLink(favorite.url, title: favorite.title) }, #selector(BrowserWindowController.copyPageURL(_:)))]
        if !soundsNow, let mute { page.insert(mute, at: 0) }
        // Favorites are shared by every window: a private one doesn't take them away. A picked set moves whole, in
        // grid order, as one undo.
        let picked = controller.pickedSidebarItems(including: .bookmark(favorite.id))
        // A picked set removes as one: the favorites and pinned pages among it, in picked order.
        let removalCards = controller.pickedRemovalCards(in: picked)
        let deleteCards = controller.pickedDeleteCards(in: picked)
        var organize: [NSMenuItem] = []
        if !isPrivate {
            let moveToTabs = picked.count > 1
                ? Item(String(localized: "Move to Tabs", comment: "Item in a favorite's context menu. Turns the favorite into a plain tab of the space you're in."), symbol: Symbol.toTabs) {
                    controller.movePickedSidebarSetToTabs(picked)
                }
                : keyed(Item(String(localized: "Move to Tabs", comment: "Item in a favorite's context menu. Turns the favorite into a plain tab of the space you're in."), symbol: Symbol.toTabs) { controller.unfavoriteWithUndo(favorite.id, to: 0) }, #selector(BrowserWindowController.toggleBookmark(_:)))
            organize.append(moveToTabs)
            if Library.shared.yourSpaces.count > 1 {
                organize.append(Submenu(String(localized: "Move to Space", comment: "Item in a favorite's context menu. Opens a list of spaces."), symbol: Symbol.moveTo,
                                        spaceItems(excluding: controller.tabManager.currentSpaceID) { space in
                    controller.movePickedSidebarSet(picked, to: space.id)
                }))
            }
        }

        // Not a split favorite: a new name or icon would only reach its left page.
        var edit: [NSMenuItem] = []
        // A private window never writes a name or an icon into your favorites.
        if pair == nil, !isPrivate {
            edit.append(Item(String(localized: "Rename…", comment: "Item in a favorite's context menu."), symbol: Symbol.edit) { BookmarkEditor.edit(favorite.id, in: controller) })
            edit.append(Item(changeIconTitle, symbol: Symbol.changeIcon) { controller.chooseIcon(forBookmark: favorite.id) })
        }

        var close: [NSMenuItem] = []
        let unload = controller.pickedUnloadPages(picked)
        if !unload.isEmpty {
            close.append(Item(unloadTitle(unload.count), symbol: Symbol.close) { controller.closeManyWithUndo(unload) })
        }
        if !isPrivate, !removalCards.isEmpty {
            close.append(Item(removalTitle(for: removalCards), symbol: Symbol.remove) { removePicked(removalCards, controller: controller) })
        }
        if !deleteCards.isEmpty {
            close.append(Item(deleteTitle(for: deleteCards), symbol: Symbol.remove, destructive: true) { controller.deleteCardsWithUndo(deleteCards) })
        }

        return menu([context, page, organize, edit, close])
    }

    /// `anchor`: the row or dot the menu opened on, which Edit Space… opens beside.
    static func spaceMenu(for id: UUID, controller: BrowserWindowController, anchor: NSView? = nil) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        // A private window borrows a space's look but keeps nothing: it can't change the spaces you keep.
        guard let space = Library.shared.space(id), !controller.tabManager.isPrivate else { return menu }
        // Its profile on top once there's more than one, as the Move to Space menus head each profile's spaces.
        if let profile = Library.shared.shownProfileName(ofSpace: id, spaceName: space.name) { menu.addItem(.sectionHeader(title: profile)) }
        typealias C = BrowserWindowController
        let isCurrent = id == controller.tabManager.currentSpaceID
        // Every space's menu shows the menu bar's keys, as a tab's does.
        func keyed(_ item: NSMenuItem, _ action: Selector) -> NSMenuItem { withShortcut(item, of: action) }
        menu.addItem(keyed(Item(String(localized: "Edit Space…", comment: "Item in a space's context menu."), symbol: Symbol.edit) {
            controller.openSpaceEditor(id, anchor: anchor ?? controller.sidebar.list.headerView)
        }, #selector(C.renameSpace(_:))))
        _ = space
        menu.addItem(useDefaultColorsItem(for: id, symbol: Symbol.defaultColors) { controller.libraryChange($0, $1) })
        if isCurrent {
            menu.addItem(Item(String(localized: "New Folder", comment: "Item in a space's context menu."), symbol: Symbol.newFolder) { controller.newFolder() })
            menu.addItem(Item(LiveFolderSheet.newTitle, symbol: LiveFolderSheet.symbol) { controller.newLiveFolder() })
        }
        // A space with one pinned page and no folder has nothing to sort. Any space's menu can sort that space's pins.
        if !Library.shared.folders(in: id).isEmpty || Library.shared.bookmarks(in: id).count > 1 {
            menu.addItem(Item(String(localized: "Sort Alphabetically", comment: "Item in a space's context menu in the sidebar: sorts the space's pinned tabs and folders by name, at every level."), symbol: Symbol.sort) {
                controller.sortPinnedTabs(in: id)
            })
        }
        // Every pinned folder at once, each only when it would change something (#343).
        if BrowserWindowController.hasFolders(in: id, isOpen: true) {
            menu.addItem(keyed(Item(collapseAllFoldersTitle, symbol: Symbol.collapse) { controller.setAllFoldersOpen(in: id, false) }, #selector(C.collapseAllFolders(_:))))
        }
        if BrowserWindowController.hasFolders(in: id, isOpen: false) {
            menu.addItem(keyed(Item(expandAllFoldersTitle, symbol: Symbol.expand) { controller.setAllFoldersOpen(in: id, true) }, #selector(C.expandAllFolders(_:))))
        }
        // How every space's name shows, large or a plain heading, right where you see it. A setting, so it stands
        // apart from the actions, as a menu's checkmark items do.
        menu.addItem(.separator())
        let large = Item(String(localized: "Large Space Names", comment: "Item in a space's context menu. A checkmark item: shows every space's name large at the top of the sidebar."), symbol: Symbol.largeNames) { SpaceHeaderView.isLarge.toggle() }
        large.state = SpaceHeaderView.isLarge ? .on : .off
        menu.addItem(large)
        menu.addItem(.separator())
        menu.addItem(withShortcut(Item(String(localized: "New Space", comment: "Item in a space's context menu."), symbol: Symbol.newSpace) { controller.newSpace(anchor) }, of: #selector(C.newSpace(_:))))
        menu.addItem(Item(String(localized: "Delete Space", comment: "Item in a space's context menu."), symbol: Symbol.remove, destructive: true, enabled: Library.shared.yourSpaces.count > 1) {

            SpaceEditor.confirmDelete(spaceID: id, in: controller)
        })
        return menu
    }

    static var collapseAllFoldersTitle: String {
        String(localized: "Collapse All Folders", comment: "Item in the View menu and in a space's context menu in the sidebar: shuts every pinned folder in the space.")
    }
    static var expandAllFoldersTitle: String {
        String(localized: "Expand All Folders", comment: "Item in the View menu and in a space's context menu in the sidebar: opens every pinned folder in the space.")
    }

    /// Use Default Colors, beside Edit Space…: the colors the space was made with, back in one step that ⌘Z undoes.
    /// Dimmed while it still has them.
    static func useDefaultColorsItem(for id: UUID, symbol: String? = nil, change: @escaping (String, () -> Void) -> Void) -> NSMenuItem {
        let title = String(localized: "Use Default Colors", comment: "Item in a space's context menu, and a button in the space editor: puts back the colors the space had when it was made.")
        return Item(title, symbol: symbol, enabled: !Library.shared.hasDefaultColors(id)) {

            change(title) { Library.shared.useDefaultColors(forSpace: id) }
        }
    }

    /// What the sidebar's own menus hold, in order, before they're made into items: the + at its bottom and the
    /// right-click on its empty space. Both are Zigzag's own drawn menu (`MenuPanel`), so they look and work alike.
    enum Entry: Equatable { case newTab, newFolder, newLiveFolder, editSpace, newSpace, separator }

    /// The + at the bottom of the sidebar: what you can add, smallest first. A private window keeps no pinned tabs
    /// or spaces, so only a tab.
    static func addEntries(isPrivate: Bool) -> [Entry] {
        isPrivate ? [.newTab] : [.newTab, .newFolder, .newLiveFolder, .newSpace]
    }

    /// Right-click on the sidebar where there's no row or button: the same as the +, with the space itself beside
    /// a new one.
    static func blankEntries(isPrivate: Bool) -> [Entry] {
        isPrivate ? [.newTab] : [.newTab, .newFolder, .newLiveFolder, .separator, .editSpace, .newSpace]
    }

    /// What an entry is called, its symbol and the shortcut the menu bar gives it now (none for a folder).
    static func title(of entry: Entry) -> String {
        switch entry {
        case .newTab: String(localized: "New Tab", comment: "Item in the menu of the sidebar's + and its empty space.")
        case .newFolder: String(localized: "New Folder", comment: "Item in a space's context menu.")
        case .newLiveFolder: LiveFolderSheet.newTitle
        case .editSpace: String(localized: "Edit Space…", comment: "Item in a space's context menu.")
        case .newSpace: String(localized: "New Space", comment: "Item in the menu of the sidebar's + and its empty space: adds a space and opens it to be named.")
        case .separator: ""
        }
    }

    static func symbol(of entry: Entry) -> String? {
        switch entry {
        case .newTab: "plus"
        case .newFolder: "folder.badge.plus"
        case .newLiveFolder: LiveFolderSheet.symbol
        case .editSpace: "pencil"
        case .newSpace: "plus.square"
        case .separator: nil
        }
    }

    static func action(of entry: Entry) -> Selector? {
        switch entry {
        case .newTab: #selector(BrowserWindowController.newTab(_:))
        case .newSpace: #selector(BrowserWindowController.newSpace(_:))
        case .editSpace: #selector(BrowserWindowController.renameSpace(_:))
        case .newFolder, .newLiveFolder, .separator: nil
        }
    }

    static func addPanel(controller: BrowserWindowController) -> [MenuPanel.Entry] {
        let panel = EdgeSidebar.shared.isShowing
        return panelEntries(controller, addEntries(isPrivate: controller.tabManager.isPrivate),
                            panel ? controller.edgeSidebar : nil)
    }

    static func blankPanel(controller: BrowserWindowController) -> [MenuPanel.Entry] {
        let panel = EdgeSidebar.shared.isShowing
        return panelEntries(controller, blankEntries(isPrivate: controller.tabManager.isPrivate),
                            panel ? controller.edgeSidebar : nil)
    }

    /// `mirror`: the edge panel's sidebar while it is out. Its + and name are the ones on screen there, so a space's
    /// editor opens in the panel rather than beside the window behind.
    private static func panelEntries(_ controller: BrowserWindowController, _ entries: [Entry], _ mirror: SidebarView?) -> [MenuPanel.Entry] {
        panel(entries, controller: controller,
              from: mirror?.newSpaceButton ?? controller.sidebar.newSpaceButton,
              header: mirror?.list.headerView ?? controller.sidebar.list.headerView)
    }

    /// `from`: the button the menu opened from, where a new space's editor opens. `header`: the space's name, beside
    /// which Edit Space… opens it.
    private static func panel(_ entries: [Entry], controller: BrowserWindowController, from button: NSView? = nil,
                              header: NSView? = nil) -> [MenuPanel.Entry] {
        entries.map { entry in
            guard entry != .separator else { return .separator }
            let shortcut = action(of: entry).map(Shortcuts.keys(for:)) ?? ""
            var item = MenuPanel.Item(title: title(of: entry), symbol: symbol(of: entry), shortcut: shortcut) { [weak controller, weak button, weak header] in
                guard let controller else { return }
                switch entry {
                case .newTab: controller.listNewTab()
                case .newFolder: controller.newFolder()
                case .newLiveFolder: controller.newLiveFolder()
                // Beside the space's name, as the View menu's Edit Space… opens it.
                case .editSpace: controller.openSpaceEditor(controller.tabManager.currentSpaceID, anchor: header)
                case .newSpace: controller.newSpace(button)
                case .separator: break
                }
            }
            // The panel's own: every item from its + menu is done where the list is, New Tab's bar included (#560).
            item.staysInEdgePanel = true
            return .item(item)
        }
    }

    /// A space with no icon, by its color: a dot in the middle of an icon's square.
    private static func swatch(_ color: NSColor) -> NSImage {
        let side = DropdownButton.iconSide
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: (side - Tokens.Space.x3) / 2, dy: (side - Tokens.Space.x3) / 2)).fill()
            return true
        }
    }

}

/// Renaming spaces and bookmarks happens where they are: the space editor, or the row itself.
enum SpaceEditor {
    static func rename(spaceID: UUID, in controller: BrowserWindowController) {
        controller.openSpaceEditor(spaceID, anchor: controller.sidebar.list.headerView)
    }

    /// Deletes right away: ⌘Z brings the space back with its tabs, so there's nothing to confirm. The toast says what
    /// went and offers the same Undo, for whoever doesn't know ⌘Z reaches this far.
    static func confirmDelete(spaceID: UUID, in controller: BrowserWindowController) {
        guard let name = Library.shared.space(spaceID)?.name else { return }
        controller.removeSpaceWithUndo(spaceID)
        guard Library.shared.space(spaceID) == nil else { return }
        // Undo brings back this space, never whatever else was done since.
        Toast.show(String(localized: "Deleted “\(name)”", comment: "Toast after a space is deleted. The name is the space's."), symbol: "trash", action: (String(localized: "Undo", comment: "Button in a toast: undoes what the toast says happened."), { [weak controller] in
            guard let undo = controller?.sidebarUndo, undo.canUndo, undo.undoActionName == String(localized: "Delete Space", comment: "Undo action name, shown in Edit › Undo.") else { return }
            undo.undo()
        }), duration: Toast.undoDuration, in: controller)
    }
}

enum BookmarkEditor {
    static func edit(_ id: UUID, in controller: BrowserWindowController) {
        // Pins and favorites are shared by every window: a private one leaves their names alone.
        guard !controller.tabManager.isPrivate else { return }
        // A favorite has no row to type in; it's renamed in a small field on the page instead.
        if controller.sidebar.list.beginRenaming(bookmark: id) { return }
        guard let bookmark = Library.shared.bookmark(id) else { return }
        RenamePanel.show(title: bookmark.title, in: controller) { title in
            controller.libraryChange(Library.shared.isFavorite(id) ? String(localized: "Rename Favorite", comment: "Undo action name, shown in Edit › Undo.")
                                                                 : String(localized: "Rename Pinned Tab", comment: "Undo action name, shown in Edit › Undo.")) { Library.shared.updateBookmark(id, title: title) }
        }
    }
}

/// One field in a small Zigzag panel, for renaming something that has no row of its own (a favorite).
final class RenamePanel: FloatingPanelView, NSTextFieldDelegate {
    private let field = FilledField(placeholder: String(localized: "Name", comment: "Placeholder of the field that renames a favorite."))
    private let save = PillButton(title: String(localized: "Rename", comment: "Button that saves a favorite's new name."), style: .prominent)
    private var done: ((String) -> Void)?
    private var monitor: Any?

    static func show(title: String, in controller: BrowserWindowController, done: @escaping (String) -> Void) {
        controller.closeFloatingPanels()
        let card = controller.root.cardFrame
        // Never wider than the page it's over, in a small window or one side of a split.
        let width = min(Tokens.Dialog.width, card.width - Tokens.Space.x6)
        let panel = RenamePanel(frame: NSRect(x: 0, y: 0, width: width, height: Tokens.Metric.controlHeight + Tokens.Space.x3 * 2))
        panel.done = done
        panel.field.stringValue = title
        panel.field.field.delegate = panel
        panel.refreshSave()
        // Where the command bar opens, the other place you type a name.
        panel.frame.origin = NSPoint(x: round(card.midX - width / 2), y: card.minY + max(Tokens.Space.x12, floor(card.height * 0.18)))
        controller.root.overlay.addSubview(panel)
        panel.present()
        controller.window?.makeFirstResponder(panel.field.field)
        panel.field.field.currentEditor()?.selectAll(nil)
        panel.monitor = TouchPress.addMonitor(matching: [.keyDown, .leftMouseDown]) { [weak panel] event in
            guard let panel, event.window === panel.window else { return event }
            if event.type == .keyDown {
                // Mid-word in a Chinese or Japanese input method, Return and Esc belong to it.
                if (panel.window?.firstResponder as? NSTextView)?.hasMarkedText() == true { return event }
                if event.keyCode == 53 { panel.close(commit: false); return nil }
                if event.keyCode == 36 || event.keyCode == 76 { panel.close(commit: true); return nil }
                return event
            }
            if !panel.bounds.contains(panel.convert(event.locationInWindow, from: nil)) { panel.close(commit: false) }
            return event
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        [field, save].forEach { addSubview($0) }
        save.onClick = { [weak self] _ in self?.close(commit: true) }
        onLayout = { [weak self] in
            guard let self else { return }
            let pad = Tokens.Space.x3, h = Tokens.Metric.controlHeight
            let bw = max(self.save.fittingWidth, Tokens.Dialog.minButtonWidth)
            self.save.frame = NSRect(x: self.bounds.width - pad - bw, y: (self.bounds.height - h) / 2, width: bw, height: h)
            self.field.frame = NSRect(x: pad, y: (self.bounds.height - h) / 2, width: self.save.frame.minX - pad * 2, height: h)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private var name: String { field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A name is needed: with the field empty, Rename waits, and Return does nothing.
    fileprivate func refreshSave() { save.isEnabled = !name.isEmpty }

    func controlTextDidChange(_ obj: Notification) { refreshSave() }

    private func close(commit: Bool) {
        if commit, name.isEmpty { return }
        if let monitor { TouchPress.removeMonitor(monitor) }
        monitor = nil
        if commit { done?(name) }
        done = nil
        dismiss()
    }
}

/// What picked rows do together. Each is one change, saved and shown once however many rows there are: one ⌘Z
/// takes it all back, and the rows stay picked after it, so the next action applies to the same ones.
extension BrowserWindowController {
    /// The tab of each picked tab row, the left half for a split.
    func markedTabRows(_ items: [SidebarItem]) -> [Tab] {
        items.compactMap { item in if case .tab(let id) = item { tabManager.tab(with: id) } else { nil } }
    }

    /// The tabs of the picked tab rows, both halves of a split, as closing its row closes both.
    func markedTabs(_ items: [SidebarItem]) -> [Tab] {
        markedTabRows(items).flatMap { tab in tabManager.panes(of: tab) }
    }

    /// The tabs a picked set closes with ⌘W: the picked tab rows, both halves of a split, and every tab of a picked
    /// tab group. A group's tabs stay out of the pick itself, because the row carries them, so they are added here.
    func markedCloseTabs(_ items: [SidebarItem]) -> [Tab] {
        var tabs: [Tab] = []
        var seen: Set<UUID> = []
        func add(_ row: Tab) {
            for tab in tabManager.panes(of: row) where seen.insert(tab.id).inserted { tabs.append(tab) }
        }
        for item in items {
            switch item {
            case .tab(let id):
                if let tab = tabManager.tab(with: id) { add(tab) }
            case .tabGroup(let id):
                for tab in tabManager.tabs(inGroup: id) { add(tab) }
            default:
                break
            }
        }
        return tabs
    }

    /// How many picked tab cards sit under another picked tab card. Delete removes the whole run either way. The
    /// title counts the run once, at its top picked tab.
    func pickedNestedTabCount(in cards: [RemovalCard]) -> Int {
        let ids = Set(cards.filter(\.isTab).map(\.id))
        guard !ids.isEmpty else { return 0 }
        var count = 0
        for card in cards where card.isTab {
            var parent = tabManager.tab(with: card.id)?.parentID
            while let id = parent {
                if ids.contains(id) { count += 1; break }
                parent = tabManager.tab(with: id)?.parentID
            }
        }
        return count
    }

    /// The pinned page of each picked pinned row, the left one for a pinned split.
    func markedPinRows(_ items: [SidebarItem]) -> [UUID] {
        items.compactMap { item in if case .bookmark(let id) = item { id } else { nil } }
    }

    /// The folder of each picked folder row.
    func markedFolderRows(_ items: [SidebarItem]) -> [UUID] {
        items.compactMap { item in if case .folder(let id) = item { id } else { nil } }
    }

    /// Every pinned page in these rows, all of a pinned split or group.
    func markedPinPages(_ pins: [UUID]) -> [UUID] {
        pins.flatMap { id in Library.shared.pinnedSplit(containing: id).map(\.ids) ?? [id] }
    }

    /// The open pages behind a picked set's cards: a favourite, a pinned tile or row, every page of a pinned split or
    /// group, and a live folder's page. A split or group expands to all its open pages. Tabs are left out: their rows
    /// close. Only this window's pages count, so a private window unloads nothing another window has open.
    func pickedUnloadPages(_ items: [SidebarItem]) -> [Tab] {
        var ids: [UUID] = []
        for item in items {
            switch item {
            case .bookmark(let id):
                if let split = Library.shared.pinnedSplit(containing: id) { ids += split.ids }
                else if let group = Library.shared.pinnedGroup(containing: id) { ids += group.bookmarkIDs }
                else { ids.append(id) }
            case .folder(let id):
                // A pinned group's folder row carries every page in it; a plain folder has no pages of its own here.
                if let folder = Library.shared.folder(id), folder.groupID != nil { ids += folder.bookmarkIDs }
            default:
                break
            }
        }
        var pages: [Tab] = []
        var seen = Set<UUID>()
        for id in ids {
            guard let tab = tabManager.bookmarkTab(for: id), seen.insert(tab.id).inserted else { continue }
            pages.append(tab)
        }
        return pages
    }

    /// The picked pins, one id per card: a pinned split or group counts once, and a live page is not a pin.
    private func pinnedCards(_ pins: [UUID]) -> [UUID] {
        var cards: [UUID] = []
        for id in pins where !Library.shared.isLivePage(id) && !Library.shared.isFavorite(id)
            && Library.shared.spaceID(ofBookmark: id) != nil {
            let card = Library.shared.pinnedSplit(containing: id)?.ids.first
                ?? Library.shared.pinnedGroup(containing: id)?.bookmarkIDs.first ?? id
            if !cards.contains(card) { cards.append(card) }
        }
        return cards
    }

    /// Marks the live folder pages among these read or unread, each only if it needs it.
    func setLivePagesRead(_ pins: [UUID], _ read: Bool) {
        for id in pins where Library.shared.isLivePage(id) { LiveFolders.shared.setRead(bookmark: id, read) }
    }

    func unpinMarked(_ pins: [UUID]) {
        guard !tabManager.isPrivate else { return }
        var pages: [Tab] = []
        pageChange(String(localized: "Unpin Tabs", comment: "Undo action name, shown in Edit › Undo."), puttingBack: true) { [tabManager] in
            pages = []
            // Each comes down to the top of the tabs, the last first, so they keep their order.
            Library.shared.together { for id in pins.reversed() { if let tab = tabManager.unbookmark(id, toIndex: 0) { pages.append(tab) } } }
        }
        sidebar.list.mark(pages: pages)
    }

    /// Several tabs pinned at once, each through `SavePath.save`, so a picked row lands where the star and ⌘D do.
    func pinMarked(_ tabs: [Tab]) {
        Tutorial.complete("pin")
        pageChange(String(localized: "Pin Tabs", comment: "Undo action name, shown in Edit › Undo.")) { [tabManager] in
            Library.shared.together {
                for tab in tabs where tab.bookmarkID == nil {
                    guard let page = SavePath.Page(tab: tab) else { continue }
                    _ = SavePath.save(page, to: SavePath.quickPlace(in: tab.spaceID), in: tabManager)
                }
            }
        }
        sidebar.list.mark(pages: tabs)
    }

    /// Into a folder of this space (nil: a new one, named right away), the tabs among them pinned first and the picked
    /// folders moved whole, each with what is inside it.
    func fileMarked(_ items: [SidebarItem], in folder: UUID?) {
        guard !tabManager.isPrivate else { return }
        let space = tabManager.currentSpaceID
        var ids: [UUID] = []
        var movedFolders: [UUID] = []
        var made: BookmarkFolder?
        pageChange(folder == nil ? String(localized: "New Folder", comment: "Undo action name, shown in Edit › Undo.") : String(localized: "Add to Folder", comment: "Undo action name, shown in Edit › Undo.")) { [self] in
            Library.shared.together {
                ids = pinnedIDs(for: items)
                let folders = markedFolderRows(items)
                let target: UUID?
                if let folder {
                    target = folder
                } else {
                    made = Library.shared.addFolder(named: String(localized: "New Folder", comment: "Name a new folder of pinned tabs gets, until it's renamed."), with: ids, in: space)
                    target = made?.id
                }
                for id in ids {
                    if let target { Library.shared.setFolder(of: id, to: target) }
                }
                guard let target else { return }
                for id in folders where id != target && !Library.shared.subfolderIDs(of: id).contains(target) {
                    Library.shared.moveFolder(id, to: Int.max, in: space, parent: .some(target))
                    movedFolders.append(id)
                }
            }
        }
        if let made { revealNewFolder(made.id) }
        sidebar.list.mark(pins: ids, folders: movedFolders)
    }

    /// Into the favorites, in order. They leave the list for the grid, so nothing stays picked.
    func favoriteMarked(_ items: [SidebarItem]) {
        guard !tabManager.isPrivate else { return }
        pageChange(String(localized: "Add to Favorites", comment: "Undo action name, shown in Edit › Undo.")) { [tabManager] in
            Library.shared.together {
                for item in items {
                    switch item {
                    case .tab(let id): if let tab = tabManager.tab(with: id), tabManager.canPin(tab, keepingGroup: false) { tabManager.favoriteTab(tab) }
                    case .bookmark(let id):
                        Library.shared.makeFavorite(id, in: tabManager.profile.id)
                        tabManager.bookmarkTab(for: id)?.isFavorite = true
                    default: break
                    }
                }
            }
        }
    }

    /// Takes pinned pages out of the sidebar and returns each to the tabs, in order, as one change. ⌘Z (or Undo on
    /// the toast) puts them back where they were.
    func removePinnedWithUndo(_ pins: [UUID]) {
        // A live folder's page belongs to its feed: it never comes out of the sidebar as a pin.
        let cards = pinnedCards(pins).map { BrowserWindowController.RemovalCard(id: $0, isFavorite: false) }
        guard !tabManager.isPrivate, !cards.isEmpty else { return }
        let name = SidebarMenus.removePinsTitle(cards.count)
        pageChange(name, puttingBack: true) { [tabManager] in BrowserWindowController.removeCards(cards, in: tabManager) }
        let what = cards.count == 1 ? String(localized: "Removed 1 pinned page", comment: "Toast")
            : String(localized: "Removed \(cards.count) pinned pages", comment: "Toast after removing several pinned pages")
        Toast.show(what, symbol: "pin.slash", action: (String(localized: "Undo", comment: "Toast button"), { [weak self] in
            guard let undo = self?.sidebarUndo, undo.canUndo, undo.undoActionName == name else { return }
            undo.undo()
        }), duration: Toast.undoDuration, in: self)
    }

    /// ⌘W on picked rows and cards: the picked tabs close, with the count and Undo; every picked card's open pages
    /// unload and the cards stay. A pinned split or group unloads all its open pages.
    func closeMarked(_ items: [SidebarItem]) {
        let tabs = markedCloseTabs(items)
        let pages = pickedUnloadPages(items)
        if tabs.isEmpty { closeManyWithUndo(pages); return }
        closeManyWithUndo(pages + tabs)
        showClosedToast(tabs.count)
    }

    /// What ⌘W closes or unloads with these rows and cards picked, for the File menu to say: the picked tab rows and
    /// every open page behind the picked cards. A picked group counts every tab it closes.
    func closingCount(_ items: [SidebarItem]) -> Int {
        markedCloseTabs(items).count + pickedUnloadPages(items).count
    }

    // MARK: Groups of tabs (#209)

    /// New group from these tabs (a split's row brings its other pages), renamed in place.
    func groupWithUndo(_ tabs: [Tab]) {
        var made: UUID?
        pageChange(String(localized: "New Group", comment: "Undo action name, shown in Edit › Undo.")) { [tabManager] in
            made = tabManager.makeGroup(with: tabs, name: String(localized: "New Group", comment: "Name a new group of tabs gets, until it's renamed."))
        }
        sidebar.list.clearMarks()
        guard let made else { return }
        sidebar.list.reload(animated: true)
        DispatchQueue.main.async { [weak self] in self?.sidebar.list.renameGroup(made) }
    }

    /// Into a group (nil: out of theirs), after its last tab.
    func setGroupWithUndo(of tabs: [Tab], to group: UUID?) {
        pageChange(group == nil ? String(localized: "Remove from Group", comment: "Undo action name, shown in Edit › Undo.")
                   : String(localized: "Add to Group", comment: "Undo action name, shown in Edit › Undo.")) { [tabManager] in
            for tab in tabs { tabManager.setGroup(of: tab, to: group) }
        }
    }

    /// Ungroup: the group goes, tabs stay.
    func ungroupWithUndo(_ id: UUID) {
        pageChange(String(localized: "Ungroup", comment: "Undo action name, shown in Edit › Undo.")) { [tabManager] in tabManager.ungroup(id) }
    }

    /// Closes every tab in the group, whole splits; ⌘Z (or the toast's Undo) restores them with the group.
    func closeGroupWithUndo(_ id: UUID) {
        closeManyWithUndoToast(tabManager.tabs(inGroup: id).flatMap(tabManager.panes(of:)).reduce(into: [Tab]()) { all, tab in
            if !all.contains(where: { $0 === tab }) { all.append(tab) }
        })
    }

    /// ⌘⌫ on picked rows and cards: the cards go, each open page closes, and no tab takes their place.
    func listDelete(_ items: [SidebarItem]) {
        let picked = pickedSidebarItems(with: items)
        let cards = pickedDeleteCards(in: picked)
        let title = SidebarMenus.deleteTitle(for: cards, nestedTabs: pickedNestedTabCount(in: cards))
        deleteCardsWithUndo(cards, title: title)
    }

    /// ⌘⌫ while only cards are picked: the grids never take the keyboard, so the window's key monitor sends it here.
    func deletePickedCards() {
        listDelete(sidebar.list.marked)
    }
}
