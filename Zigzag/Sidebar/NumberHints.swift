import AppKit

/// ⌘1–⌘9 count the favorites as the grid shows them, one place per favorite card. Pinned tiles, folders, pinned
/// rows and tabs have no numbers.
enum TabNumbers {
    /// Where a number goes among `count` favorites: 1 through `count` to their own place. A number past the last
    /// favorite goes nowhere, whether it has one digit or more.
    static func index(for number: Int, count: Int) -> Int? {
        guard count > 0, number >= 1, number <= count else { return nil }
        return number - 1
    }

    /// Every favorite's own number: 1 upward with no cap.
    static func labels(count: Int) -> [Int?] {
        (0..<max(0, count)).map { $0 + 1 }
    }
}

/// The digits typed while the favorite numbers are up. A number grows digit by digit until the next digit could not
/// make a favorite's place (`number * 10 > count`), until `wait` passes with no digit, or until ⌘ is let go. Zero only
/// continues a number; on its own it starts nothing.
struct NumberEntry {
    /// How long a number waits for another digit before it goes.
    static let wait: TimeInterval = 0.35

    /// What a digit did: started or grew a number and waits, went at once, was cleared as no place, or was ignored.
    enum Outcome: Equatable {
        case none, pending, selected(Int), cleared
    }

    private(set) var number: Int?
    private(set) var dueAt: TimeInterval?
    private var places = 0

    var isPending: Bool { number != nil }

    /// A digit typed at `time` while `count` favorites show. 1 to 9 start a number; 0 only continues one.
    mutating func press(_ digit: Int, count: Int, at time: TimeInterval) -> Outcome {
        guard (0...9).contains(digit) else { return .none }
        // A digit after the wait went by starts afresh, as the timer would have ended the old number.
        if let dueAt, time >= dueAt { clear() }
        if number == nil, digit == 0 { return .none }
        places = count
        let next = (number ?? 0) * 10 + digit
        guard next * 10 <= count else {
            clear()
            return next <= count ? .selected(next) : .cleared
        }
        number = next
        dueAt = time + Self.wait
        return .pending
    }

    /// The number when its wait is over, else nil.
    mutating func resolve(at time: TimeInterval) -> Int? {
        guard let number, let dueAt, time >= dueAt else { return nil }
        let places = self.places
        clear()
        return number <= places ? number : nil
    }

    /// ⌘ let go: the number waits no longer.
    mutating func release() -> Int? {
        guard let number else { return nil }
        let places = self.places
        clear()
        return number <= places ? number : nil
    }

    mutating func clear() {
        number = nil
        dueAt = nil
        places = 0
    }
}

/// ⌃1–⌃9 count the spaces in their order along the bottom of the sidebar: each number goes to its own space, ⌃9 to the
/// ninth, and a number with no space goes nowhere.
enum SpaceNumbers {
    static func index(for number: Int, count: Int) -> Int? {
        guard (1...9).contains(number), number <= count else { return nil }
        return number - 1
    }

    /// The number each space shows while ⌃ is held: the first nine theirs, none past them.
    static func labels(count: Int) -> [Int?] {
        (0..<max(0, count)).map { $0 < 9 ? $0 + 1 : nil }
    }
}

/// When holding a modifier has gone on long enough to show the numbers it goes with, as Safari does for ⌘: that
/// modifier alone, held `delay` with no key pressed and nothing clicked meanwhile. Anything else on the way (another
/// modifier, a key, a click) spoils it until every modifier is let go, so typing ⌘T, ⌘W, ⌃Tab or ⌃1 quickly never
/// shows them.
struct ModifierHold {
    static let delay: TimeInterval = 0.5
    static let modifiers: NSEvent.ModifierFlags = [.command, .shift, .option, .control, .function]

    /// The one modifier this hold waits for: ⌘ for the tabs' numbers, ⌃ for the spaces'.
    let modifier: NSEvent.ModifierFlags
    /// When the modifier alone went down, while it's still held and nothing else has happened.
    private var since: TimeInterval?
    private var spoiled = false

    init(_ modifier: NSEvent.ModifierFlags) { self.modifier = modifier }

    /// The modifiers held changed.
    mutating func modifiersChanged(to flags: NSEvent.ModifierFlags, at time: TimeInterval) {
        let held = flags.intersection(Self.modifiers)
        if held.isEmpty {
            spoiled = false
            since = nil
        } else if held == modifier, !spoiled {
            if since == nil { since = time }
        } else {
            spoiled = true
            since = nil
        }
    }

    /// A key, a click or a scroll, or the window going to the back: no numbers until the modifier is pressed afresh.
    mutating func interrupted(holding flags: NSEvent.ModifierFlags) {
        since = nil
        spoiled = !flags.intersection(Self.modifiers).isEmpty
    }

    /// Whether these flags are the modifier alone, as the hold wants them.
    func isAlone(_ flags: NSEvent.ModifierFlags) -> Bool { flags.intersection(Self.modifiers) == modifier }

    /// When the numbers are due, while the modifier alone is held.
    var dueAt: TimeInterval? { since.map { $0 + Self.delay } }
    func isDue(at time: TimeInterval) -> Bool { dueAt.map { time >= $0 - 0.001 } ?? false }
}

/// The number a place answers to while ⌘ is held, written as the menus write it ("⌘1") on a small quiet key: the
/// space key's face and hairline, in the row's own muted ink. In a favorite's corner it's the digit alone. Never takes
/// clicks; VoiceOver has the menu items.
final class NumberHintView: NSView {
    static let height: CGFloat = 16
    private let label = Label("", font: Tokens.Font.figures(Tokens.TypeSize.small, weight: .semibold))

    var number = 0 { didSet { refreshText() } }
    var showsCommand = true { didSet { if oldValue != showsCommand { refreshText() } } }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Tokens.Radius.small
        layer?.cornerCurve = .continuous
        layer?.borderWidth = Tokens.Metric.hairline
        label.alignment = .center
        addSubview(label)
        setAccessibilityElement(false)
        alphaValue = 0
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// "⌘1" as the menus write it; the digit alone when there's no room for both.
    static func text(_ number: Int, command: Bool) -> String { command ? "⌘\(number)" : "\(number)" }

    /// How wide the key is: its text with a little room each side, never narrower than it is tall.
    var width: CGFloat {
        let ink = ceil((Self.text(number, command: showsCommand) as NSString).size(withAttributes: [.font: label.font ?? Tokens.Font.small()]).width)
        return max(Self.height, ink + Tokens.Space.x1 * 2)
    }

    private func refreshText() {
        label.stringValue = Self.text(number, command: showsCommand)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        label.frame = NSRect(x: -Label.inset, y: label.centeredY(in: bounds.height), width: bounds.width + Label.inset * 2, height: label.lineHeight)
        refreshColors()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshColors()
    }

    func refreshColors() {
        label.textColor = Brand.Theme.for(self).quietInk
        Tokens.Motion.withoutAnimation {
            layer?.backgroundColor = cgColor(Tokens.Chrome.key)
            layer?.borderColor = cgColor(Tokens.Chrome.keyEdge)
        }
    }

    /// Shown with a short soft fade (with Reduce Motion too, as fades do), gone at once: the moment ⌘ is let go, the
    /// place is yours again.
    func show(_ shown: Bool) {
        if shown {
            refreshColors()
            Tokens.Motion.animate(Tokens.Motion.change, evenFromKeyboard: true) { self.animator().alphaValue = 1 }
        } else {
            layer?.removeAllAnimations()
            alphaValue = 0
        }
    }
}

/// Holding ⌘ a moment shows, on each favorite, the number that goes to it with ⌘, as Safari does with its tabs;
/// holding ⌃ shows, on each space key, the number that goes to it with ⌃. Their own number keys keep them up;
/// letting go, any other key, a click, a scroll or the window going to the back hides them at once.
final class NumberHints {
    /// The favorites' numbers with ⌘, the spaces' with ⌃: each waits on its own hold, and only one is ever held alone.
    private enum Kind: CaseIterable {
        case tabs, spaces
        var modifier: NSEvent.ModifierFlags { self == .tabs ? .command : .control }
    }

    private weak var controller: BrowserWindowController?
    private var holds = Dictionary(uniqueKeysWithValues: Kind.allCases.map { ($0, ModifierHold($0.modifier)) })
    private var timers: [Kind: Timer] = [:]
    /// The number being typed while the favorites' numbers show, and the wait that ends it.
    private var entry = NumberEntry()
    private var entryTimer: Timer?
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    private(set) var isShown = false
    private(set) var areSpacesShown = false

    init(controller: BrowserWindowController) {
        self.controller = controller
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .magnify, .swipe]) { [weak self] event in
            let swallowed = MainActor.assumeIsolated { self?.handle(event) ?? false }
            return swallowed ? nil : event
        }
        let center = NotificationCenter.default
        let away: [(Notification.Name, Any?)] = [(NSWindow.didResignKeyNotification, controller.window), (NSApplication.didResignActiveNotification, nil)]
        for (name, object) in away {
            observers.append(center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.interrupt() }
            })
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        timers.values.forEach { $0.invalidate() }
        timers = [:]
        entryTimer?.invalidate()
        entryTimer = nil
        entry.clear()
        hide()
        hideSpaces()
    }

    /// The event, or true when the favorite numbers take the digit for themselves.
    private func handle(_ event: NSEvent) -> Bool {
        if event.type == .flagsChanged {
            for kind in Kind.allCases {
                holds[kind]?.modifiersChanged(to: event.modifierFlags, at: event.timestamp)
                if let due = holds[kind]?.dueAt {
                    if timers[kind] == nil { schedule(kind, after: max(0, due - ProcessInfo.processInfo.systemUptime)) }
                } else {
                    timers.removeValue(forKey: kind)?.invalidate()
                    if kind == .tabs { finishEntry(onRelease: !event.modifierFlags.contains(.command)) }
                    hide(kind)
                }
            }
            return false
        }
        if takesDigit(event) {
            typeDigit(event)
            return true
        }
        if keepsShown(for: event) {
            // The favorites under the numbers can change with it: they follow.
            DispatchQueue.main.async { [weak self] in self?.placesChanged() }
        } else {
            interrupt(holding: event.modifierFlags)
        }
        return false
    }

    /// The number row's keys, 1 to 9, wherever the layout puts its characters.
    nonisolated static let numberKeys: Set<UInt16> = [18, 19, 20, 21, 23, 22, 26, 28, 25]
    /// The same keys in order, so a key code gives its digit.
    private nonisolated static let orderedNumberKeys: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
    /// The number row's 0, which only continues a favorite's number.
    nonisolated static let zeroKey: UInt16 = 29

    /// A digit typed while the favorite numbers are up and ⌘ is held: it builds the number here, not in the menu.
    private func takesDigit(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, isShown, event.modifierFlags.intersection(ModifierHold.modifiers) == .command else { return false }
        return Self.numberKeys.contains(event.keyCode) || event.keyCode == Self.zeroKey
    }

    /// The digit under a key code, 0 to 9.
    static func digit(for keyCode: UInt16) -> Int? {
        if keyCode == zeroKey { return 0 }
        guard let index = Self.orderedNumberKeys.firstIndex(of: keyCode) else { return nil }
        return index + 1
    }

    private func typeDigit(_ event: NSEvent) {
        guard let digit = Self.digit(for: event.keyCode), let controller else { return }
        let count = Library.shared.favoriteTiles(in: controller.tabManager.profile.id).count
        switch entry.press(digit, count: count, at: event.timestamp) {
        case .selected(let number): controller.selectPlace(number: number)
        case .pending: scheduleEntry(after: (entry.dueAt ?? event.timestamp) - ProcessInfo.processInfo.systemUptime)
        case .none, .cleared: break
        }
    }

    /// The wait after a digit: the number goes then, while ⌘ is still held and the numbers still show.
    private func scheduleEntry(after delay: TimeInterval) {
        entryTimer?.invalidate()
        entryTimer = Timer.scheduledTimer(withTimeInterval: max(0, delay), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.entryTimer = nil
                guard self.isShown, NSEvent.modifierFlags.contains(.command),
                      let number = self.entry.resolve(at: ProcessInfo.processInfo.systemUptime) else { return }
                self.controller?.selectPlace(number: number)
            }
        }
    }

    /// ⌘ let go: a number still waiting goes to its favorite.
    private func finishEntry(onRelease released: Bool) {
        entryTimer?.invalidate()
        entryTimer = nil
        guard released, let number = entry.release() else { entry.clear(); return }
        controller?.selectPlace(number: number)
    }

    /// ⌘1–⌘9 with the tabs' numbers up, or ⌃1–⌃9 with the spaces': the key the numbers are for, so they stay while
    /// the modifier is still held, as you go on to the next.
    private func keepsShown(for event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        return Self.keepsShown(keyCode: event.keyCode, flags: event.modifierFlags, tabsShown: isShown, spacesShown: areSpacesShown)
    }

    static func keepsShown(keyCode: UInt16, flags: NSEvent.ModifierFlags, tabsShown: Bool, spacesShown: Bool) -> Bool {
        let tabsKey = numberKeys.contains(keyCode) || keyCode == zeroKey
        let spacesKey = numberKeys.contains(keyCode)
        guard tabsKey || spacesKey else { return false }
        let held = flags.intersection(ModifierHold.modifiers)
        return (tabsShown && tabsKey && held == .command) || (spacesShown && spacesKey && held == .control)
    }

    private func interrupt(holding flags: NSEvent.ModifierFlags = NSEvent.modifierFlags) {
        for kind in Kind.allCases {
            holds[kind]?.interrupted(holding: flags)
            timers.removeValue(forKey: kind)?.invalidate()
            hide(kind)
        }
        resetEntry()
    }

    private func schedule(_ kind: Kind, after delay: TimeInterval) {
        timers[kind] = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.timers[kind] = nil
                // Still held: no release slipped by unseen (a menu open, another app in front).
                guard let hold = self.holds[kind], hold.isDue(at: ProcessInfo.processInfo.systemUptime),
                      hold.isAlone(NSEvent.modifierFlags) else { return }
                switch kind {
                case .tabs: self.show()
                case .spaces: self.showSpaces()
                }
            }
        }
    }

    private func hide(_ kind: Kind) {
        switch kind {
        case .tabs: hide()
        case .spaces: hideSpaces()
        }
    }

    /// Only in the window you're in, while its sidebar is on screen (slid out, when it's hidden) and nothing sits over
    /// it. In the tab overview the numbers pick its cards instead, so there are none in the sidebar then.
    /// `focused`: false skips the window being the one you're in (debug builds drive it from outside).
    private func canShow(focused: Bool) -> Bool {
        guard let controller, let window = controller.window, window.attachedSheet == nil, !controller.desk.isVisible else { return false }
        if focused, !window.isKeyWindow || !NSApp.isActive { return false }
        // Not on the folded column's tiles (#737).
        return controller.root.showsWholeSidebar || controller.root.isSidebarFloatingVisible
    }

    /// As for the tabs' numbers, and only while there are space keys to show them on (more than one space, not in a
    /// private window), with no switcher or command bar up: the space switcher lists its own ⌃ numbers.
    private func canShowSpaces(focused: Bool) -> Bool {
        guard canShow(focused: focused), let controller, controller.sidebar.hasSpaceKeys,
              !controller.switcher.isActive, !controller.spaceSwitcher.isActive, !controller.commandBar.isVisible else { return false }
        return true
    }

    func show(force: Bool = false) {
        guard let controller, force || canShow(focused: true) else { return }
        if !isShown { resetEntry() }
        // Numbers belong to the favorites only: pinned cards, folders, pinned rows and tabs show none.
        let favorites = Library.shared.favoriteTiles(in: controller.tabManager.profile.id).map(\.0.id)
        let labels = TabNumbers.labels(count: favorites.count)
        var numbers: [UUID: Int] = [:]
        for (i, id) in favorites.enumerated() { if let n = labels[i] { numbers[id] = n } }
        controller.sidebar.favorites.showNumbers(numbers)
        controller.sidebar.pinnedTiles.showNumbers([:])
        controller.sidebar.list.showNumbers([:])
        isShown = true
    }

    func showSpaces(force: Bool = false) {
        guard let controller, force || canShowSpaces(focused: true) else { return }
        controller.sidebar.showsSpaceNumbers = true
        areSpacesShown = true
    }

    #if DEBUG
    /// As holding ⌘ would show them, whether or not the window is in front.
    func debugShow() { if canShow(focused: false) { show(force: true) } }
    /// As holding ⌃ would show them, whether or not the window is in front.
    func debugShowSpaces() { if canShowSpaces(focused: false) { showSpaces(force: true) } }
    #endif

    func hide() {
        guard isShown, let controller else { return }
        isShown = false
        resetEntry()
        controller.sidebar.favorites.showNumbers([:])
        controller.sidebar.pinnedTiles.showNumbers([:])
        controller.sidebar.list.showNumbers([:])
    }

    /// The typed number goes with the numbers: nothing waits behind them.
    private func resetEntry() {
        entryTimer?.invalidate()
        entryTimer = nil
        entry.clear()
    }

    func hideSpaces() {
        guard areSpacesShown, let controller else { return }
        areSpacesShown = false
        controller.sidebar.showsSpaceNumbers = false
    }

    /// The list or the favorites changed under the numbers (a page closed on its own): they follow. The space keys
    /// follow on their own.
    func placesChanged() {
        if isShown { show(force: true) }
    }
}
