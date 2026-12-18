import Foundation

/// Only read the bundle being invoked, even if another copy is running.
struct AppVersion {
    let release: String
    let build: String?

    init(_ info: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
        let version = info["CFBundleShortVersionString"] as? String ?? ""
        if !version.isEmpty, let revision = info["CommandTabRevision"] as? String, !revision.isEmpty {
            release = "\(version).\(revision)"
        } else {
            release = version
        }
        build = info["CFBundleVersion"] as? String
    }

    var commandLine: String? {
        guard !release.isEmpty, let build, !build.isEmpty else { return nil }
        return "CommandTab \(release) (build \(build))"
    }
}
