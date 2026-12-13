import AppKit
import Testing
@testable import CommandTab

@Test func languageSelectionFollowsPreferencesAndFallsBackToEnglish() {
    for preferences in [["zh-Hans-CN"], ["zh-Hant-HK", "en"], ["zh_TW"], ["de", "zh", "en"]] {
        let strings = AppStrings(preferences: preferences)
        #expect(strings[.quitMenu] == "退出 CommandTab")
        #expect(strings[.minimizedHint].contains("程序坞"))
    }
    for preferences in [["en-MY", "zh-Hans"], ["ja", "fr"], []] {
        let strings = AppStrings(preferences: preferences)
        #expect(strings[.quitMenu] == "Quit CommandTab")
        #expect(strings[.minimizedHint].contains("Dock"))
    }
}

@Test func bothLanguagesHaveEveryMessage() {
    let english = AppStrings(preferences: ["en"])
    let chinese = AppStrings(preferences: ["zh"])
    for key in AppStrings.Key.allCases {
        for message in [english[key], chinese[key]] {
            #expect(!message.isEmpty && message != key.rawValue)
        }
        #expect(english[key] != chinese[key])
    }
}

@Test @MainActor func menuIconUsesTheCurrentLanguageForAccessibility() {
    _ = NSApplication.shared
    let expected = AppStrings(preferences: Locale.preferredLanguages)
    #expect(CommandTab.menuIcon().accessibilityDescription == expected[.activeStatus])
}

@Test @MainActor func hidingTheMenuIconStillAllowsQuitAndWarnings() {
    for show in [false, true] {
        let normal = CommandTab.shouldShowIcon(for: .activeStatus, showWhenActive: show, reopened: false)
        #expect(normal == show)
        #expect(CommandTab.shouldShowIcon(for: .activeStatus, showWhenActive: show, reopened: true))
        for warning in [AppStrings.Key.permissionStatus, .interruptedStatus] {
            #expect(CommandTab.shouldShowIcon(for: warning, showWhenActive: show, reopened: false))
            #expect(CommandTab.shouldShowIcon(for: warning, showWhenActive: show, reopened: true))
        }
    }
}
