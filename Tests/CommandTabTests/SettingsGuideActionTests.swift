import AppKit
import Testing
@testable import CommandTab

@Test @MainActor func bothGuideCloseButtonsCancelPendingStatusChecks() throws {
    _ = NSApplication.shared
    let strings = AppStrings.current
    for purpose in SettingsGuide.Purpose.allCases {
        for useIcon in [true, false] {
            var results: [Bool] = []
            var checks = 0
            let panel = SettingsGuide(purpose: purpose, appURL: Bundle.main.bundleURL, version: "0.5.5",
                                      strings: strings, isEnabled: { checks += 1; return true },
                                      onFinish: { results.append($0) })
            defer { panel.dismissGuide() }
            let view = try #require(panel.contentView)
            let buttons = view.subviews.compactMap { $0 as? NSButton }
            let close = try #require(buttons.first {
                useIcon ? $0.toolTip == strings[.closeGuide] : $0.title == strings[.closeGuide]
            })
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
