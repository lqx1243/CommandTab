// Temporary bundles only. No apps are launched and no permissions are touched.
func testPackaging() throws {
    let root = files.temporaryDirectory.appendingPathComponent("CommandTab-test-\(UUID())")
    try files.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: root) }

    func fixture(_ path: String, _ version: String = "0.5.9", _ build: String = "12",
                 identifier: String = bundleID, revision: String? = nil) throws -> URL {
        let url = root.appendingPathComponent(path)
        let contents = url.appendingPathComponent("Contents")
        try files.createDirectory(at: contents, withIntermediateDirectories: true)
        var info = ["CFBundleIdentifier": identifier, "CFBundleExecutable": "CommandTab",
                    "CFBundleShortVersionString": version, "CFBundleVersion": build]
        info["CommandTabRevision"] = revision
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        return url
    }
    func rejects<T>(_ action: @autoclosure () throws -> T) -> Bool {
        do { _ = try action(); return false } catch { return true }
    }

    let roots = ["Applications", "System"].map { root.appendingPathComponent($0) }
    let local = try fixture("build/CommandTab.app")
    let development = try Installation(local)!
    func discover(_ running: [Installation] = [], explicit: URL? = nil) throws -> [FileID] {
        try installations(in: roots, running: running, local: local, explicit: explicit).choices.map(\.id)
    }
    let nested = try Installation(fixture("Applications/Subfolder/Nested.app"))!
    let foreign = try fixture("Applications/Other.app", identifier: "example.other")
    let fallback = try discover()
    precondition(fallback == [development.id])
    precondition(rejects(try destination("")))
    precondition(rejects(try destination("other-folder")))
    precondition(rejects(try discover(explicit: foreign)))
    precondition(rejects(try discover(explicit: root.appendingPathComponent("Missing.app"))))

    let renamed = try Installation(fixture("Applications/窗口 Switcher.APP"))!
    let path = try destination("~/Applications/窗口 Switcher.APP/", home: root)
    let alias = root.appendingPathComponent("Applications/Link.app")
    try files.createSymbolicLink(at: alias, withDestinationURL: local)
    precondition(rejects(try discover(explicit: destination(alias.path + "/"))))
    let alternateCase = root.appendingPathComponent("Applications/窗口 switcher.app")
    if let same = try Installation(alternateCase) {
        precondition(same.id == renamed.id)
        precondition(rejects(try same.requireStopped([renamed])))
    }
    let one = try installations(in: roots, running: [renamed], local: local, explicit: nil)
    precondition(one.choices.map(\.id) == [renamed.id] && one.buildOnly?.id == development.id)
    let many = try discover([development, nested])
    precondition(Set(many) == [renamed.id, development.id, nested.id])
    let explicit = try discover([nested], explicit: path)
    precondition(explicit == [renamed.id])
    precondition(rejects(try select([renamed, nested], running: [], listOnly: false)))
    precondition(rejects(try renamed.requireStopped(nil)))
    precondition(rejects(try renamed.requireStopped([renamed])))
    try renamed.requireStopped([development])
    precondition(rejects(try requireAllStopped(nil, processCheck: { false })))
    precondition(rejects(try requireAllStopped([development], processCheck: { false })))
    try requireAllStopped([], processCheck: { false })

    let newer = try Installation(fixture("System/New.app", "0.5.10", "1"))!
    let both = try discover()
    precondition(Set(both) == [newer.id, renamed.id])
    let legacy = try Installation(fixture("Legacy.app", "0.5.3", "8"))!
    let current = try Installation(fixture("Current.app", "0.5.4", "9"))!
    precondition(!legacy.supportsLoginGuide && current.supportsLoginGuide)
    let lowerBuild = try Installation(fixture("Earlier.app", "0.5.9", "9"))!
    let invalid = try Installation(fixture("Invalid.app", "0.5.9", "1..0"))!
    let invalidVersion = try Installation(fixture("InvalidVersion.app", "0.5.beta"))!
    try renamed.checkUpgrade(to: newer)
    try renamed.checkUpgrade(to: development)
    precondition(rejects(try newer.checkUpgrade(to: renamed)))
    precondition(rejects(try renamed.checkUpgrade(to: lowerBuild)))
    precondition(rejects(try invalid.checkUpgrade(to: newer)))
    precondition(rejects(try renamed.checkUpgrade(to: invalidVersion)))
    let release = try Installation(fixture("Release.app", "0.5.5", "10"))!
    let hotfix = try Installation(fixture("Hotfix.app", "0.5.5", "11", revision: "1"))!
    precondition(release.description.hasSuffix("0.5.5 (build 10)"))
    precondition(hotfix.description.hasSuffix("0.5.5.1 (build 11)"))
    try release.checkUpgrade(to: hotfix)
    precondition(rejects(try hotfix.checkUpgrade(to: release)))
    let nextRelease = try Installation(fixture("Next.app", "0.5.6", "12"))!
    precondition(nextRelease.description.hasSuffix("0.5.6 (build 12)"))
    try hotfix.checkUpgrade(to: nextRelease)
    precondition(rejects(try nextRelease.checkUpgrade(to: hotfix)))

    // Sign two disposable, same-version apps. A changed resource changes their
    // ad hoc identity. Never run either executable or the real reset command.
    let src = root.appendingPathComponent("main.c")
    let binary = root.appendingPathComponent("fixture")
    try Data("int main(void) { return 0; }".utf8).write(to: src)
    try run("/usr/bin/cc", [src.path, "-o", binary.path])
    func signed(_ name: String, contents: String) throws -> URL {
        let app = try fixture(name + ".app")
        let macOS = app.appendingPathComponent("Contents/MacOS")
        let resources = app.appendingPathComponent("Contents/Resources")
        try files.createDirectory(at: macOS, withIntermediateDirectories: false)
        try files.createDirectory(at: resources, withIntermediateDirectories: false)
        try files.copyItem(at: binary, to: macOS.appendingPathComponent("CommandTab"))
        try Data(contents.utf8).write(to: resources.appendingPathComponent("message"))
        try run("/usr/bin/codesign", ["-f", "-s", "-", "--timestamp=none", app.path])
        return app
    }

    let original = try signed("Original", contents: "old")
    let updated = try signed("Updated", contents: "new")
    // Intercept both the prompt and the launch. Never open a test bundle.
    var prompts = [String](), launches = [[String]]()
    func guide(_ app: Installation, explicit: Bool = false, accept: Bool = false) throws {
        try openLoginGuide(app, explicit: explicit, confirm: { prompts.append($0); return accept },
                           launch: { launches.append([$0] + $1) })
    }
    let valid = try Installation(original)!
    precondition(rejects(try guide(legacy, explicit: true)))
    precondition(rejects(try guide(valid)))
    precondition(prompts == [original.path] && launches.isEmpty)
    try guide(valid, accept: true)
    try guide(valid, explicit: true)
    let expected = ["/usr/bin/open", "-n", "-W", original.path, "--args", "--login-guide"]
    precondition(prompts == [original.path, original.path] && launches == [expected, expected])

    // Resolve APP relative to the new source folder, even with other copies installed.
    let sourceFolder = root.appendingPathComponent("New Source")
    let toolsFolder = root.appendingPathComponent("我的工具 Tools")
    try files.createDirectory(at: sourceFolder, withIntermediateDirectories: false)
    try files.createDirectory(at: toolsFolder, withIntermediateDirectories: false)
    let target: URL
    do {
        let originalDirectory = files.currentDirectoryPath
        precondition(files.changeCurrentDirectoryPath(sourceFolder.path))
        defer { precondition(files.changeCurrentDirectoryPath(originalDirectory)) }
        target = try destination("../我的工具 Tools/窗口切换.app")
    }
    let expectedPath = toolsFolder.resolvingSymlinksInPath().appendingPathComponent("窗口切换.app")
    precondition(target.path == expectedPath.path)
    let backups = root.appendingPathComponent("Backups")
    try files.createDirectory(at: backups, withIntermediateDirectories: false)
    try files.copyItem(at: original, to: target)
    let custom = try Installation(target)!
    let whileRunning = try discover([custom])
    let afterQuitting = try discover()
    let selected = try discover(explicit: target)
    precondition(whileRunning.contains(custom.id) && !afterQuitting.contains(custom.id))
    precondition(selected == [custom.id])
    let same = try signingIdentityChanged(from: target, to: original)
    let changed = try signingIdentityChanged(from: target, to: updated)
    precondition(!same && changed)
    var resets = 0
    func replace(with source: URL, updating: Bool = true, processCheck: () -> Bool? = { false },
                 running: () throws -> [Installation]? = { [] }) throws {
        let staged = root.appendingPathComponent("Stage-\(UUID()).app")
        try files.copyItem(at: source, to: staged)
        try install(staged, at: target, previous: Installation(target), updating: updating,
                    backupDirectory: backups, running: running, processCheck: processCheck) {
            precondition(files.contentsEqual(atPath: target.path, andPath: source.path))
            resets += 1
        }
    }
    try replace(with: original, processCheck: { preconditionFailure("Identical bundles need no process scan") })
    precondition(rejects(try replace(with: updated, running: { nil })))
    precondition(rejects(try replace(with: updated, running: { [development] })))
    let damaged = try signed("Damaged", contents: "before")
    try Data("after".utf8).write(to: damaged.appendingPathComponent("Contents/Resources/message"))
    precondition(rejects(try guide(Installation(damaged)!, explicit: true)))
    precondition(launches.count == 2)
    precondition(rejects(try replace(with: damaged)))
    precondition(rejects(try signingIdentityChanged(from: damaged, to: updated)))
    precondition(files.contentsEqual(atPath: target.path, andPath: original.path) && resets == 0)
    // Simulate a visible session with an empty Launch Services result and
    // independent evidence of a running process or an unavailable process list.
    for result: Bool? in [true, nil] {
        precondition(rejects(try replace(with: updated, processCheck: { result })))
        precondition(files.contentsEqual(atPath: target.path, andPath: original.path) && resets == 0)
    }
    try replace(with: updated)
    let saved = try files.contentsOfDirectory(at: backups, includingPropertiesForKeys: [])
    precondition(saved.count == 1 && files.contentsEqual(atPath: original.path, andPath: saved[0].path))
    precondition(resets == 1)
    try replace(with: updated)
    try replace(with: original, updating: false, processCheck: { preconditionFailure("make app never resets") })
    precondition(resets == 1)

    // An app can start during the backup or immediately after replacement.
    // Neither race may clear a live instance's permission.
    for startsAt in [2, 3] {
        var checks = 0
        precondition(rejects(try replace(with: updated, running: {
            checks += 1
            return checks < startsAt ? [] : [development]
        })))
        let expected = startsAt == 2 ? original : updated
        precondition(files.contentsEqual(atPath: target.path, andPath: expected.path))
        precondition(resets == 1)
    }
    // Launch Services still sees no apps. A second check must also guard
    // against a process appearing during the backup or right after the swap.
    for startsAt in [2, 3] {
        var checks = 0
        precondition(rejects(try replace(with: original, processCheck: {
            checks += 1
            return checks == startsAt
        })))
        let expected = startsAt == 2 ? updated : original
        precondition(files.contentsEqual(atPath: target.path, andPath: expected.path))
        precondition(checks == startsAt && resets == 1)
    }
    precondition(rejects(try guide(custom, explicit: true)))
    precondition(launches.count == 2)
    print("Package paths, guide selection, versions, signatures and simulated Accessibility resets passed.")
}
