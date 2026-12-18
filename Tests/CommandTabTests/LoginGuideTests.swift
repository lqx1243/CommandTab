import AppKit
import Testing
@testable import CommandTab

// A secondary display may have a negative origin. No UI or settings are opened.
@Test @MainActor func loginGuidePlacement() {
    let screen = NSRect(x: -1440, y: 50, width: 1440, height: 900)
    for (window, symbol) in [
        (NSRect(x: -1140, y: 325, width: 840, height: 600), "arrow.up.circle.fill"),
        (NSRect(x: -1400, y: 80, width: 850, height: 840), "arrow.left.circle.fill"),
        (NSRect(x: -900, y: 80, width: 850, height: 840), "arrow.right.circle.fill"),
        (NSRect(x: -1290, y: 60, width: 1100, height: 550), "arrow.down.circle.fill")
    ] {
        let (origin, image) = LoginGuide.placement(beside: window, visible: screen)
        let card = NSRect(origin: origin, size: LoginGuide.size)
        #expect(screen.contains(card) && !card.intersects(window) && image == symbol)
    }
    for frame in [nil, screen, NSRect(x: 200, y: 20, width: 450, height: 500)] {
        let (origin, symbol) = LoginGuide.placement(beside: frame, visible: screen)
        #expect(screen.contains(NSRect(origin: origin, size: LoginGuide.size)))
        #expect(symbol == "gearshape.fill")
    }
}

@Test @MainActor func loginGuideDismissesOnceWithoutStartingTheSwitcher() {
    _ = NSApplication.shared
    for manuallyClosed in [true, false] {
        var enabled = false
        var checks = 0
        var results: [Bool] = []
        let panel = LoginGuide(appURL: Bundle.main.bundleURL, version: "0.5.4", strings: .current,
                               isEnabled: { checks += 1; return enabled }, onFinish: { results.append($0) })
        panel.checkLoginStatus()
        #expect(results.isEmpty)
        if manuallyClosed { panel.dismissGuide() }
        enabled = true
        panel.checkLoginStatus()
        panel.checkLoginStatus()
        panel.dismissGuide()
        #expect(checks == (manuallyClosed ? 1 : 2))
        #expect(results == [!manuallyClosed])
        #expect(!panel.isVisible)
    }
}

@Test @MainActor func loginGuideFitsBothLanguagesAndShowsTheSelectedPath() throws {
    _ = NSApplication.shared
    for language in ["en", "zh"] {
        let strings = AppStrings(preferences: [language])
        let url = URL(fileURLWithPath: "/Users/Example/My Tools/窗口切换.app")
        let panel = LoginGuide(appURL: url, version: "0.5.4", strings: strings,
                               isEnabled: { false }, onFinish: { _ in })
        defer { panel.dismissGuide() }
        let view = try #require(panel.contentView)
        let labels = view.subviews.compactMap { $0 as? NSTextField }
        let step = try #require(labels.first { $0.stringValue == strings[.loginSteps] })
        let box = NSRect(x: 0, y: 0, width: step.frame.width, height: 500)
        let textSize = try #require(step.cell?.cellSize(forBounds: box))
        #expect(textSize.height <= step.frame.height)
        #expect(labels.contains { $0.toolTip == url.path })
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        let reveal = try #require(buttons.first { $0.title == strings[.revealApp] })
        let close = try #require(buttons.first { $0.title == strings[.closeGuide] })
        #expect(!close.frame.intersects(reveal.frame))
        #expect(view.subviews.allSatisfy { view.bounds.contains($0.frame) })
    }
}
