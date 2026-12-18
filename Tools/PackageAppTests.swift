// make test-package uses only temporary plists and simulated running copies.
func testPackaging() throws {
    let root = files.temporaryDirectory.appendingPathComponent("CommandTab-test-\(UUID())")
    try files.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: root) }

    func fixture(_ path: String, _ version: String = "0.5.9", _ build: String = "12",
                 identifier: String = bundleID) throws -> URL {
        let url = root.appendingPathComponent(path)
        let contents = url.appendingPathComponent("Contents")
        try files.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": identifier, "CFBundleExecutable": "CommandTab",
                    "CFBundleShortVersionString": version, "CFBundleVersion": build]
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

    let newer = try Installation(fixture("System/New.app", "0.5.10", "1"))!
    let both = try discover()
    precondition(Set(both) == [newer.id, renamed.id])
    let lowerBuild = try Installation(fixture("Earlier.app", "0.5.9", "9"))!
    let invalid = try Installation(fixture("Invalid.app", "0.5.9", "1..0"))!
    let invalidVersion = try Installation(fixture("InvalidVersion.app", "0.5.beta"))!
    try renamed.checkUpgrade(to: newer)
    try renamed.checkUpgrade(to: development)
    precondition(rejects(try newer.checkUpgrade(to: renamed)))
    precondition(rejects(try renamed.checkUpgrade(to: lowerBuild)))
    precondition(rejects(try invalid.checkUpgrade(to: newer)))
    precondition(rejects(try renamed.checkUpgrade(to: invalidVersion)))
    print("Package destination, running-copy and version checks passed.")
}

// A secondary display may have a negative origin. No UI or settings are opened.
@MainActor func testGuidePlacement() {
    let screen = NSRect(x: -1440, y: 50, width: 1440, height: 900)
    for (window, symbol) in [
        (NSRect(x: -1140, y: 325, width: 840, height: 600), "arrow.up.circle.fill"),
        (NSRect(x: -1400, y: 80, width: 850, height: 840), "arrow.left.circle.fill"),
        (NSRect(x: -900, y: 80, width: 850, height: 840), "arrow.right.circle.fill"),
        (NSRect(x: -1290, y: 60, width: 1100, height: 550), "arrow.down.circle.fill")
    ] {
        let (origin, image) = LoginGuide.placement(beside: window, visible: screen)
        let card = NSRect(origin: origin, size: LoginGuide.size)
        precondition(screen.contains(card) && !card.intersects(window) && image == symbol)
    }
    for frame in [nil, screen, NSRect(x: 200, y: 20, width: 450, height: 500)] {
        let (origin, symbol) = LoginGuide.placement(beside: frame, visible: screen)
        precondition(screen.contains(NSRect(origin: origin, size: LoginGuide.size)))
        precondition(symbol == "gearshape.fill")
    }
    print("Login guide placement checks passed.")
}
