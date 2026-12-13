import AppKit
import Testing
@testable import CommandTab

@Test @MainActor func aNewGestureCancelsThePreviousDismissal() async throws {
    _ = NSApplication.shared
    let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    let fade = SwitcherPanel.Fade()
    #expect(SwitcherPanel.Fade.Direction.entering.duration == 0.16)
    #expect(SwitcherPanel.Fade.Direction.leaving.duration == 0.12)
    var completions = 0
    fade.start(.leaving, on: panel) { completions += 1 }
    #expect(fade.direction == .leaving)
    fade.cancel()
    panel.alphaValue = 0
    fade.start(.entering, on: panel) { completions += 1 }
    #expect(fade.direction == .entering)
    let deadline = ContinuousClock.now + .seconds(2)
    while fade.direction != nil && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(completions == 1)
    #expect(fade.direction == nil)
    #expect(panel.alphaValue == 1)
}

@Test @MainActor func interruptedEntranceDoesNotLeaveTheWindowDimmed() async throws {
    _ = NSApplication.shared
    let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    let fade = SwitcherPanel.Fade()
    panel.alphaValue = 0
    fade.start(.entering, on: panel) { Issue.record("Cancelled entrance ran its completion") }
    fade.cancel()
    panel.orderOut(nil)
    panel.alphaValue = 1
    try await Task.sleep(for: .milliseconds(250))
    #expect(fade.direction == nil)
    #expect(panel.alphaValue == 1)
    #expect(!panel.isVisible)
}

@Test @MainActor func roundedGlassMatchesTheCardAreaWhenResized() throws {
    _ = NSApplication.shared
    let view = SwitcherPanel.Backdrop(frame: NSRect(x: 0, y: 0, width: 764, height: 222))
    #expect(view.glass.blendingMode == .behindWindow)
    #expect(view.glass.material == .popover)
    #expect(view.glass.state == .active)
    let mask = try #require(view.glass.maskImage)
    #expect(mask.size == NSSize(width: 57, height: 57))
    #expect(mask.capInsets.left == 28 && mask.capInsets.top == 28)
    #expect(mask.resizingMode == .stretch)
    let data = try #require(mask.tiffRepresentation)
    let bitmap = try #require(NSBitmapImageRep(data: data))
    #expect(bitmap.colorAt(x: 0, y: 0)?.alphaComponent == 0)
    #expect(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.alphaComponent == 1)
    for size in [NSSize(width: 764, height: 222), NSSize(width: 1228, height: 376)] {
        view.setFrameSize(size)
        view.needsLayout = true
        view.layoutSubtreeIfNeeded()
        #expect(view.glass.frame == view.bounds.insetBy(dx: 24, dy: 24))
        #expect(view.cards.frame == view.glass.frame)
    }
}

@Test @MainActor func scrollMarkTracksTheViewportAndHidesWhenEverythingFits() throws {
    _ = NSApplication.shared
    let area = SwitcherPanel.CardArea()
    func show(_ count: Int, _ index: Int) throws {
        let layout = try #require(PanelLayout(count: count, selected: index, available: CGSize(width: 1470, height: 835)))
        area.setFrameSize(layout.size)
        area.indicateScroll(layout)
    }
    try show(200, 0)
    let top = area.thumb
    try show(200, 199)
    #expect(area.thumb.minY == 28)
    #expect(area.thumb.height == top.height)
    #expect(area.thumb.minY < top.minY)
    try show(9, 0)
    #expect(area.thumb.isEmpty)
}

@Test(arguments: ["zh-Hans-CN", "zh-Hant-TW", "en-GB"])
@MainActor func emptyNoticeUsesThePanelProportionsAndOnlyMentionsRealMinimization(_ language: String) throws {
    _ = NSApplication.shared
    let strings = AppStrings(preferences: [language])
    let backdrop = SwitcherPanel.Backdrop()
    for minimized in [false, true] {
        let notice = SwitcherPanel.EmptyNotice(hasMinimizedWindows: minimized, strings: strings)
        #expect(notice.frame.size == NSSize(width: 252, height: 84))
        let start = notice.title.frame
        #expect(abs(start.midY - notice.bounds.midY) <= 0.5)
        notice.revealHint(animated: false)
        #expect(notice.title.frame.minY == start.minY + (minimized ? 11 : 0))
        if minimized { #expect(notice.hint?.alphaValue == 1) }
        let labels = notice.subviews.compactMap { $0 as? NSTextField }
        #expect(labels.count == (minimized ? 2 : 1))
        #expect(labels.first?.stringValue == strings[.emptyTitle])
        #expect(labels.contains { $0.stringValue == strings[.minimizedHint] } == minimized)
        let textArea = notice.bounds.insetBy(dx: 10, dy: 0)
        #expect(labels.allSatisfy { textArea.contains($0.frame) })
        if labels.count == 2 { #expect(!labels[0].frame.intersects(labels[1].frame)) }
        let sizes: [(NSSize, CGFloat)] = [(notice.frame.size, 14), (NSSize(width: 716, height: 174), 28)]
        for (size, radius) in sizes {
            backdrop.setFrameSize(NSSize(width: size.width + 48, height: size.height + 48))
            backdrop.needsLayout = true
            backdrop.layoutSubtreeIfNeeded()
            #expect(backdrop.radius == radius)
            #expect(backdrop.glass.maskImage?.capInsets.top == radius)
            #expect(backdrop.cards.frame == backdrop.glass.frame)
        }
    }
}

@Test @MainActor func minimizedHintAppearsBelowTheRaisedTitleWithoutMovingThePanel() async throws {
    _ = NSApplication.shared
    let host = NSView()
    let notice = SwitcherPanel.EmptyNotice(hasMinimizedWindows: true)
    let plain = SwitcherPanel.EmptyNotice(hasMinimizedWindows: false)
    let interrupted = SwitcherPanel.EmptyNotice(hasMinimizedWindows: true)
    let reduced = SwitcherPanel.EmptyNotice(hasMinimizedWindows: true)
    let frame = notice.frame
    let initial = notice.title.frame
    let hint = try #require(notice.hint)
    for view in [notice, plain, interrupted, reduced] {
        host.addSubview(view)
        view.revealHint(animated: true)
        #expect(view.title.frame == initial)
        #expect(view.frame == frame)
    }
    #expect(hint.alphaValue == 0)
    interrupted.removeFromSuperview()
    reduced.updateHint(elapsed: 0.10)
    #expect(reduced.title.frame.minY == initial.minY + 5.5)
    #expect(reduced.hint?.alphaValue == 0)
    reduced.updateHint(elapsed: 0.18)
    let partial = try #require(reduced.hint?.alphaValue)
    #expect(partial > 0 && partial < 1)
    reduced.revealHint(animated: false)
    #expect(reduced.title.frame == initial.offsetBy(dx: 0, dy: 11))
    #expect(reduced.hint?.alphaValue == 1)
    let deadline = ContinuousClock.now + .seconds(2)
    while hint.alphaValue < 1 && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(hint.alphaValue == 1)
    #expect(notice.title.frame == initial.offsetBy(dx: 0, dy: 11))
    #expect(notice.frame == frame)
    #expect(plain.title.frame == initial)
    #expect(plain.hint == nil)
    #expect(interrupted.title.frame == initial)
    #expect(interrupted.hint?.alphaValue == 0)
    #expect(reduced.title.frame == notice.title.frame)
    #expect(reduced.hint?.alphaValue == 1)
}

@Test @MainActor func panelShadowFollowsRoundedCornersInBothAppearances() throws {
    _ = NSApplication.shared
    let view = SwitcherPanel.Backdrop(frame: NSRect(x: 0, y: 0, width: 456, height: 188))
    for name in [NSAppearance.Name.aqua, .darkAqua] {
        let appearance = try #require(NSAppearance(named: name))
        let image = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 456, pixelsHigh: 188, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let context = try #require(NSGraphicsContext(bitmapImageRep: image))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        appearance.performAsCurrentDrawingAppearance { view.draw(view.bounds) }
        NSGraphicsContext.restoreGraphicsState()

        func alpha(_ x: Int, _ y: Int) -> CGFloat { image.colorAt(x: x, y: y)!.alphaComponent }
        // The shadow itself must never paint over the native blur.
        #expect(alpha(228, 94) == 0)
        #expect(alpha(22, 94) > 0)
        for x in [24, 431] {
            for y in [24, 163] {
                #expect(alpha(x, y) < 0.1)
            }
        }
        for x in 0..<456 {
            #expect(alpha(x, 0) == 0 && alpha(x, 187) == 0)
        }
        for y in 0..<188 {
            #expect(alpha(0, y) == 0 && alpha(455, y) == 0)
        }
    }
}
