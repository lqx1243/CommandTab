import AppKit
import Testing
@testable import CommandTab

@Test @MainActor func eachGuideHasOneTextCloseButtonThatCancelsPendingChecks() throws {
    _ = NSApplication.shared
    for purpose in SettingsGuide.Purpose.allCases {
        for language in ["zh", "en"] {
            let strings = AppStrings(preferences: [language])
            var results: [Bool] = []
            var checks = 0
            let panel = SettingsGuide(purpose: purpose, appURL: Bundle.main.bundleURL, version: "0.5.6",
                                      strings: strings, isEnabled: { checks += 1; return true },
                                      onFinish: { results.append($0) })
            defer { panel.dismissGuide() }
            let view = try #require(panel.contentView)
            let buttons = view.subviews.compactMap { $0 as? NSButton }
            #expect(buttons.count == 2)
            let reveal = try #require(buttons.first { $0.title == strings[.revealApp] })
            let close = try #require(buttons.first { $0.title == strings[.closeGuide] })
            #expect(close.frame.minY == reveal.frame.minY)
            #expect(close.frame.minX > reveal.frame.maxX && close.frame.maxY < view.bounds.midY)
            #expect(buttons.filter { $0.action == #selector(SettingsGuide.dismissGuide) }.count == 1)
            // Only dispatch a known close action. A miswired button must never open Finder.
            let action = try #require(close.action)
            try #require(close.target === panel && action == #selector(SettingsGuide.dismissGuide))
            #expect(close.isEnabled)
            #expect(close.sendAction(action, to: panel))
            #expect(results == [false])
            panel.checkStatus()
            #expect(checks == 0)
            #expect(results == [false])
        }
    }
}
