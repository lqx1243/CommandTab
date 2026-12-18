// Build-time only. No downloads, login item changes or permission resets.
import AppKit
import Darwin
import Security

let files = FileManager.default
let environment = ProcessInfo.processInfo.environment
let bundleID = "local.commandtab.CommandTab"

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func run(_ path: String, _ arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw Failure("\(path) failed") }
}

func package() throws {
    let updating = CommandLine.arguments.last == "update"
    guard let path = environment["APP"], path.hasSuffix(".app"),
          let identity = environment["SIGN_IDENTITY"], !identity.isEmpty else {
        throw Failure("Use make app or make update with a CommandTab.app destination.")
    }
    let target = URL(fileURLWithPath: path).standardizedFileURL
    let replacing = files.fileExists(atPath: target.path)
    if replacing {
        guard try target.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              Bundle(url: target)?.bundleIdentifier == bundleID else {
            throw Failure("Refusing to replace a symlink or unrelated app at \(path)")
        }
        // Never silently fall back to an ad hoc signature on a certificate-signed app.
        if identity == "-", try !isAdHoc(target) {
            throw Failure("Set SIGN_IDENTITY to the original signing identity, or build at a new location.")
        }
    } else if updating {
        throw Failure("No installation at \(path). Set APP to the installed app or use make app first.")
    }

    // Keep both bundles on the same volume for a single atomic rename.
    let stage = target.deletingLastPathComponent().appendingPathComponent(".CommandTab-\(UUID())")
    try files.createDirectory(at: stage, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: stage) }
    let candidate = stage.appendingPathComponent("CommandTab.app")
    let contents = candidate.appendingPathComponent("Contents")
    for directory in ["MacOS", "Resources"] {
        try files.createDirectory(at: contents.appendingPathComponent(directory), withIntermediateDirectories: true)
    }
    for (source, destination) in [
        ("Resources/Info.plist", "Info.plist"),
        (".build/release/CommandTab", "MacOS/CommandTab"),
        (".build/AppIcon.icns", "Resources/AppIcon.icns"),
        ("Resources/en.lproj", "Resources/en.lproj"),
        ("Resources/zh.lproj", "Resources/zh.lproj")
    ] {
        try files.copyItem(atPath: source, toPath: contents.appendingPathComponent(destination).path)
    }
    try run("/usr/bin/codesign", ["--force", "--sign", identity, "--timestamp=none", candidate.path])
    try run("/usr/bin/codesign", ["--verify", "--strict", candidate.path])
    if replacing && files.contentsEqual(atPath: target.path, andPath: candidate.path) {
        print("Already up to date: \(path)")
        return
    }

    if replacing {
        guard CGSessionCopyCurrentDictionary() != nil else {
            throw Failure("Cannot check running apps here. Run in Terminal or build at a new location.")
        }
        let destination = target.resolvingSymlinksInPath().path
        let instances = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        if instances.contains(where: { !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == destination }) {
            throw Failure("Quit CommandTab at \(path) before replacing it.")
        }
        if updating {
            let backup = ".build/CommandTab-\(UUID()).previous"
            try files.copyItem(atPath: target.path, toPath: backup)
            print("Previous version saved to \(backup)")
        }
    }
    let result = renamex_np(candidate.path, target.path, UInt32(replacing ? RENAME_SWAP : RENAME_EXCL))
    guard result == 0 else { throw Failure("Could not install \(path): \(String(cString: strerror(errno)))") }
    print("Installed \(target.path)")
}

func isAdHoc(_ app: URL) throws -> Bool {
    var code: SecStaticCode?
    var info: CFDictionary?
    guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
          SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
          let flags = (info as? [String: Any])?[kSecCodeInfoFlags as String] as? UInt32 else {
        throw Failure("Cannot identify the existing signature at \(app.path). Build at a new location.")
    }
    return flags & SecCodeSignatureFlags.adhoc.rawValue != 0
}

do {
    try package()
} catch {
    FileHandle.standardError.write(Data("CommandTab: \(error.localizedDescription)\n".utf8))
    exit(1)
}
