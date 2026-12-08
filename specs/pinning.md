# Pinning

## Pinning a page
- ⌘D, the star at the end of the address, or Pin Tab in a tab's menu → the page goes to the end of the space's Pinned pages, in no folder, with no question.
  Test: SavePathTests.aQuickSaveFromEachPathLandsAtTheEndOfPinned
- ⌘D or the star on a page that's pinned → it's unpinned; the star shows which at once.
  Test: SavePathTests.theQuickSaveTogglesAndTheStarFollows
- Pin or unpin from a tab's menu, by a drag or with ⌘Z → the star shows it at once too.
  Test: SavePathTests.theStarFollowsAPinMadeFromTheRow
- Pin a page that's already pinned → it's filed where asked, never a second copy.
  Test: SavePathTests.savingAgainNeverMakesASecondCopy
- Pin Link in a link's right-click menu → the link is pinned at the end of Pinned without being opened.
  Test: SavePathTests.aQuickSaveFromEachPathLandsAtTheEndOfPinned
- ⌘D or Pin Group on a tab in a group → the whole group is pinned as one folder named after it; one ⌘Z brings the group back.
  Test: PinnedGroupTests.commandDSavesTheWholeGroupAndUndoes
- Pin Split View on a page of a split → both pages are pinned and stay a split.
  Test: SavePathTests.aSplitViewMovesAsOne
- Pin Tab or Pin Tab to Folder… in the menu bar on Settings or History → off, as the star isn't there.
  Test: SavePathTests.theMenuBarsPinFollowsTheStarsRule

## Asking where
- ⇧ on the star, on a menu's Pin, on Pin Link, or ⇧⌘D → a sheet asks for the folder and the name.
  Test: SavePathTests.shiftOnEveryPathAsksWhere
- A key you gave Pin Tab in Settings that holds ⇧ → pins and unpins like ⌘D, never asks.
  Test: SavePathTests.pinTabsOwnKeysNeverAsk
- The sheet → offers Top of Pinned, the folders of the space you're in (never another space's) and New Folder…, opening on the last folder you used there.
  Test: SavePathTests.thePickerOffersOnlyThisSpacesFolders
- The sheet's title → Pin Page, Pin Split View or Pin Group; a page or split also gets an Add to Favorites switch, a group doesn't.
  Test: SavePathTests.thePickerNamesWhatItPins

## The Pinned toast
- After a pin → a Pinned toast whose menu lists Add to Favorites, Top of Pinned and the space's folders, ticked where the pin is, then New Folder… and Unpin Tab.
  Test: SavePathTests.thePlaceMenuTicksWhereThePageIs
- A move from that menu → it moves that pin in the space it was made in, even after you switch spaces; each move is one ⌘Z.
  Test: SavePathTests.theToastMovesItsOwnPinInItsOwnSpaceUndoably
- A pinned group moved from the toast or the sheet → its whole folder moves; it's never offered its own folder or Favorites.
  Test: SavePathTests.aPinnedGroupMovesAsItsFolder

## Folders
- New Folder in a space's menu, Add to New Folder on a pinned page, or New Folder Inside on a folder → a folder named New Folder, ready to rename.
  Test: EverydayFlowsTests.aFolderIsMadeOpenedShutAndTakesADraggedTab
- Open All in Tabs on a folder → every page in it and its subfolders opens as new tabs in list order, the first shown; past 10 it asks first; ⌘Z closes them.
  Test: FolderBulkTests.openAllOpensThePagesAsNewTabsInOrderAndUndoes
- Expand All / Collapse All on a folder → it and every folder inside it; each is offered only when it would change something.
  Test: ArcFolderTests.expandAndCollapseAllReachEveryLevel
- Collapse All Folders / Expand All Folders in a space's menu → all of that space's folders at once.
  Test: FolderBulkTests.aSpacesFoldersFoldAtOnceWithTheMenuOfferingOnlyWhatChanges
- Delete Folder on a pinned folder → the folder, its pages and every folder inside it go at any depth, in one ⌘Z. Undo puts the folder back in its place, open or shut as it was, with its contents. A live folder's page stays in its feed.
  Test: PinnedGroupTests.deletingAPinnedFolderRemovesItAndItsContents
  Test: PinnedGroupTests.undoAfterDeletingAFolderRestoresItsPlaceAndContents
  Test: SidebarDeleteKeyTests.commandDeleteDeletesAPickedFolder
  Test: SidebarRowMenuTests.theFolderDeleteTitleSaysHowMany
- A shut folder → it still shows the page you're on and its pages opened since it was shut that are still open, never the ones open when you shut it.
  Test: ShutFolderRowsTests.thePageYouAreOnStillShows
  Test: ShutFolderRowsTests.aPageOpenedSinceItWasShutShows
  Test: ShutFolderRowsTests.shuttingHidesThePagesOpenThen
- ⌘W or the × on a page shown under a shut folder, the pointer on the sidebar → its row stays there, unloaded, until the pointer leaves the sidebar; it goes sooner if you switch to another space or open or shut that folder again (Expand All and Collapse All too). With the pointer away, it goes at once.
  Test: ShutFolderClosedPinTests.aClosedPageStaysUnderItsShutFolderUntilYouLeaveTheSpace
  Test: ShutFolderClosedPinTests.aClosedPageGoesOnceThePointerLeaves
  Test: ShutFolderClosedPinTests.aClosedPageGoesWhenItsFolderIsOpenedAndShutAgain
  Test: ShutFolderClosedPinTests.anotherFolderOpenedOrShutKeepsTheClosedPage
  Test: EverydayFlowsTests.aClosedPinnedTabStaysWhereItShows
- Rest the pointer on a shut folder for a moment → a panel beside it lists the folder's pages in its order, each with its icon and name, the pages of a folder inside it set in under that folder's name; a folder with nothing in it shows none. Never while something is dragged, a menu is open, a mouse button is down, or after the click that shut it until the pointer leaves the row (#671). With a panel open, the pointer onto another shut folder → that folder's panel at once; crossing it on the way to the open panel, as a menu's item on the way to its submenu, only once it rests there. Never while the lists slide between spaces; an open one goes when its row moves (scrolled, slid, resized). In a window too narrow for it beside the sidebar it stays inside the window.
  Test: FolderPeekTests.restingOnAShutFolderListsItsPages
  Test: FolderPeekTests.anOpenOrEmptyFolderShowsNoPanel
  Test: FolderPeekTests.neverDuringADragAMenuOrAfterTheClickThatShutIt
  Test: FolderPeekTests.movingToAnotherShutFolderShowsItsPanel
  Test: FolderPeekTests.crossingAnotherFolderOnTheWayToThePanelKeepsThePanel
  Test: FolderPeekTests.neverWhileTheListsSlideAndItGoesWhenItsRowMoves
  Test: FolderPeekTests.aNarrowWindowKeepsThePanelInside
- Click a page in that panel → it opens as its row would, the panel goes and the folder stays shut. The pointer off both the folder and the panel → the panel goes.
  Test: FolderPeekTests.pickingAPageOpensItAndLeavesTheFolderShut
  Test: FolderPeekTests.thePanelGoesOnceThePointerLeaves
- A folder with more than 8 pages → the panel has a filter at the top, which takes the keyboard once the pointer is on the panel, unless a page or text being typed has it (then a click on the filter takes it): typing leaves the pages with every word in their name or address, ↑ and ↓ move, Return opens the lit page, Esc closes the panel.
  Test: FolderPeekTests.aBigFolderHasAFilterThatNarrowsByNameAndAddress
  Test: FolderPeekTests.arrowsAndReturnPickAndEscCloses
  Test: FolderPeekTests.textBeingTypedKeepsTheKeyboard
  Test: FolderPeekTests.aPageWithTheKeyboardKeepsItUntilTheFilterIsClicked

## Nesting
- Drag a pinned page or folder below a row → the line and the drop take the row's level. Moving the pointer right does not change the level, except at the boundary gap below.
- A folder row's top strip is the gap above the folder. Its bottom strip is the top inside it, above its first child, at any sideways position. The gap after the folder's whole block is aimed at below its last row.
  Test: PinnedDropTests.aFolderRowsBottomStripIsTheTopInsideIt
- Just under an open folder's row, over its first child → the row's level, inside the folder as its first child, at any sideways position. Dropping a row at the top inside a folder is an ordinary move.
  Test: PinnedDropTests.overAnOpenFoldersFirstChildIsInsideAtTheRowsLevelWithAPickUpPoint
  Test: PinnedDropTests.overAnOpenFoldersChildrenTakesTheRowsLevelWithoutAPickUpPoint
- Just below the last row inside an open folder → moving the pointer a full step right from where the row was picked up sets the line one level in, so the row becomes that folder's last child. Short of that step it lands after the folder at the level of the row below.
  Test: PinnedDropTests.aPinnedRowBelowAFoldersLastChildPicksAfterTheBlockOrInside
  Test: PinnedDropTests.aPinnedRowBelowAnOpenFolderAtTheEndOfTheListPicksAfterItOrInside
- Every other gap, with or without a pick-up point → the row's level, whatever the pointer's sideways position.
  Test: PinnedDropTests.anOrdinaryGapKeepsTheRowsLevelWhateverThePointerX
  Test: PinnedDropTests.overAnOpenFoldersChildrenTakesTheRowsLevelWithoutAPickUpPoint

## Importing from Arc
- Arc's folders inside folders → the same tree in Pinned, in Arc's order with their names, shut; empty ones stay behind.
  Test: ArcFolderTests.nestedFoldersKeepTheirTreeAndOrder
- A split view pinned in Arc, at the top or in a folder → a pinned split view of the same pages, up to four.
  Test: ArcFolderTests.pinnedSplitViewsStaySplit
- Folders nested deeper than eight levels → their pages go in the eighth folder; none is left out.
  Test: ArcFolderTests.foldersDeeperThanTheLimitKeepTheirPages
- Importing again into a space from an earlier import → its pages still side by side in one folder become Arc's split views again; nothing is added twice.
  Test: ArcFolderTests.importingAgainGainsSplitViews
- Importing again where those pages were moved apart or into another folder → they stay where they are, not split.
  Test: ArcFolderTests.importingAgainLeavesMovedPagesApart

## Importing from Dia
- Spaces and Pinned Tabs and Bookmarks from Dia → each Dia profile's pinned tabs are pinned in the space its bookmarks go in, in Dia's order; its favorites become favorites.
  Test: DiaImportTests.pinnedTabsAndFavoritesComeOver
- A split view pinned in Dia → a pinned split view of the same pages, up to four.
  Test: DiaImportTests.splitTabsStaySplit
- Tabs that aren't web pages and parts of Dia's sidebar Zigzag doesn't know → stay behind; the rest still comes over.
  Test: DiaImportTests.unknownPartsStayBehind
- Importing from Dia again → nothing is added twice.
  Test: DiaImportTests.importingAgainAddsNothingTwice

## Favorites
- Add to Favorites on a pinned page → it shows in Favorites in every space of its profile, as the same page, not a copy.
  Test: SavePathTests.inEverySpaceIsATickOnASavedPage
- A favorite moved into a space's Pinned or a folder → it leaves Favorites; a page is never both.
  Test: SavePathTests.aFavoriteFiledInASpaceLeavesFavorites
- A tab's menu in a group that can't be pinned whole (Settings is in it) → still offers Add to Favorites, as the menu bar and the command bar do.
  Test: SidebarRowMenuTests.aTabOfAnUnpinnableGroupStillAddsToFavorites
- Move to Tabs on a favorite → it becomes a tab of the space you're in; Remove from Favorites → it's gone and its page closes.
  Test: SidebarRowMenuTests.removingOneFavoriteKeepsTheSingularTitle
- Move to Space on a favorite, by its menu or a space dot → it joins that space's profile Favorites after the ones there. In the same profile it is already there, so nothing moves. A pinned page in the pick moves to that space's Pinned, and one ⌘Z puts both back.
  Test: CardSetDragTests.rightClickMoveToSpaceOnAFavouriteCardMovesThePickedSet
  Test: CardSetDragTests.aSingleFavouriteCardToAnotherProfilesSpaceAsksOnce
  Test: CardSetDragTests.rightClickMoveToSpaceTakesTheMixedPickedSet
- A favorite that was pinned carries its pinned place through sync, so removing it from Favorites on another Mac returns it to that Mac's matching place. The record names the space and folder by the sending Mac's IDs, and the reading Mac maps them through the sync aliases to its own space and folder, keeping the index. A place whose space is not on the reading Mac is dropped, and the favorite stays a favorite. If the space is there but the folder is not, the folder is dropped from the place and the page still has the space and the index. A record written before the place was carried has no place.
  Test: SyncTests.aFavoritesPinnedPlaceTravelsWithIt
  Test: SyncTests.anOlderFavoriteRecordWithoutAPlaceStillReads
- Remove from Favorites on a picked favorite → every picked favorite goes, in one ⌘Z. One keeps Remove from Favorites. Several say Remove N Favorites. Each page goes back to its old pinned place when it had one, else to the first regular tab, and a split favorite counts once. A pinned tile that isn't picked stays where it is.
  Test: SidebarRowMenuTests.removingPickedFavoritesUsesThePluralTitle
  Test: SidebarRowMenuTests.aFavoriteMenuRemovesOnlyPickedFavoritesNotPinnedTiles
  Test: FavoriteRemovalTests.removingTwoPickedFavoritesRemovesBothInOneUndo
  Test: FavoriteRemovalTests.undoRestoresEachPickedFavoriteToItsOldPlace
- Remove n Cards on a mixed pick of favorites and pinned pages → every card goes in picked order, in one ⌘Z. Each favorite goes where Remove from Favorites puts it, and each pinned page returns as a tab at the first regular tab's place. A split counts once, a live folder's page stays in its feed, and a private window offers no removal. A pick of one kind keeps Remove N Favorites or Remove N Pinned Pages.
  Test: SidebarRowMenuTests.aMixedPickMenuSaysRemoveCards
  Test: SidebarRowMenuTests.aFavoritesOnlyPickStillSaysRemoveFavorites
  Test: SidebarRowMenuTests.aPinsOnlyPickStillSaysRemovePinnedPages
  Test: FavoriteRemovalTests.aMixedPickRemovesEveryCardInPickedOrder
  Test: FavoriteRemovalTests.aMixedRemovalReturnsEachPageAsATab
  Test: PinnedGroupTests.undoAfterAMixedRemovalRestoresBothGrids
  Test: SidebarRowMenuTests.aLiveFolderPageInAMixedPickStaysInItsFeed
  Test: SidebarRowMenuTests.aPrivateWindowOffersNoMixedRemoval
- Delete Favorite on a favorite card → the card and its open page go, and no tab takes their place. One ⌘Z brings the card and the page back, and ⇧⌘Z deletes them again. Several picked favorites say Delete N Favorites.
  Test: SidebarRowMenuTests.deletingAFavoriteCardLeavesNoTab
  Test: SidebarRowMenuTests.theDeleteTitlesSayHowMany
  Test: FavoriteRemovalTests.undoAfterDeletingAFavoriteRestoresIt
  Test: FavoriteRemovalTests.redoAfterUndoingADeleteDeletesItAgain
  Test: FavoriteRemovalTests.deletingACardClosesItsOpenPage
- Delete on a mixed pick of favorites, pinned pages, folders, live folders and tabs → every card goes and every tab closes in one ⌘Z. The menu says Delete N Cards when only cards of favorites and pinned pages are picked. With a folder or a live folder among them it says Delete n items. With a tab or a tab group joining any other kind it says Delete n items too. A tab group row counts once and closes every tab in it. Tabs alone say Delete n Tabs; a group or a picked nested run makes it Delete n items, with each top row counting once. A live folder counts once with its feed, and its page is never a card of its own.
  Test: SidebarRowMenuTests.theDeleteTitlesSayHowMany
  Test: SidebarRowMenuTests.theDeleteTitleCountsTabs
  Test: SidebarRowMenuTests.theDeleteTitleSaysDeleteItemsWhenATabJoinsCards
  Test: SidebarRowMenuTests.thePickedCountIncludesTabs
  Test: SidebarRowMenuTests.aGroupAndANestedRunDeleteAsThreeItems
  Test: SidebarRowMenuTests.aMixedDeleteMenuSaysDeleteItems
  Test: SidebarRowMenuTests.aMixedDeleteRemovesEveryKindInOneUndo
  Test: SidebarRowMenuTests.aMixedDeleteCountsASplitOnce
  Test: SidebarRowMenuTests.aMixedDeleteSkipsLiveFolderPages
  Test: SidebarRowMenuTests.aMixedDeleteWithALiveFolderRemovesEveryKindInOneUndo
  Test: SidebarRowMenuTests.aMixedDeleteWithALiveFolderCountsItOnce
  Test: SidebarRowMenuTests.aPrivateWindowOffersNoLiveFolderDelete
  Test: SidebarDeleteKeyTests.commandDeleteDeletesEveryPickedCard
  Test: SidebarDeleteKeyTests.aMixedDeleteOfTabsAndCardsUsesOneUndo
  Test: SidebarDeleteKeyTests.undoAfterAMixedTabAndCardDeleteRestoresEveryTabAndCard
  Test: TabGroupsTests.commandDeleteClosesAPickedTabGroupOnce
- The favorites' columns: Automatic gives 2 to 6 by the width and the favorites count, or 2, 3 or 4 as chosen in Settings. A pinned tile never reflows the favorites; the favorites look the same in every space.
  Test: AppearanceSwitchesTests.theFavoritesKeepTheirLookWhateverTheSpacesTiles
  Test: FavoriteColumnTests.theSettingOffersFourAndKeepsIt
- Rows come out even, with no avoidable lone card. Five favorites where four fit are 3 + 2, because 4 + 1 would leave one card alone. Six where four fit are 3 + 3. Twelve where four fit are three rows of 4, and twelve at the widest sidebar are 6 + 6. Thirteen where four fit have no avoidable lone card, because 2, 3 and 4 each leave one over. At the widest they are 5 + 5 + 3.
  Test: FavoriteColumnTests.fiveFavoritesUseThreeColumnsAtTheUsualWidthToAvoidALoneCard
  Test: FavoriteColumnTests.thirteenFavoritesLeaveNoAvoidableLoneCard
  Test: FavoriteColumnTests.twelveFavoritesUseSixColumnsAtTheWidestWidth
- A favorite card holds one page. A split favorited from tabs becomes one card per page, never one card with two pages.
  Test: PinnedGroupTests.aFavoriteGroupOfFourIsFourCards

## Pinned tabs
- ⌘W on a pinned tab → it unloads and stays pinned.
  Test: EverydayFlowsTests.aClosedPinnedTabStaysWhereItShows
- Unload on a picked tile, row, favorite or live folder page → every open page unloads and every card stays; a live folder's page stays in its feed. A pinned split or group unloads every page, from its menu and a tile's ×. The menu says Unload Page or Unload n Pages.
  Test: PinnedGroupTests.aPinnedSplitTilesMenuUnloadsBothPages
  Test: PinnedGroupTests.aPinnedGroupUnloadsEveryOpenPage
  Test: SidebarDeleteKeyTests.aPinnedSplitTilesXUnloadsBothPagesAndKeepsThePin
  Test: SidebarRowMenuTests.aMixedPickUnloadsFavoritesPinsTilesRowsAndLivePages
  Test: SidebarRowMenuTests.anUnloadPickKeepsEveryCardAndItsFeed
  Test: SidebarRowMenuTests.theUnloadTitleCountsEveryPage
  Test: SidebarRowMenuTests.aPickWithNoOpenPageOffersNoUnload
- A pinned tab, pinned tile or favorite whose page is loaded → a pinned row sits on a soft fill and a favorite's tile is a step brighter than a closed one, neither with an edge, plain on any space's color by day and at night, a step stronger under the pointer and quieter than the tab you're on; not loaded, it sits flat with no mark on its icon, in the sidebar, the floating sidebar and the sidebar from the screen edge. Icons and names are at full strength either way.
  Test: PinnedGroupTests.onlyALoadedPinsRowHasTheOpenCard
  Test: FavoriteTileStateTests.aTileHasTheOpenCardOnlyWhileItsPageIsLoaded
- A pinned tab that wandered off its address → its menu leads with Back to Pinned Page, Set Current Page as Pinned and Separate from Pinned Tab.
  Test: SidebarRowMenuTests.aPinnedPageThatWanderedOffLeadsWithGoingBackOrKeepingIt
- The × on a pinned tab that wandered off → it says Back to Pinned Page and goes back; a middle-click still unloads.
  No test yet.
- Unpin Tab → it goes back among the tabs, at the top; Remove Pinned Page → it also goes back among the tabs, at the first regular tab's place, with Undo on the toast.
  Test: SidebarRowMenuTests.removingOnePinnedPageReturnsItAsATab
  Test: SidebarRowMenuTests.removingOnePinnedTileKeepsTheSingularTitle
- Remove Pinned Page on a picked tile or row → every picked pinned page goes back among the tabs in picked order, at the first regular tab's place, in one ⌘Z. One keeps Remove Pinned Page. Several say Remove N Pinned Pages. A pinned split counts once and comes back as the same split. A pinned page in a folder comes back as a tab and the folder stays. A live folder's page stays in its feed. A favorite that isn't picked stays where it is. Remove n Cards takes a mixed pick of favorites and pinned pages as one set.
  Test: SidebarRowMenuTests.removingPickedPinnedTilesUsesThePluralTitle
  Test: SidebarRowMenuTests.removingTwoPickedPinnedPagesReturnsBothAsTabsInOneUndo
  Test: SidebarRowMenuTests.aPinnedTileMenuRemovesOnlyPickedPinnedTilesNotFavorites
  Test: SidebarRowMenuTests.aPickedLiveFolderPageIsNotRemovedAsAPin
  Test: PinnedGroupTests.removingAPickedPinnedPageFromAFolderReturnsItAsATab
  Test: PinnedGroupTests.aPinnedSplitCountsOnceAndReturnsAsASplit
  Test: FavoriteRemovalTests.removingTwoPickedPinnedTilesRemovesBothInOneUndo
  Test: FavoriteRemovalTests.undoRestoresEachPinnedPageToItsOldPlace
- Delete Pinned Page on a pinned tile or row → the card and its open page go, and no tab takes their place. One ⌘Z brings the card and the page back, and ⇧⌘Z deletes them again. Several say Delete N Pinned Pages. A page inside a pinned group folder goes on its own and the folder stays. A live folder's page stays in its feed.
  Test: SidebarRowMenuTests.deletingAPinnedTileLeavesNoTab
  Test: PinnedGroupTests.deletingAPinnedRowLeavesNoTab
  Test: SidebarRowMenuTests.theDeleteTitlesSayHowMany
  Test: SidebarRowMenuTests.deletingSkipsALiveFolderPage
  Test: SidebarDeleteKeyTests.commandDeleteDeletesASinglePickedCard
- Unpin a page of a pinned group → the whole group comes back as a group of tabs.
  Test: PinnedGroupTests.pinningAGroupOfTabsKeepsItWholeAsOneFolder
- Unpin a pinned page, a pinned folder or a pinned split → each tab that comes back keeps its pin's name through the page load, capitalisation and wording and all; a tab already open keeps its own name.
  Test: PinTitleTests.aPinTurnedIntoATabKeepsItsNameAfterThePageLoads
  Test: PinTitleTests.aPinnedFolderMovedToTabsKeepsEveryPageName
  Test: PinTitleTests.aPinnedSplitKeepsBothPageNames
  Test: PinTitleTests.aPinNameIsNotPutOnATabThatIsAlreadyOpen
  Test: PinTitleTests.anOpenPinKeepsItsNameWhenItBecomesATab
- Use Page Title in a tab carrying a pin's name → the page's own title, and the item goes once there's a name to take back; renaming the tab to nothing does the same.
  Test: PinTitleTests.usePageTitleClearsTheCarriedPinName
  Test: PinTitleTests.renamingTheTabToNothingBringsThePageTitleBack
- Undo after an unpin → the pin back with its name; a relaunch and ⇧⌘T keep the carried name.
  Test: PinTitleTests.undoRestoresThePinAndItsName
  Test: PinTitleTests.aRelaunchKeepsTheCarriedPinName
  Test: PinTitleTests.aReopenedTabKeepsTheCarriedPinName
- The pinned section folded with the chevron by the space's name → only the pinned pages that are open and the page you're on show, each under the folders on its way; one asleep or not loaded since Zigzag reopened doesn't.
  Test: PinnedGroupTests.foldedPinsShowOpenPagesUnderTheirFolders
  Test: PinnedGroupTests.aFoldedSectionShowsNoPinThatIsntLoaded
- ⌘W or the × on a pinned page in a folded section, the pointer on the sidebar → its row stays, unloaded, under its folders, until the pointer leaves the sidebar, so nothing moves under it; a click opens it in place. It goes sooner if you switch to another space or fold the section again. With the pointer away, it goes at once.
  Test: PinnedGroupTests.aClosedPinGoesFromAFoldedSectionOnceThePointerLeaves
  Test: PinnedGroupTests.aPinClosedWithThePointerAwayGoesAtOnce
  Test: PinnedGroupTests.aClosedPinStaysInAFoldedSectionUntilYouLeaveTheSpace
  Test: PinnedGroupTests.aClosedPinInAFoldedSectionGoesWhenItsFoldedAgain
  Test: PinnedGroupTests.aClosedPinInAFolderStaysUnderItInAFoldedSection
  Test: EverydayFlowsTests.aClosedPinnedTabStaysWhereItShows

## Private windows
- Pin from a private window, any way in → nothing is pinned; Pin Link isn't in a link's menu there.
  Test: SavePathTests.aPrivateWindowWritesNothing
- A private window's tab menu → no Pin Tab or Add to Favorites.
  Test: SidebarRowMenuTests.aPrivateWindowsTabKeepsOutOfSavesAndWindows
- A pinned page or favorite in a private window → no Add to Favorites, Rename or Change Icon, and File › Add to Favorites is off.
  Test: SidebarRowMenuTests.aPrivateWindowNeitherFavoritesNorRenamesYourPins
- Pinned pages and folders in a private window → no filing, moving or folder edits in their menus, and dragging them changes nothing.
  Test: SidebarRowMenuTests.aPrivateWindowLeavesYourPinsWhereTheyAre
- Favorites, pinned tiles and folders in a private window → no Remove from Favorites, Remove N Favorites, Remove Pinned Page, Remove N Pinned Pages, Remove n Cards, Delete Favorite, Delete Pinned Page, Delete n Cards, Delete Folder or Delete n items. Its own picked tabs still close with ⌘⌫, and no shared card, folder or live folder changes.
  Test: SidebarRowMenuTests.aPrivateWindowStillOffersNoRemoval
  Test: SidebarRowMenuTests.aPrivateWindowOffersNoMixedRemoval
  Test: SidebarRowMenuTests.aPrivateWindowOffersNoDelete
  Test: SidebarDeleteKeyTests.aPrivateWindowDeletesOnlyItsOwnTabs

## Live folders
- New Live Folder… in the sidebar's +, its empty space, a space's menu or a folder's menu → a sheet for a feed or site address, or a GitHub list and username; the folder is named after the feed unless you name it.
  Test: SidebarMenuTests.plusOffersTabFolderThenSpace
- A site's address instead of its feed's → the feed its page links to is found, used and kept.
  Test: LiveFoldersTests.aSitesAddressFindsItsFeed
- A live folder → its feed's pages, newest first, at most its count (10, 25 or 50), each new one with a dot.
  Test: LiveFoldersTests.aFetchFillsTheFolderNewestFirstWithDots
- A GitHub live folder → one of five lists for a username: pull requests opened, issues assigned, review requests, or the open issues or pull requests in repositories they own, whoever opened them.
  Test: LiveFeedTests.asksGitHubForTheListsOfAUser
- A live folder in the sidebar → its site's icon (GitHub's for a GitHub list) with a small live chip; the plain folder with the chip until an icon is there.
  Test: LiveFoldersTests.itWearsItsSitesIcon
- Opening one of its pages → it opens in place as a pinned page does, and its dot goes; Mark All as Read takes every dot off. A private window shows no live folders and reads nothing.
  Test: LiveFoldersTests.openingAPageReadsIt
- A page that leaves the feed and comes back → it isn't new again.
  Test: LiveFoldersTests.newPagesAreUnreadOnceAndStayReadWhenTheyComeBack
- Feeds are fetched every half hour in the background, at most hourly in Low Power Mode, and later and later after failures; each fetch asks only for what changed.
  Test: LiveFoldersTests.fetchesEveryHalfHourAndBacksOffAfterFailures
- A feed that hasn't changed → nothing in the pins changes, so ⌘Z still undoes what you did last.
  Test: LiveFoldersTests.fetchesAgainOnlyForWhatChanged
- A fetch that fails → no alert; the folder's menu says Couldn’t Refresh with the reason and Try Again.
  Test: SidebarRowMenuTests.aLiveFoldersMenuReadsRefreshesEditsAndDeletes
- Dragging a page out of a live folder → it's pinned where it's dropped, and the folder keeps its own. Nothing can be dropped into one. On a tab group's row middle or the short line at its right edge it becomes the group's last tab, for an open or closed group, in the same space, by another space's dot or swipe, or from another window. Above a group's first tab, between its tabs, and below its last, the line shows where the page will land and it lands there; the group row's middle still takes it last. The same shape of group takes it the same way in every space. The folder keeps its page and its order, and one ⌘Z puts the page back in the feed and leaves the group as it was.
  Test: LiveFoldersTests.itsPagesAreItsFeedsAlone
  Test: LiveFoldersTests.aLivePageDroppedOnAGroupsMiddleKeepsTheFoldersCopy
  Test: SidebarCardDragTests.aLivePageHeldOverAGroupGapShowsTheLine
- Delete Live Folder, or ⌘⌫ on a picked live folder → the folder and its feed pages go; ⌘Z brings them back. Several picked live folders say Delete n Live Folders and go in one ⌘Z. A live folder in a mixed pick says Delete n items and counts once. A live folder's page picked alone is never deleted: it stays in its feed. A private window offers no live folder delete.
  Test: SidebarRowMenuTests.aLiveFoldersMenuReadsRefreshesEditsAndDeletes
  Test: SidebarRowMenuTests.theLiveFolderDeleteTitlesSayHowMany
  Test: SidebarRowMenuTests.undoAfterDeletingALiveFolderRestoresItAndItsFeed
  Test: SidebarRowMenuTests.deleteNeverDeletesALiveFolderPageOnItsOwn
  Test: SidebarRowMenuTests.aPrivateWindowOffersNoLiveFolderDelete
  Test: SidebarDeleteKeyTests.commandDeleteDeletesALiveFolderAndItsFeedPages
  Test: SidebarDeleteKeyTests.commandDeleteDeletesSeveralLiveFoldersInOneUndo
- A GitHub list → open pull requests, issues or review requests in public repositories for that username; when GitHub asks to wait, it waits.
  Test: LiveFoldersTests.gitHubListsComeFromItsSearchAndWaitWhenAsked
- A live folder's menu → first a line that can't be clicked saying when it last fetched, like Updated 5 Minutes Ago, or Updating… while it fetches; the last good time stays after a failure and is kept on disk.
  Test: LiveFoldersTests.itSaysWhenItWasLastUpdated
- Refresh Now in a live folder's menu → it fetches at once, and its menu says Updating… until it's done.
  Test: SidebarRowMenuTests.aLiveFoldersMenuSaysWhenItWasUpdated
- A live folder's menu open while it fetches → its first line follows the fetch without the menu closing, Updating… then Updated Just Now, or Couldn’t Refresh with Try Again; Mark All as Read turns on when new pages come; the item under the keys stays lit.
  Test: SidebarRowMenuTests.anOpenLiveFoldersMenuFollowsItsFetch
- While a live folder fetches → the chip on its icon's corner shows a turning ring in place of the feed mark, standing still with Reduce Motion, and the feed mark again the moment the fetch ends, done or failed; nothing turns while it's idle.
  Test: SidebarRowMenuTests.aLiveFoldersRowSpinsOnlyWhileItFetches
- The New and Edit Live Folder sheet → the source first (address, or username then list), then name and count, each control as wide as the fields; a note under them says what the folder shows and that it checks every 30 minutes, hourly in Low Power Mode; an empty name shows the name it will get; a username GitHub can't have is marked and keeps the button off.
  Test: SidebarRowMenuTests.theLiveFolderSheetSaysWhatItShowsAndHowOften
- The New and Edit Live Folder sheet's icon → the folder's own, as its sidebar row shows it (a chosen icon, else its site's), the feed mark while a new one has no source yet; clicking it opens the grid Change Icon… opens, and the icon picked there is kept on Save or Add.
  Test: SidebarRowMenuTests.theLiveFolderSheetsIconIsTheFoldersAndChangesIt
- Picked live folder pages → Mark as Read or Mark as Unread for the pages that need it, Copy Link with one clean address on each line, and Add to Favorites. Unpin, Remove Pinned Pages, Add to Folder, Move to Tabs and Move to Space are never offered. A mixed pick counts only the real pins for the pin items, and the live pages stay in their feed.
  Test: SidebarRowMenuTests.aPickedLiveFolderPagesOfferReadCopyAndFavoritesButNoPinActions
  Test: SidebarRowMenuTests.aPickedLiveFolderPageReadActionUpdatesTheDot
  Test: SidebarRowMenuTests.aMixedLiveAndPinnedPickCountsOnlyRealPins
- One live folder page's own menu → unchanged: Mark as Read or Unread, Copy Link and Add to Favorites, never a pin action.
  Test: SidebarRowMenuTests.aSingleLiveFolderPageMenuIsUnchanged
- Copy Link on several picked live folder pages → each clean address on a line of its own, with the titles linked as rich text.
  Test: CleanLinkTests.bulkCopyWritesOneCleanLinkPerLine

## Pinned tabs as tiles
- Settings › Appearance › Pinned tabs as tiles, off by default → pinned pages are rows under the space's name.
  Test: AppearanceSwitchesTests.pinnedTabsAreRowsUntilTurnedOn
- On → the pinned pages in no folder are tiles under the favorites, in the same grid, a fine line between the two; folders and their pages stay rows. The choice is kept.
  Test: AppearanceSwitchesTests.onPagesOutsideFoldersAreTilesUnderTheFavorites
- The favorites look the same in every space, however many tiles the space has: each group fills the row by its own count, Favorites per row the most in a row.
  Test: AppearanceSwitchesTests.theFavoritesKeepTheirLookWhateverTheSpacesTiles
- The numbers on the Command key → the favorites only. Pinned tiles and pinned rows have no numbers.
  Test: SidebarCardDragTests.numbersShowOnFavoritesOnly
- A tile → a click opens it, × or a middle-click unloads it, and right-click has the pinned tab's menu.
  Test: AppearanceSwitchesTests.aTileOpensUnloadsAndHasThePinnedTabsMenu
- Drag a tile among the tiles → it moves among the pinned pages, in one ⌘Z; out of the grid it goes into a folder, among the tabs, into Favorites, onto a space or another window, as its row would.
  Test: AppearanceSwitchesTests.draggingATileReordersThePinnedPages
- A tile dropped at the top level of Pinned stays a tile. Dropped inside a folder or nested folder, at any gap, it becomes a pinned row at that gap.
  Test: SidebarCardDragTests.aCardStaysACardAtTheRootAndBecomesARowInsideAFolder
- A tile and a tab from another window land in this window's favorite grid or pinned-card grid at the line they show.
  Test: SidebarCardDragTests.cardsAndTabsMoveIntoAnotherWindowsGrids
- A favorite dropped above Old or below Docs → the line and the landing are the same gap.
  Test: SidebarCardDragTests.aFavoriteOverOldDrawsAndLandsAtTheSameGap
  Test: SidebarCardDragTests.aFavoriteBelowDocsDrawsAndLandsAboveB
- A card resting on a shut folder → the folder flashes twice and opens after 0.8 seconds.
  Test: SidebarCardDragTests.aCardOverAShutFolderFlashesTwiceThenOpensIt
- A drag swept quickly across shut folders → only the folder it rests on fills, then flashes twice and opens after 0.8 seconds. Rows crossed leave no fill behind.
  Test: SidebarCardDragTests.aFastSweepLightsOnlyTheFolderItStopsOn
- A drag that opens a shut folder then moves away → it closes again. Folders open before the drag stay open, and the drop's folder stays open.
  Test: SidebarCardDragTests.aFolderOpenedByTheDragClosesWhenThePointerLeavesIt
  Test: SidebarCardDragTests.aFolderAlreadyOpenStaysOpenWhenTheDragMovesOn
- A row dropped between tiles → pinned there, out of any folder; on a tile's middle, the two open side by side.
  Test: AppearanceSwitchesTests.aFoldersPageDroppedOnTheTilesIsPinnedThereOutOfItsFolder
- A favorite dropped between tiles → pinned there; it leaves Favorites.
  Test: AppearanceSwitchesTests.aFavoriteDroppedOnTheTilesIsPinnedThereAndLeavesFavorites
- A pinned split → one tile with its pages; with the pinned section folded, only the open tiles and the page you're on show.
  Test: AppearanceSwitchesTests.aPinnedSplitIsOneTileAndAFoldedSectionKeepsOnlyOpenOnes
- A slot between tiles → the place before that tile's first page among the pinned pages, or after the last tile.
  Test: AppearanceSwitchesTests.aTilesSlotIsAPlaceAmongThePinnedPages
- Show as Tile in a pinned page's menu → that page is a tile under the favorites, the setting on or off; Show as Row in a tile's menu → a row with its name again; one ⌘Z each. Pages never set follow the setting, and one you set keeps its choice when the setting is turned (#670).
  Test: AppearanceSwitchesTests.showAsTileMakesOnePinATileAndUndoes
  Test: AppearanceSwitchesTests.withTheSettingOnAPinSetAsARowStaysARow
- A page in a folder → always a row; its menu has neither Show as Tile nor Show as Row.
  Test: AppearanceSwitchesTests.aPageInAFolderIsNeverOfferedAsATile
- Some pinned pages tiles and the rest rows → ⌘1–⌘9 and ⌥⌘↓ count the favorites, then the tiles, then the rows.
  Test: AppearanceSwitchesTests.oneTileCountsAfterTheFavoritesBeforeTheRows
- A row dropped between tiles → it's a tile there; a tile dropped among the rows, in no folder → it's a row there; each one ⌘Z.
  Test: AppearanceSwitchesTests.aRowDroppedBetweenTilesBecomesATileInOneUndo
  Test: AppearanceSwitchesTests.aTileDroppedAmongTheRowsBecomesARowInOneUndo
- A page taken out of a folder, a favorite or a tab dropped among the rows → as the setting says, unless it was set to a tile, when it's a row.
  Test: AppearanceSwitchesTests.aPageOutOfAFolderFollowsTheSettingUnlessYouMadeItATile
- A pinned split → a tile or a row as one, whichever page's menu set it.
  Test: AppearanceSwitchesTests.aPinnedSplitIsATileOrARowAsOne

## Picking and moving cards
- ⌘-click a favorite or pinned-tile card → it marks; ⌘-click again unmarks it. ⇧-click marks every card from the anchor in grid order, a horizontal range included. ⇧-click the same fully marked range again clears it, and a partly marked range is completed. ⌘⇧-click adds the range and never clears it. A plain click clears the marks and opens the card.
  Test: CardSelectionTests.aCommandClickPicksAFavoriteCard
  Test: CardSelectionTests.aCommandClickTogglesAFavoriteCardOff
  Test: CardSelectionTests.aShiftClickPicksAHorizontalRangeOfFavoriteCards
  Test: CardSelectionTests.aShiftClickPicksEveryCardBetweenRows
  Test: CardSelectionTests.shiftClickingAMarkedRangeAgainClearsIt
  Test: CardSelectionTests.shiftClickingAPartlyMarkedRangeCompletesIt
  Test: CardSelectionTests.shiftClickingTheSameRangeTwiceLeavesNoCardMarked
  Test: CardSelectionTests.commandShiftClickingAMarkedRangeStaysAdditive
  Test: CardSelectionTests.aNewShiftClickAfterClearingStartsFromTheSameAnchor
  Test: CardSelectionTests.aPlainClickClearsCardPicksAndOpens
- Favorites, pinned tiles and list rows → pick into one set. Selecting in one grid keeps the other grid's cards and the picked rows; a click outside the grids clears the cards, and Esc clears both.
  Test: CardSelectionTests.favoritesAndPinnedTilesPickTogether
  Test: CardSelectionTests.aCardClickKeepsThePickedRows
  Test: PickedRowsToCardGridsTests.favoritesAndPinnedTilesAndATabLandOnTheTileRow
- A picked card set → drags as one stack, in grid order; a pinned split or tile group is one card. Reordered in its grid, it moves as one change. A tile's middle offers a split only to a single card; a set takes the near-side gap and lands as separate cards.
  Test: CardSetDragTests.aMultiFavoriteSetShowsNoSplitOnATile
  Test: CardSetDragTests.aPickedPinnedTileSetNeverOffersASplit
  Test: CardSetDragTests.aPickedFavoriteSetDragsAsOneStack
  Test: CardSetDragTests.aPickedPinnedTileSetDragsAsOneStack
  Test: CardSetDragTests.aPinnedSplitCountsAsOneCard
- A picked card set onto the pinned rows, the Tabs or another window's grids → every item lands in order, one profile question and one ⌘Z. A private window refuses the set.
  Test: CardSetDragTests.pickedCardsLandOnPinnedRowsAsOneUndo
  Test: CardSetDragTests.pickedCardsBecomeTabsInOrder
  Test: CardSetDragTests.pickedCardsMoveToAnotherWindowsFavorites
  Test: CardSetDragTests.pickedTilesMoveToAnotherWindowsPinnedTiles
  Test: CardSetDragTests.pickedCardsAcrossProfilesAskOnceAndUndoOnce
  Test: CardSetDragTests.aPrivateWindowNeitherTakesNorGivesPickedCards
- A list row and a card → pick into one set. A tab stays a tab and a card keeps its card identity; both land on the tiles in order, one profile question and one ⌘Z.
  Test: PickedRowsToCardGridsTests.aTabAndAFavoriteCardPickTogether
  Test: PickedRowsToCardGridsTests.aPickedTabAndFavoriteCardLandOnTheTileRowInOrder
  Test: PickedRowsToCardGridsTests.aPickedTabAndFavoriteAskOneProfileQuestion
  Test: PickedRowsToCardGridsTests.aPickedTabAndFavoriteTakeOneUndo
  Test: PickedRowsToCardGridsTests.aPrivateWindowRefusesTheMixedTabAndFavoriteSet
- Esc or a click outside the grids → the card picks go, and Esc lets the row picks go too.
  Test: CardSelectionTests.escClearsCardPicks
  Test: CardSelectionTests.escClearsBothTheCardAndTheRowPicks
- Picked tabs or pinned rows onto another window's Favorites or pinned tiles → every item becomes a card there, in order, one undo in both windows.
  Test: PickedRowsToCardGridsTests.pickedTabsBecomeFavoritesInAnotherWindow
  Test: PickedRowsToCardGridsTests.pickedTabsLandOnAnotherWindowsTileRow
  Test: PickedRowsToCardGridsTests.pickedPinnedRowsLandOnAnotherWindowsTileRow
  Test: PickedRowsToCardGridsTests.aPickedSetOnAnotherWindowsTileRowTakesOneUndo
