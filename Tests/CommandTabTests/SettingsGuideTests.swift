import AppKit
import Testing
@testable import CommandTab

// A secondary display may have a negative origin. No UI or settings are opened.
@Test @MainActor func settingsGuidePlacement() {
    let screen = NSRect(x: -1440, y: 50, width: 1440, height: 900)
    for (window, symbol) in [
        (NSRect(x: -1140, y: 325, width: 840, height: 600), "arrow.up.circle.fill"),
        (NSRect(x: -1400, y: 80, width: 850, height: 840), "arrow.left.circle.fill"),
        (NSRect(x: -900, y: 80, width: 850, height: 840), "arrow.right.circle.fill"),
        (NSRect(x: -1290, y: 60, width: 1100, height: 550), "arrow.down.circle.fill")
    ] {
        let (origin, image) = SettingsGuide.placement(beside: window, visible: screen)
        let card = NSRect(origin: origin, size: SettingsGuide.size)
        #expect(screen.contains(card) && !card.intersects(window) && image == symbol)
    }
    for frame in [nil, screen, NSRect(x: 200, y: 20, width: 450, height: 500)] {
        let (origin, symbol) = SettingsGuide.placement(beside: frame, visible: screen)
        #expect(screen.contains(NSRect(origin: origin, size: SettingsGuide.size)))
        #expect(symbol == "gearshape.fill")
    }
}

@Test @MainActor func loginGuideDismissesOnceWithoutStartingTheSwitcher() {
    _ = NSApplication.shared
    for manuallyClosed in [true, false] {
        var enabled = false
        var checks = 0
        var results: [Bool] = []
        let panel = SettingsGuide(purpose: .login, appURL: Bundle.main.bundleURL, version: "0.5.5",
                                  strings: .current,
                                  isEnabled: { checks += 1; return enabled }, onFinish: { results.append($0) })
        panel.checkStatus()
        #expect(results.isEmpty)
        if manuallyClosed { panel.dismissGuide() }
        enabled = true
        panel.checkStatus()
        panel.checkStatus()
        panel.dismissGuide()
        #expect(checks == (manuallyClosed ? 1 : 2))
        #expect(results == [!manuallyClosed])
        #expect(!panel.isVisible)
    }
}

@Test func versionCommandAndGuidesUseTheSameRelease() {
    let current = AppVersion(["CFBundleShortVersionString": "0.5.6", "CFBundleVersion": "13"])
    #expect(current.release == "0.5.6")
    #expect(current.commandLine == "CommandTab 0.5.6 (build 13)")
    let hotfix = AppVersion(["CFBundleShortVersionString": "0.5.5", "CFBundleVersion": "11",
                             "CommandTabRevision": "1"])
    #expect(hotfix.release == "0.5.5.1")
    #expect(hotfix.commandLine == "CommandTab 0.5.5.1 (build 11)")
}

@Test func versionCommandRejectsIncompleteBundleMetadata() {
    #expect(AppVersion([:]).commandLine == nil)
    #expect(AppVersion(["CFBundleVersion": "13"]).commandLine == nil)
    #expect(AppVersion(["CFBundleShortVersionString": "0.5.6"]).commandLine == nil)
}

@Test(arguments: SettingsGuide.Purpose.allCases)
@MainActor func guideFitsBothLanguagesAndShowsTheSelectedPath(_ purpose: SettingsGuide.Purpose) throws {
    _ = NSApplication.shared
    for language in ["en", "zh"] {
        let strings = AppStrings(preferences: [language])
        let url = URL(fileURLWithPath: "/Users/Example/My Tools/窗口切换.app")
        let version = AppVersion(["CFBundleShortVersionString": "0.5.5",
                                  "CFBundleVersion": "11", "CommandTabRevision": "1"]).release
        let panel = SettingsGuide(purpose: purpose, appURL: url, version: version, strings: strings,
                                  isEnabled: { false }, onFinish: { _ in })
        defer { panel.dismissGuide() }
        let view = try #require(panel.contentView)
        let labels = view.subviews.compactMap { $0 as? NSTextField }
        let release = try #require(labels.first { $0.stringValue == "CommandTab 0.5.5.1" })
        #expect(release.intrinsicContentSize.width <= release.frame.width)
        let step = try #require(labels.first { $0.stringValue == strings[purpose.steps] })
        if purpose == .accessibility {
            #expect(!step.stringValue.contains("−"))
            #expect(!step.stringValue.contains("tccutil"))
        }
        #expect(panel.title == strings[purpose.title])
        let heading = try #require(labels.first { $0.stringValue == panel.title })
        #expect(heading.intrinsicContentSize.width <= heading.frame.width)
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

@Test @MainActor func trustedLaunchAndLaterRevocationNeverOpenSettings() {
    _ = NSApplication.shared
    let delegate = CommandTab()
    var presentations = 0
    delegate.updateAccessibilityGuide(trusted: true, atLaunch: true) { _ in presentations += 1 }
    delegate.updateAccessibilityGuide(trusted: false, atLaunch: false) { _ in presentations += 1 }
    #expect(presentations == 0)
}

@Test @MainActor func missingAccessShowsOnceAndReleasesTheGuideOnEitherExit() {
    _ = NSApplication.shared
    for manual in [false, true] {
        let delegate = CommandTab()
        var presentations = 0
        weak var shown: SettingsGuide?
        let present: @MainActor (SettingsGuide) -> Void = { panel in
            #expect(panel.purpose == .accessibility)
            #expect(panel.styleMask.contains(.nonactivatingPanel))
            presentations += 1
            shown = panel
        }
        autoreleasepool {
            delegate.updateAccessibilityGuide(trusted: false, atLaunch: true, present: present)
            #expect(shown != nil)
            delegate.updateAccessibilityGuide(trusted: false, atLaunch: false, present: present)
            if manual {
                shown?.dismissGuide()
                delegate.updateAccessibilityGuide(trusted: false, atLaunch: false, present: present)
            }
            delegate.updateAccessibilityGuide(trusted: true, atLaunch: false, present: present)
        }
        #expect(shown == nil)
        #expect(presentations == 1)
    }
}

@Test @MainActor func accessGrantedBeforePlacementDoesNotLeaveAPanel() {
    _ = NSApplication.shared
    var confirmed: Bool?
    let panel = SettingsGuide(purpose: .accessibility, appURL: Bundle.main.bundleURL, version: "0.5.5",
                              strings: .current, isEnabled: { true }, onFinish: { confirmed = $0 })
    panel.checkStatus()
    panel.dismissGuide()
    #expect(confirmed == true)
    #expect(!panel.isVisible)
}
