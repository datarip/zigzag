import AppKit

/// What follows the pointer while a row or tile is dragged, the same in the sidebar's list, the favorites grid and
/// Settings: the item itself stays in its place, faint, and this see-through copy of it is carried, turning solid as it
/// lands on its new place. A copy can have a second shape it turns into over somewhere else (a favorite over the tab
/// list becomes the row it would be there).
@MainActor
final class CarriedCopy {
    /// How solid the copy is while carried: enough to read, light enough to see the line or row under it.
    static let opacity: CGFloat = 0.7
    /// How faint the item stays in its place meanwhile.
    static let faint: CGFloat = 0.35

    private let panel: NSPanel
    private let card = NSView()
    private let picture = NSImageView()
    private let alternate: NSView?
    private let size: NSSize, grab: NSPoint
    private let alternateSize: NSSize, alternateGrab: NSPoint
    private let radius: CGFloat, alternateRadius: CGFloat
    /// The panel fits either shape with room for the shadow; the pointer stays at this spot in it.
    private let anchor: NSPoint
    /// Where the panel was last put: the next follow to the same place does nothing.
    private var origin: NSPoint?
    /// The pointer's last place on screen, so a lead change moves the copy at once.
    private var lastPointer: NSPoint?
    /// How far the card sits from the pointer vertically, so its top lands at the pointer.
    private var lead: CGFloat = 0
    /// How far the card sits to the right of the pointer, so the line's indent shows to its left and the card stays on
    /// screen. Fixed for the whole drag: the card never chases the line's level.
    private var rightLead: CGFloat = 0
    /// Enough to keep the card clear of the line's start and the left edge at every level.
    static let rightLeadDistance: CGFloat = 60
    /// The deck behind a picked set, and its count.
    private var stackBacks: [NSView] = []
    private var stackBadge: NSTextField?
    /// The badge's width, read from its text once: laying it out again for a row or a card shape must not grow it.
    private var stackBadgeWidth: CGFloat = 0
    #if DEBUG
    /// What the deck's count says, read by a test against what moved.
    private let stack: Stack?
    var stackTotal: Int? { stack?.total }
    var debugStackBadgeFrame: NSRect? { stackBadge?.frame }
    var debugLead: CGFloat { lead }
    #endif
    /// Room around the card in its panel: enough for the shadow and for the card's right lead.
    private static let margin: CGFloat = 40

    /// A copy of `view`, held where the pointer pressed it (a point on screen). `ground`: drawn under the picture, for
    /// rows that are see-through on the sidebar. `alternate`: the second shape, the pointer holding it at `grab`.
    convenience init(of view: NSView, picture image: NSImage?, grabbedAt screenPoint: NSPoint, ground: NSColor?, radius: CGFloat,
                     stack: Stack? = nil,
                     alternate: (view: NSView, size: NSSize, grab: NSPoint, radius: CGFloat)? = nil) {
        let rect = view.window?.convertToScreen(view.convert(view.bounds, to: nil)) ?? .zero
        self.init(picture: image, size: rect.size, grab: NSPoint(x: screenPoint.x - rect.minX, y: screenPoint.y - rect.minY),
                  at: screenPoint, appearance: view.effectiveAppearance, ground: ground, radius: radius, stack: stack,
                  alternate: alternate)
    }

    /// How many items a picked set holds: every row and every tab carried with it.
    struct Stack {
        let total: Int
    }

    /// A copy of something not shown at this size (a pane's page, small): `image` at `size`, the pointer holding it at
    /// `grab` (from its bottom-left corner), now at `screenPoint`.
    init(picture image: NSImage?, size: NSSize, grab: NSPoint, at screenPoint: NSPoint, appearance: NSAppearance, ground: NSColor?,
         radius: CGFloat, stack: Stack? = nil,
         alternate: (view: NSView, size: NSSize, grab: NSPoint, radius: CGFloat)? = nil) {
        self.size = size
        self.grab = grab
        #if DEBUG
        self.stack = stack
        #endif
        self.alternate = alternate?.view
        alternateSize = alternate?.size ?? size
        alternateGrab = alternate?.grab ?? grab
        self.radius = radius
        alternateRadius = alternate?.radius ?? radius
        let m = Self.margin
        anchor = NSPoint(x: m + max(grab.x, alternateGrab.x), y: m + max(grab.y, alternateGrab.y))
        let width = anchor.x + max(size.width - grab.x, alternateSize.width - alternateGrab.x) + m
        let height = anchor.y + max(size.height - grab.y, alternateSize.height - alternateGrab.y) + m
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.setSeeThrough(shadow: false)
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.appearance = appearance
        let content = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        content.wantsLayer = true
        panel.contentView = content

        card.wantsLayer = true
        card.layer?.cornerRadius = radius
        card.layer?.cornerCurve = .continuous
        card.layer?.shadowColor = NSColor.black.cgColor
        card.layer?.shadowOpacity = 0.18
        card.layer?.shadowRadius = 8
        card.layer?.shadowOffset = CGSize(width: 0, height: -3)
        var fill: CGColor?
        appearance.performAsCurrentDrawingAppearance { fill = ground?.cgColor }
        card.layer?.backgroundColor = fill
        content.addSubview(card)
        picture.image = image
        picture.imageScaling = .scaleNone
        picture.autoresizingMask = [.width, .height]
        if let alternate = alternate?.view {
            alternate.autoresizingMask = [.width, .height]
            alternate.alphaValue = 0
            card.addSubview(alternate)
        }
        card.addSubview(picture)
        card.frame = frame(alternate: false)
        picture.frame = card.bounds
        alternate?.view.frame = card.bounds
        if let stack, stack.total >= 1 { showStack(stack, in: content, fill: fill) }
        updateShadow()
        follow(screenPoint)
    }

    /// Draws the rest of a picked set behind the top card: up to two more cards, and the count of every item in it.
    private func showStack(_ stack: Stack, in content: NSView, fill: CGColor?) {
        if stack.total > 1 {
            for _ in (1...min(2, stack.total - 1)).reversed() {
                let back = NSView()
                back.wantsLayer = true
                back.layer?.cornerCurve = .continuous
                back.layer?.backgroundColor = fill?.copy(alpha: 0.65) ?? NSColor.windowBackgroundColor.withAlphaComponent(0.65).cgColor
                back.layer?.borderWidth = 1
                back.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
                content.addSubview(back, positioned: .below, relativeTo: card)
                stackBacks.append(back)
            }
        }
        let text = Self.stackText(for: stack)
        let badge = NSTextField(labelWithString: text)
        badge.font = .systemFont(ofSize: 11, weight: .semibold)
        badge.textColor = .white
        badge.alignment = .center
        badge.wantsLayer = true
        badge.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
        badge.layer?.cornerRadius = 7
        badge.sizeToFit()
        // One width for every count up to three digits, and the same on a row and a card.
        stackBadgeWidth = max(40, badge.frame.width + 12)
        content.addSubview(badge, positioned: .above, relativeTo: card)
        stackBadge = badge
        layoutStack(card.frame)
    }

    /// The count a carried set's badge shows: the total number of items, and nothing else. The digits are not
    /// translated, so no language needs a noun or a plural for them.
    static func stackText(for stack: Stack) -> String {
        String(stack.total)
    }

    /// Puts the deck and the count around the top card's current shape, so they follow a row-shaped set too.
    private func layoutStack(_ frame: NSRect) {
        for (i, back) in stackBacks.enumerated() {
            let step = stackBacks.count - i
            back.frame = frame.insetBy(dx: CGFloat(step) * 3, dy: 0)
                .offsetBy(dx: -CGFloat(step) * 4, dy: CGFloat(step) * 4)
            back.layer?.cornerRadius = showsAlternate ? alternateRadius : radius
        }
        guard let badge = stackBadge else { return }
        let width = stackBadgeWidth > 0 ? stackBadgeWidth : max(40, badge.frame.width + 12)
        badge.frame = NSRect(x: frame.maxX - width - 6, y: frame.minY + 5, width: width, height: 16)
    }

    /// A newer picture of the same thing, clipped to the copy's corners (a page's, taken once the drag began).
    func show(picture image: NSImage?) {
        picture.wantsLayer = true
        picture.layer?.cornerRadius = radius
        picture.layer?.cornerCurve = .continuous
        picture.layer?.masksToBounds = true
        picture.image = image
    }

    /// The item as it looks, from its layers.
    static func picture(of view: NSView) -> NSImage? {
        guard let layer = view.layer else { return nil }
        let scale = view.window?.backingScaleFactor ?? 2
        let size = view.bounds.size
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        let cg = context.cgContext
        cg.scaleBy(x: scale, y: scale)
        // Layers draw flipped against the bitmap.
        cg.translateBy(x: 0, y: size.height)
        cg.scaleBy(x: 1, y: -1)
        layer.render(in: cg)
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        return image
    }

    /// A wheel or trackpad scroll that pressed the drag into being. It is applied once inside the drag's loop, so the
    /// list moves on the scroll that started it instead of waiting for the next one.
    static var startingScroll: NSEvent?

    /// Follows the pointer through a drag in `window` until it's let go, calling `moved` for every step, every
    /// scroll, and the release. Returns the release, or nil when Esc called the drag off.
    static func track(in window: NSWindow, _ moved: (NSEvent) -> Void) -> NSEvent? {
        var result: NSEvent?
        window.trackEvents(matching: [.leftMouseDragged, .leftMouseUp, .keyDown, .scrollWheel], timeout: .infinity, mode: .eventTracking) { event, stop in
            guard let event else { return }
            switch event.type {
            case .keyDown:
                // Esc: nothing changes. Other keys wait.
                guard event.keyCode == 53 else { return }
                stop.pointee = true
            case .leftMouseUp:
                moved(event)
                result = event
                stop.pointee = true
            default:
                moved(event)
            }
        }
        return result
    }

    /// Runs a drag in `window`: `moved` for every step and for the release, then `ended` with the release, or nil when
    /// it was called off. By the mouse it's `track`'s loop, over before this returns; picked up by a finger
    /// (`TouchCarry.starting`), the finger drives the same steps and this returns at once. `tracking` stands in for
    /// the mouse's loop in tests.
    static func carry(in window: NSWindow, tracking: @MainActor (NSWindow, (NSEvent) -> Void) -> NSEvent? = track(in:_:),
                      moved: @escaping (NSEvent) -> Void, ended: @escaping (NSEvent?) -> Void) {
        // The scroll that started the drag is its first step: the list moves now, not one event later.
        if let first = startingScroll {
            startingScroll = nil
            moved(first)
        }
        if let touch = TouchCarry.starting {
            TouchCarry.starting = nil
            touch.attach(to: window, moved: moved, ended: ended)
            return
        }
        ended(tracking(window, moved))
    }

    private func frame(alternate: Bool) -> NSRect {
        let size = alternate ? alternateSize : self.size, grab = alternate ? alternateGrab : self.grab
        return NSRect(x: anchor.x - grab.x, y: anchor.y - grab.y, width: size.width, height: size.height)
    }

    /// Picked up: it comes off the item and turns see-through.
    func lift() {
        // Picked up by a move already past the press: it starts under the pointer there, not where the press was, so
        // it never jumps to catch up on the next move.
        if let event = NSApp.currentEvent, event.type == .leftMouseDragged, let window = event.window {
            follow(window.convertPoint(toScreen: event.locationInWindow))
        }
        panel.alphaValue = 1
        panel.orderFront(nil)
        Tokens.Motion.animate(Tokens.Motion.feedback) { self.panel.animator().alphaValue = Self.opacity }
    }

    /// Keeps the pointer where it holds the copy, with the card's lead. A move to where the panel already sits is no move.
    func follow(_ screenPoint: NSPoint) {
        lastPointer = screenPoint
        let target = NSPoint(x: screenPoint.x - anchor.x + rightLead, y: screenPoint.y - anchor.y + lead)
        guard origin != target else { return }
        origin = target
        panel.setFrameOrigin(target)
    }

    /// The card and the deck behind a picked set, on screen, where they show now.
    var visibleCardFrame: NSRect {
        var frame = card.frame
        for back in stackBacks { frame = frame.union(back.frame) }
        return frame.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
    }

    /// Puts the card's top at the pointer and its left a fixed distance to the right. The line's indent shows to its
    /// left and the card stays fully on screen. Set once per drag: the card then moves at the pointer's own step.
    func hangClearOfLine() {
        guard let pointer = lastPointer else { return }
        // The card as the pointer would hold it with no leads, so a second call lands on the same answer.
        let card = visibleCardFrame.offsetBy(dx: -rightLead, dy: -lead)
        lead = pointer.y - card.maxY
        rightLead = Self.rightLeadDistance
        follow(pointer)
    }

    /// Shows the second shape (true) or the item's own.
    var showsAlternate = false {
        didSet {
            guard showsAlternate != oldValue, let alternate else { return }
            let target = frame(alternate: showsAlternate)
            layoutStack(target)
            Tokens.Motion.animate(Tokens.Motion.change, moves: true) {
                self.card.animator().frame = target
                alternate.animator().alphaValue = self.showsAlternate ? 1 : 0
                self.picture.animator().alphaValue = self.showsAlternate ? 0 : 1
                self.card.layer?.cornerRadius = self.showsAlternate ? self.alternateRadius : self.radius
            }
            updateShadow(for: target)
        }
    }

    private func updateShadow(for frame: NSRect? = nil) {
        let size = (frame ?? card.frame).size
        let radius = showsAlternate ? alternateRadius : self.radius
        card.layer?.shadowPath = CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    /// Lets go: glides onto `view` (the item in its new place), turning solid as it lands, while the view waits
    /// unseen under it. Without a view on screen to land on (it went to another space, window or kind of place), it
    /// fades where it is.
    func land(on view: NSView?, completion: (@MainActor () -> Void)? = nil) {
        let panel = self.panel
        origin = nil
        guard let view, let window = view.window, window.isVisible, !view.isHiddenOrHasHiddenAncestor else {
            Tokens.Motion.animate(Tokens.Motion.feedback, { panel.animator().alphaValue = 0 }, completion: {
                panel.orderOut(nil)
                completion?()
            })
            return
        }
        // Whatever the drop changed (a favorite's new row, a row's new place) settles first, so it flies to where the
        // item really ends up instead of to where it was a moment before and then dropping with the layout.
        window.contentView?.layoutSubtreeIfNeeded()
        let rect = window.convertToScreen(view.convert(view.bounds, to: nil))
        let card = card.frame
        let target = NSRect(x: rect.minX - card.minX, y: rect.minY - card.minY, width: panel.frame.width, height: panel.frame.height)
        view.alphaValue = 0
        Tokens.Motion.animate(Tokens.Motion.snappy, moves: true, {
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }, completion: {
            // Only if nothing else has set it since: picked up again mid-landing, the row stays faint for that drag.
            if view.alphaValue == 0 { view.alphaValue = 1 }
            panel.orderOut(nil)
            completion?()
        })
    }
}
