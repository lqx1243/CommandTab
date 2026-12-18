// Only a successful update across incompatible signing identities can reset Accessibility.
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

// File identity handles spelling differences on case-insensitive volumes.
struct FileID: Hashable {
    let device: dev_t
    let inode: ino_t
}

func destination(_ path: String, home: URL = files.homeDirectoryForCurrentUser) throws -> URL {
    let url = path.hasPrefix("~/") ? home.appendingPathComponent(String(path.dropFirst(2))) :
        URL(fileURLWithPath: path, isDirectory: true)
    guard !path.isEmpty, url.pathExtension.lowercased() == "app",
          !path.hasPrefix("~") || path.hasPrefix("~/") else {
        throw Failure("Set APP to the path of a .app bundle.")
    }
    // Resolve parent aliases only. The final component must never be a link.
    return url.deletingLastPathComponent().resolvingSymlinksInPath()
        .appendingPathComponent(url.lastPathComponent, isDirectory: true)
}

struct Installation: Equatable {
    let url: URL
    let id: FileID
    let version: String
    let build: String
    let revision: String?

    init?(_ url: URL) throws {
        var metadata = stat()
        guard lstat(url.path, &metadata) == 0 else {
            if errno == ENOENT { return nil }
            throw Failure("Cannot inspect \(url.path).")
        }
        guard metadata.st_mode & S_IFMT == S_IFDIR,
              let data = try? Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == bundleID,
              info["CFBundleExecutable"] as? String == "CommandTab" else {
            throw Failure("Refusing a symlink or unrelated app at \(url.path).")
        }
        self.url = url
        id = FileID(device: metadata.st_dev, inode: metadata.st_ino)
        version = info["CFBundleShortVersionString"] as? String ?? "?"
        build = info["CFBundleVersion"] as? String ?? "?"
        revision = info["CommandTabRevision"] as? String
    }

    var description: String {
        let suffix = revision.flatMap { $0.isEmpty ? nil : ".\($0)" } ?? ""
        return "\(url.path) — \(version)\(suffix) (build \(build))"
    }

    var supportsLoginGuide: Bool { (UInt(build) ?? 0) >= 9 }

    func checkUpgrade(to candidate: Installation) throws {
        func parts(_ value: String) throws -> [UInt] {
            let fields = value.split(separator: ".", omittingEmptySubsequences: false)
            let numbers = fields.compactMap { UInt($0) }
            guard (1...3).contains(fields.count), numbers.count == fields.count,
                  value.allSatisfy({ $0 == "." || ($0.isASCII && $0.isNumber) }) else {
                throw Failure("Cannot compare version or build '\(value)' when replacing \(description).")
            }
            return numbers + Array(repeating: 0, count: 3 - numbers.count)
        }
        let oldVersion = try parts(version), newVersion = try parts(candidate.version)
        let oldBuild = try parts(build), newBuild = try parts(candidate.build)
        if newVersion.lexicographicallyPrecedes(oldVersion) ||
            (newVersion == oldVersion && newBuild.lexicographicallyPrecedes(oldBuild)) {
            throw Failure("Refusing to downgrade \(description) to \(candidate.version) (build \(candidate.build)).")
        }
    }

    func requireStopped(_ running: [Installation]?) throws {
        guard let running else {
            throw Failure("Cannot check running apps here. Run in Terminal or build at a new location.")
        }
        if running.contains(where: { $0.id == id }) {
            throw Failure("Quit CommandTab at \(url.path) before replacing it.")
        }
    }
}

func runningApps() throws -> [Installation]? {
    guard CGSessionCopyCurrentDictionary() != nil else { return nil }
    let instances = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    return try instances.filter { !$0.isTerminated }.map { app in
        let executableBundle = app.executableURL?.deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        guard let url = (app.bundleURL ?? executableBundle)?.resolvingSymlinksInPath(),
              url.pathExtension.lowercased() == "app", let installed = try Installation(url) else {
            throw Failure("Cannot identify a running CommandTab copy. Quit it before updating.")
        }
        return installed
    }
}

// Only used before a shared Accessibility reset. If Launch Services missed a
// switcher or guide, its executable name can still be visible to the kernel.
// Read this user's process names, never command lines. A partial view is unsafe.
func commandTabProcessExists() -> Bool? {
    var query = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: geteuid())]
    let stride = MemoryLayout<kinfo_proc>.stride
    var size = 0
    guard sysctl(&query, 4, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    // Allow for new processes between sizing and reading the snapshot.
    var entries = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 16)
    size = entries.count * stride
    guard sysctl(&query, 4, &entries, &size, nil, 0) == 0, size % stride == 0 else { return nil }
    let current = getpid(), parent = getppid()
    var sawSelf = false, sawParent = false
    for var entry in entries.prefix(size / stride) {
        let pid = entry.kp_proc.p_pid
        if pid == current { sawSelf = true }
        if pid == parent { sawParent = true }
        let matches = withUnsafeBytes(of: &entry.kp_proc.p_comm) {
            $0.prefix(while: { $0 != 0 }).elementsEqual("CommandTab".utf8)
        }
        if matches { return true }
    }
    return sawSelf && sawParent ? false : nil
}

// Inspect only direct children of the two Applications folders. A running
// copy counts wherever it lives, even if it is the project's build.
func installations(in roots: [URL], running: [Installation], local: URL,
                   explicit: URL?) throws -> (choices: [Installation], buildOnly: Installation?) {
    if let explicit {
        guard let app = try Installation(explicit) else { throw Failure("No installation at \(explicit.path).") }
        return ([app], nil)
    }
    var found: [FileID: Installation] = [:]
    for root in roots {
        let children: [URL]
        do {
            children = try files.contentsOfDirectory(at: root, includingPropertiesForKeys: [],
                                                     options: [.skipsHiddenFiles])
        } catch {
            let failure = error as NSError
            if failure.domain == NSCocoaErrorDomain, failure.code == NSFileReadNoSuchFileError { continue }
            throw error
        }
        for url in children where url.pathExtension.lowercased() == "app" {
            if let app = try? Installation(url) { found[app.id] = app }
        }
    }
    for app in running { found[app.id] = app }
    if found.isEmpty { return (try Installation(local).map { [$0] } ?? [], nil) }
    let development = try? Installation(local)
    let buildOnly = development.flatMap { found[$0.id] == nil ? $0 : nil }
    return (found.values.sorted { $0.url.path < $1.url.path }, buildOnly)
}

func select(_ apps: [Installation], running: [Installation]?, listOnly: Bool) throws -> Installation? {
    for app in apps {
        let active = running?.contains { $0.id == app.id }
        let state = active == nil ? "running unknown" : (active == true ? "running" : "stopped")
        print("[\(state)] \(app.description)")
    }
    if listOnly {
        if apps.isEmpty { print("No installation found.") }
        return nil
    }
    guard !apps.isEmpty else { throw Failure("No installation found. Set APP or use make app first.") }
    guard apps.count == 1 else {
        throw Failure("Multiple installations. Run again with APP=\"/path/to/CommandTab.app\".")
    }
    return apps[0]
}

func confirmGuidePath(_ path: String) -> Bool {
    guard isatty(STDIN_FILENO) == 1, isatty(STDERR_FILENO) == 1 else { return false }
    let prompt = "Open the login guide from \(path.debugDescription)? Only continue if you trust this copy. [y/N] "
    FileHandle.standardError.write(Data(prompt.utf8))
    return readLine()?.lowercased() == "y"
}

func openLoginGuide(_ app: Installation, explicit: Bool,
                    confirm: (String) -> Bool, launch: (String, [String]) throws -> Void) throws {
    // Old builds ignore the flag and would start another switcher.
    guard app.supportsLoginGuide else {
        throw Failure("The built-in guide requires CommandTab 0.5.4 or later. Update this copy first.")
    }
    // Anyone can sign a local build with the same identifier. Verify integrity
    // and let the user choose the path instead of inferring who built it.
    guard explicit || confirm(app.url.path) else {
        throw Failure("Guide not opened. Select a trusted copy with APP=\"/path/to/CommandTab.app\".")
    }
    guard try Installation(app.url) == app,
          SecStaticCodeCheckValidity(try staticCode(app.url), validationFlags, nil) == errSecSuccess else {
        throw Failure("The selected app changed or its signature is invalid. Guide not opened.")
    }
    try launch("/usr/bin/open", ["-n", "-W", app.url.path, "--args", "--login-guide"])
}

func package() throws {
    let action = CommandLine.arguments.last
    guard ["app", "update", "locations", "login-guide"].contains(action) else {
        throw Failure("Unknown packaging action.")
    }
    let updating = action == "update"
    let explicit = try environment["APP"].map { try destination($0) }
    let local = try destination("build/CommandTab.app")
    let target: URL
    let previous: Installation?
    if action == "app" {
        target = explicit ?? local
        previous = try Installation(target)
    } else {
        let running = try runningApps()
        let roots = [files.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
                     URL(fileURLWithPath: "/Applications")]
        let (choices, buildOnly) = try installations(in: roots, running: running ?? [], local: local, explicit: explicit)
        if let buildOnly, action == "locations" { print("[build only] \(buildOnly.description)") }
        guard let selected = try select(choices, running: running, listOnly: action == "locations") else { return }
        if action == "login-guide" {
            try openLoginGuide(selected, explicit: explicit != nil, confirm: confirmGuidePath, launch: run)
            return
        }
        target = selected.url
        previous = selected
    }
    guard let identity = environment["SIGN_IDENTITY"], !identity.isEmpty else {
        throw Failure("A signing identity is required. Use - for ad hoc signing.")
    }
    if previous != nil, identity == "-", try !isAdHoc(target) {
        throw Failure("Set SIGN_IDENTITY to the original signing identity, or build at a new location.")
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
    try install(candidate, at: target, previous: previous, updating: updating,
                backupDirectory: URL(fileURLWithPath: ".build"), running: runningApps,
                processCheck: commandTabProcessExists) {
        try run("/usr/bin/tccutil", ["reset", "Accessibility", bundleID])
        print("Accessibility record cleared for CommandTab. Reopen it and allow access for this build.")
    }
}

// The test suite supplies isolated bundles, process snapshots and a reset recorder.
func install(_ candidate: URL, at target: URL, previous: Installation?, updating: Bool,
             backupDirectory: URL, running: () throws -> [Installation]?,
             processCheck: () -> Bool?, resetAccessibility: () throws -> Void) throws {
    guard let next = try Installation(candidate) else { throw Failure("Missing staged app.") }
    var resetAfterInstall = false
    if let previous {
        try previous.checkUpgrade(to: next)
        if files.contentsEqual(atPath: target.path, andPath: candidate.path) {
            print("Already up to date: \(target.path)")
            return
        }
        if updating {
            let active = try running()
            try previous.requireStopped(active)
            resetAfterInstall = try signingIdentityChanged(from: target, to: candidate)
            if resetAfterInstall { try requireAllStopped(active, processCheck: processCheck) }
            let backup = backupDirectory.appendingPathComponent("CommandTab-\(UUID()).previous")
            try files.copyItem(at: target, to: backup)
            print("Previous version saved to \(backup.path)")
        }
        let active = try running()
        try previous.requireStopped(active)
        if resetAfterInstall { try requireAllStopped(active, processCheck: processCheck) }
        guard try Installation(target) == previous else { throw Failure("Destination changed. Please try again.") }
    }
    let result = renamex_np(candidate.path, target.path, UInt32(previous == nil ? RENAME_EXCL : RENAME_SWAP))
    guard result == 0 else { throw Failure("Could not install \(target.path): \(String(cString: strerror(errno)))") }
    print("Installed \(target.path)")
    guard resetAfterInstall else { return }

    // TCC is shared by all copies with this bundle ID. Check once more after the swap.
    do {
        try requireAllStopped(running(), processCheck: processCheck)
        guard try Installation(target)?.id == next.id else { throw Failure("Destination changed.") }
        try resetAccessibility()
    } catch {
        throw Failure("Update installed, but Accessibility reset failed. \(error.localizedDescription) See the README for manual recovery.")
    }
}

func requireAllStopped(_ running: [Installation]?, processCheck: () -> Bool?) throws {
    guard running?.isEmpty == true else {
        throw Failure("Quit all CommandTab copies and guides before resetting shared Accessibility access.")
    }
    guard let found = processCheck() else {
        throw Failure("Cannot verify processes for this user. Accessibility was not reset. Try again in Terminal.")
    }
    guard !found else {
        throw Failure("A process named CommandTab is still running. Accessibility was not reset.")
    }
}

let validationFlags = SecCSFlags(rawValue: kSecCSStrictValidate | SecCSFlags.noNetworkAccess.rawValue)

func staticCode(_ app: URL) throws -> SecStaticCode {
    var code: SecStaticCode?
    guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else {
        throw Failure("Cannot read the signing identity at \(app.path).")
    }
    return code
}

func isAdHoc(_ app: URL) throws -> Bool {
    let code = try staticCode(app)
    var info: CFDictionary?
    guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
          let flags = (info as? [String: Any])?[kSecCodeInfoFlags as String] as? UInt32 else {
        throw Failure("Cannot identify the existing signature at \(app.path). Build at a new location.")
    }
    return flags & SecCodeSignatureFlags.adhoc.rawValue != 0
}

// Ad hoc requirements normally pin the code hash. A development certificate can
// identify multiple builds, so changed bytes alone are not a reason to reset.
func signingIdentityChanged(from installed: URL, to candidate: URL) throws -> Bool {
    let old = try staticCode(installed)
    let new = try staticCode(candidate)
    let flags = validationFlags
    var requirement: SecRequirement?
    guard SecStaticCodeCheckValidity(old, flags, nil) == errSecSuccess,
          SecCodeCopyDesignatedRequirement(old, [], &requirement) == errSecSuccess, let requirement else {
        throw Failure("Cannot verify the installed signature at \(installed.path). Update cancelled.")
    }
    guard SecStaticCodeCheckValidity(new, flags, nil) == errSecSuccess else {
        throw Failure("Cannot verify the new signature. Update cancelled.")
    }
    switch SecStaticCodeCheckValidity(new, flags, requirement) {
    case errSecSuccess: return false
    case errSecCSReqFailed: return true
    case let status: throw Failure("Cannot compare signing identities (\(status)). Update cancelled.")
    }
}

#if !PACKAGE_APP_TESTS
do {
    try package()
} catch {
    FileHandle.standardError.write(Data("CommandTab: \(error.localizedDescription)\n".utf8))
    exit(1)
}
#endif
