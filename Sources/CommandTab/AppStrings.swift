import Foundation

struct AppStrings {
    enum Key: String, CaseIterable {
        case quitMenu, quitButton, activeStatus, permissionStatus, interruptedStatus
        case shortcutError, shortcutRecovery, emptyTitle, minimizedHint
        case loginTitle, loginSteps, loginEnabled, accessibilityTitle, accessibilitySteps
        case revealApp, closeGuide, needAppBundle
    }

    static let current = AppStrings(preferences: Locale.preferredLanguages)
    private let bundle: Bundle

    init(preferences: [String]) {
        // Simplified and Traditional Chinese preferences share the Chinese translation.
        let language = preferences.lazy.compactMap {
            Locale(identifier: $0).language.languageCode?.identifier
        }.first { $0 == "zh" || $0 == "en" } ?? "en"
        let resources = Self.resources
        bundle = Bundle(url: resources.appending(path: "\(language).lproj"))
            ?? Bundle(url: resources.appending(path: "en.lproj")) ?? .main
    }

    subscript(_ key: Key) -> String {
        bundle.localizedString(forKey: key.rawValue, value: nil, table: nil)
    }

    private static var resources: URL {
        if Bundle.main.bundleURL.pathExtension.lowercased() == "app" {
            return Bundle.main.resourceURL ?? Bundle.main.bundleURL
        }
        // SwiftPM runs the test executable outside the packaged app.
        #if DEBUG
        return URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Resources")
        #else
        return URL(fileURLWithPath: "Resources", isDirectory: true)
        #endif
    }
}
