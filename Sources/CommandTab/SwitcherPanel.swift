import AppKit
import QuartzCore

@MainActor
final class SwitcherPanel {
    struct Item {
        let name: String
        let title: String
        let icon: NSImage?
    }

    private let panel: NSPanel
    private let backdrop = Backdrop()
    private var displayFrame: NSRect = .zero
    private var tiles: [Int: Tile] = [:]
    private let fade = Fade()
    var onPick: ((Int) -> Void)?

    convenience init() {
        self.init(panel: NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: true))
    }

    init(panel: NSPanel) {
        self.panel = panel
        panel.contentView = backdrop
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    // Freeze the display for this gesture, even if the pointer crosses screens.
    func beginGesture() {
        if panel.isVisible || fade.direction != nil { hide() }
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        displayFrame = screen?.visibleFrame ?? .zero
    }

    /// Returns true only when a new selection panel appeared.
    @discardableResult
    func show(count: Int, selected: Int, itemAt: (Int) -> Item) -> Bool {
        guard let layout = PanelLayout(count: count, selected: selected, available: displayFrame.size)
        else { return false }
        let firstPresentation = !panel.isVisible
        panel.ignoresMouseEvents = false
        resize(to: layout.size)
        // A snapshot is immutable until release. Only fetch icons for new visible
        // indices, including when one row scrolls into view on a crowded desktop.
        for index in tiles.keys where !layout.visible.contains(index) {
            tiles.removeValue(forKey: index)?.removeFromSuperview()
        }
        for index in layout.visible {
            let tile: Tile
            if let cached = tiles[index] {
                tile = cached
            } else {
                tile = Tile(item: itemAt(index))
                tile.onPick = { [weak self] clicked in
                    guard let self, self.tiles[index] === clicked,
                          self.panel.isVisible, self.fade.direction != .leaving else { return }
                    for (id, tile) in self.tiles { tile.selected = id == index }
                    self.onPick?(index)
                }
                tiles[index] = tile
                backdrop.cards.addSubview(tile)
            }
            let frame = layout.frame(for: index)
            if tile.frame != frame {
                tile.frame = frame
                tile.bounds.size = PanelLayout.cardSize
            }
            tile.selected = index == selected
        }
        backdrop.cards.indicateScroll(layout)
        present()
        return firstPresentation && panel.isVisible
    }

    func showEmpty(hasMinimizedWindows: Bool) {
        guard !panel.isVisible, !displayFrame.isEmpty else { return }
        panel.ignoresMouseEvents = true
        let notice = EmptyNotice(hasMinimizedWindows: hasMinimizedWindows)
        resize(to: notice.frame.size)
        backdrop.cards.addSubview(notice)
        present()
        notice.revealHint(animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private func resize(to size: NSSize) {
        let origin = NSPoint(x: floor(displayFrame.midX - size.width / 2),
                             y: floor(displayFrame.midY - size.height / 2))
        let target = NSRect(origin: origin, size: size).insetBy(dx: -Backdrop.margin, dy: -Backdrop.margin)
        if panel.frame != target {
            panel.setFrame(target, display: false)
            backdrop.needsLayout = true
            backdrop.layoutSubtreeIfNeeded()
        }
    }

    private func present() {
        guard !panel.isVisible else { return }
        let animated = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.alphaValue = animated ? 0 : 1
        panel.orderFrontRegardless()
        if animated { fade.start(.entering, on: panel) }
    }

    func finishAnimations() {
        if fade.direction == .leaving {
            hide()
            return
        }
        if fade.direction == .entering {
            fade.cancel()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                panel.animator().alphaValue = 1
            }
        }
        (backdrop.cards.subviews.first as? EmptyNotice)?.revealHint(animated: false)
    }

    func hide(animated: Bool = false) {
        // Most quick taps finish before the panel has anything to dismiss.
        guard panel.isVisible || fade.direction != nil || !backdrop.cards.subviews.isEmpty else { return }
        // Releasing during the entrance must dismiss immediately. Only fade
        // after a full entrance, independently of the actual window switch.
        if animated, panel.isVisible, fade.direction == nil,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            fade.start(.leaving, on: panel) { [weak self] in self?.hide() }
            return
        }
        fade.cancel()
        panel.orderOut(nil)
        panel.ignoresMouseEvents = true
        panel.alphaValue = 1
        backdrop.cards.subviews = []
        tiles.removeAll()
        backdrop.cards.indicateScroll(nil)
    }

    // Fade the entire window. A layer-only animation can leave the material
    // composited by WindowServer visible independently of the cards.
    @MainActor
    final class Fade {
        enum Direction {
            case entering, leaving
            var duration: TimeInterval { self == .entering ? 0.16 : 0.12 }
        }

        private(set) var direction: Direction?
        private var revision = 0

        func start(_ next: Direction, on window: NSWindow, completion: @escaping () -> Void = {}) {
            revision += 1
            let token = revision
            direction = next
            NSAnimationContext.runAnimationGroup { context in
                context.duration = next.duration
                context.timingFunction = CAMediaTimingFunction(name: next == .entering ? .easeOut : .easeIn)
                window.animator().alphaValue = next == .entering ? 1 : 0
            } completionHandler: { [weak self] in
                DispatchQueue.main.async {
                    guard let self, self.revision == token else { return }
                    self.direction = nil
                    completion()
                }
            }
        }

        func cancel() {
            revision += 1
            direction = nil
        }
    }

    // The material and its shadow share a contour. Neither extends to the
    // rectangular edges of the transparent panel.
    final class Backdrop: NSView {
        static let margin: CGFloat = 24
        private(set) var radius: CGFloat = 28
        let glass = NSVisualEffectView()
        let cards = CardArea()

        override init(frame: NSRect) {
            super.init(frame: frame)
            glass.material = .popover
            glass.blendingMode = .behindWindow
            glass.state = .active
            glass.maskImage = Self.makeMask(radius: radius)
            addSubview(glass)
            addSubview(cards)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        // Nine-slice alpha mask: stretch only the one-point center, never the arcs.
        private static func makeMask(radius r: CGFloat) -> NSImage {
            let edge = 2 * r + 1
            let mask = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
                NSColor.black.setFill()
                NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
                return true
            }
            mask.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
            mask.resizingMode = .stretch
            return mask
        }

        override func layout() {
            super.layout()
            let area = bounds.insetBy(dx: Self.margin, dy: Self.margin)
            guard area.width > 0, area.height > 0 else { return }
            // A fixed 28 pt radius would turn a short notice into a capsule.
            let newRadius = min(28, floor(min(area.width, area.height) / 6))
            if newRadius != radius {
                radius = newRadius
                glass.maskImage = Self.makeMask(radius: radius)
            }
            glass.frame = area
            cards.frame = area
            needsDisplay = true
        }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.clear.setFill()
            dirtyRect.fill(using: .copy)
            let frame = bounds.insetBy(dx: Self.margin, dy: Self.margin)
            let shape = NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
            shadow.shadowBlurRadius = 11
            shadow.shadowOffset = NSSize(width: 0, height: -4)
            shadow.set()
            NSColor.black.setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()

            // Leave no opaque paint under the native behind-window blur.
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            frame.fill(using: .clear)
            NSGraphicsContext.restoreGraphicsState()
            NSColor.separatorColor.setStroke()
            shape.lineWidth = 1
            shape.stroke()
        }
    }

    final class EmptyNotice: NSView {
        let title: NSTextField
        let hint: NSTextField?
        private var timer: Timer?

        init(hasMinimizedWindows: Bool, strings: AppStrings = .current) {
            title = NSTextField(labelWithString: strings[.emptyTitle])
            hint = hasMinimizedWindows ? NSTextField(labelWithString: strings[.minimizedHint]) : nil
            super.init(frame: NSRect(x: 0, y: 0, width: 252, height: 84))
            title.font = .systemFont(ofSize: 14, weight: .medium)
            center(title, at: bounds.midY)
            if let hint {
                hint.font = .systemFont(ofSize: 12)
                hint.textColor = .secondaryLabelColor
                hint.alphaValue = 0
                center(hint, at: 30)
            }
        }

        func revealHint(animated: Bool) {
            guard hint != nil else { return }
            timer?.invalidate()
            guard animated else {
                updateHint(elapsed: 0.26)
                return
            }
            // Both labels share a clock. A missed frame cannot delay the second line.
            let start = CACurrentMediaTime() + 0.28
            let fps = window?.screen?.maximumFramesPerSecond ?? 60
            let timer = Timer(fire: Date(timeIntervalSinceNow: 0.28), interval: 1 / Double(max(60, fps)),
                              repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self, self.superview != nil else { timer.invalidate(); return }
                    let elapsed = CACurrentMediaTime() - start
                    self.updateHint(elapsed: elapsed)
                    if elapsed >= 0.26 { timer.invalidate() }
                }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        override func viewWillMove(toSuperview newSuperview: NSView?) {
            if newSuperview == nil { timer?.invalidate() }
            super.viewWillMove(toSuperview: newSuperview)
        }

        func updateHint(elapsed: TimeInterval) {
            guard let hint else { return }
            let t = min(1, max(0, elapsed / 0.20))
            let lift = 11 * t * t * (3 - 2 * t)
            let y = floor(bounds.midY - title.frame.height / 2)
            title.setFrameOrigin(NSPoint(x: title.frame.minX, y: y + lift))
            let opacity = min(1, max(0, (elapsed - 0.10) / 0.16))
            hint.alphaValue = opacity * (2 - opacity)
        }

        private func center(_ label: NSTextField, at y: CGFloat) {
            label.sizeToFit()
            label.setFrameOrigin(NSPoint(x: floor(bounds.midX - label.frame.width / 2),
                                         y: floor(y - label.frame.height / 2)))
            addSubview(label)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }
    }

    final class CardArea: NSView {
        private(set) var thumb: NSRect = .zero

        func indicateScroll(_ layout: PanelLayout?) {
            var rect = NSRect.zero
            if let layout, layout.hasHiddenRows {
                let track = max(0, bounds.height - 56)
                let extent = min(track, max(18, track * CGFloat(layout.visibleRowCount) / CGFloat(layout.totalRows)))
                let progress = CGFloat(layout.firstRow) / CGFloat(layout.totalRows - layout.visibleRowCount)
                let bottom = 28 + (1 - progress) * (track - extent)
                rect = NSRect(x: bounds.width - 8, y: bottom, width: 3, height: extent)
            }
            if rect != thumb {
                thumb = rect
                needsDisplay = true
            }
        }

        override func draw(_ dirtyRect: NSRect) {
            guard !thumb.isEmpty else { return }
            NSColor.labelColor.withAlphaComponent(0.28).setFill()
            NSBezierPath(roundedRect: thumb, xRadius: 1.5, yRadius: 1.5).fill()
        }
    }

    final class Tile: NSView {
        var onPick: ((Tile) -> Void)?
        private(set) var hovered = false {
            didSet { if oldValue != hovered { needsDisplay = true } }
        }
        var selected = false {
            didSet { if oldValue != selected { needsDisplay = true } }
        }

        // One hit target for the entire card, including the image and both
        // labels. The nonactivating panel never needs to take keyboard focus.
        override func hitTest(_ point: NSPoint) -> NSView? {
            super.hitTest(point) == nil ? nil : self
        }

        override var needsPanelToBecomeKey: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
        override func mouseEntered(with event: NSEvent) { hovered = true }
        override func mouseExited(with event: NSEvent) { hovered = false }
        override func mouseDown(with event: NSEvent) {
            guard event.type == .leftMouseDown, !event.modifierFlags.contains(.control) else { return }
            onPick?(self)
        }

        override func draw(_ dirtyRect: NSRect) {
            guard selected || hovered else { return }
            let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 5), xRadius: 18, yRadius: 18)
            let color = selected ? NSColor.controlAccentColor : NSColor.labelColor
            color.withAlphaComponent(selected ? 0.16 : 0.08).setFill()
            outline.fill()
            guard selected else { return }
            NSColor.controlAccentColor.setStroke()
            outline.lineWidth = 2.5
            outline.stroke()
        }

        init(item: Item) {
            super.init(frame: NSRect(origin: .zero, size: PanelLayout.cardSize))
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
                                           owner: self, userInfo: nil))
            let icon = NSImageView(frame: NSRect(x: bounds.midX - 40, y: 58, width: 80, height: 80))
            icon.image = item.icon ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
            icon.imageScaling = .scaleProportionallyUpOrDown
            addSubview(icon)

            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasTitle = !title.isEmpty && title != item.name
            label(hasTitle ? title : item.name, y: hasTitle ? 36 : 26, primary: true)
            if hasTitle { label(item.name, y: 16, primary: false) }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        private func label(_ text: String, y: CGFloat, primary: Bool) {
            let field = NSTextField(labelWithString: text)
            field.frame = NSRect(x: 16, y: y, width: bounds.width - 32, height: 20)
            field.font = primary ? .systemFont(ofSize: 14, weight: .medium) : .systemFont(ofSize: 12)
            field.textColor = primary ? .labelColor : .secondaryLabelColor
            field.alignment = .center
            field.maximumNumberOfLines = 1
            field.lineBreakMode = .byTruncatingMiddle
            addSubview(field)
        }
    }
}
