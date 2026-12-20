import AppKit
import Testing
@testable import CommandTab

// Swift Testing owns the run loop. Keep AppKit local to the test process.
@MainActor private let setupApplication: Void = {
    let application = NSApplication.shared
    if !application.isRunning {
        application.setActivationPolicy(.accessory)
        application.finishLaunching()
    }
}()

// Run in the test process only. No system-wide permission, hot key or external app required.
@Test @MainActor func sameApplicationWindowsWithIdenticalTitles() throws {
    _ = setupApplication
    let title = UUID().uuidString
    var windows: [NSWindow] = []
    defer { windows.forEach { $0.close() } }
    for _ in 0..<3 {
        let window = NSWindow(
            contentRect: NSRect(x: -16000, y: -16000, width: 600, height: 380),
            styleMask: [.titled, .resizable, .miniaturizable], backing: .buffered, defer: false
        )
        window.title = title
        window.alphaValue = 0
        window.isReleasedWhenClosed = false
        window.orderBack(nil)
        windows.append(window)
    }

    func candidates() -> [DesktopWindow] {
        DesktopWindow.windows(of: .current).filter { $0.title == title }
    }
    let original = candidates()
    try #require(original.count == 3)
    #expect(Set(original.map(\.id)).count == 3)
    #expect(Set(candidates().map(\.id)) == Set(original.map(\.id)))

    var state = SwitcherState<DesktopWindow>()
    for window in original {
        try #require(window.makeMain())
        let focused = try #require(DesktopWindow.focused(in: getpid()))
        #expect(focused == window.id)
        state.noteFocus(focused)
    }

    // Give this accessory process a stand-in host. The windows and their AX
    // handles are real. Only the visible list is simulated (test alpha is 0).
    let host = TestProcess(-1, .regular, "/Example/Client")
    let source = WindowSource(.current, application: host)
    let entries = try windows.map { window -> WindowStack.Entry in
        let rows = try #require(CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(window.windowNumber))
            as? [[String: Any]])
        let bounds = try #require(rows.first?[kCGWindowBounds as String] as? NSDictionary)
        let frame = try #require(CGRect(dictionaryRepresentation: bounds))
        return WindowStack.Entry(pid: getpid(), frame: frame)
    }
    let snapshot = DesktopWindow.snapshot(in: WindowStack(entries: entries), sources: [source], front: host)
    #expect(Set(snapshot.windows.map(\.id)) == Set(original.map(\.id)))
    #expect(snapshot.windows.allSatisfy { $0.app === host })
    #expect(snapshot.focused == original[2].id)
    let single = DesktopWindow.snapshot(in: WindowStack(entries: [entries[0]]), sources: [source], front: host)
    #expect(single.windows.count == 1)
    // No real on-screen surface remains at commit time.
    #expect(single.windows.first?.makeMain() == false)

    // The same three windows remain open. A tap must toggle just the last two.
    for expected in [original[1], original[2], original[1]] {
        state.advance { (candidates(), DesktopWindow.focused(in: getpid())) }
        let result = state.finish()
        let target = try #require(result)
        #expect(target.id == expected.id)
        try #require(target.makeMain())
        #expect(DesktopWindow.focused(in: getpid()) == expected.id)
    }
    // A second Tab during one gesture reaches the third window, without moving focus first.
    for _ in 0..<2 { state.advance { (candidates(), DesktopWindow.focused(in: getpid())) } }
    #expect(DesktopWindow.focused(in: getpid()) == original[1].id)
    let result = state.finish()
    let selected = try #require(result)
    #expect(selected.id == original[0].id)

    // Entering Mission Control during validation must stop the first AX write.
    var checked = false
    #expect(!selected.makeMain(ifAllowed: { checked = true; return false }))
    #expect(checked)
    #expect(DesktopWindow.focused(in: getpid()) == original[1].id)

    try verifyQueuedTargets(original)
    windows.forEach { $0.close() }
    windows.removeAll()
    #expect(!selected.makeMain())
}

// Reuse the three real AX handles. Only the destination of a raise is recorded.
@MainActor private func verifyQueuedTargets(_ windows: [DesktopWindow]) throws {
    try #require(DesktopWindow.focused(in: getpid()) == windows[1].id)
    let queue = DispatchQueue(label: "test.targets")
    var targets: [AXUIElement] = []
    var allowed = true
    let store = WindowStore(queue: queue, snapshot: {
        ([windows[0], windows[2], windows[1]], windows[0].id)
    }, canSwitch: { allowed }, checkMinimized: {
        Issue.record("Nonempty desktops should not trigger the minimized scan")
        return false
    }, raise: { target, stillAllowed in
        if stillAllowed() { targets.append(target.id) }
    })
    store.observe(.current, resolve: { WindowSource($0) })
    queue.sync {}
    #expect(store.activationSource?.pid == getpid())
    // The previously focused window must outrank the second entry in the list.
    queue.suspend()
    store.advance { _ in }
    store.finish(.commit) { #expect($0 == nil) }
    store.advance { _ in }
    store.finish(.cancel) { _ in Issue.record("Unexpected commit") }
    queue.resume()
    queue.sync {}
    #expect(targets == [windows[1].id])

    queue.suspend()
    store.advance { _ in }
    store.finish(.commit) { _ in }
    store.finish(.invalidate) { _ in }
    queue.resume()
    queue.sync {}
    #expect(targets == [windows[1].id])

    for index in [99, 2] {
        store.advance { _ in }
        store.finish(.commit, clicked: index) { #expect($0 == nil) }
    }
    queue.sync {}
    #expect(targets == [windows[1].id, windows[2].id])

    // Entering an overview after enumeration must suppress both a release
    // and a click. Leaving it should allow a fresh gesture immediately.
    for click in [nil, 1] as [Int?] {
        store.advance { _ in }
        queue.sync { allowed = false }
        store.finish(.commit, clicked: click) { #expect($0 == nil) }
        queue.sync { allowed = true }
    }
    #expect(targets == [windows[1].id, windows[2].id])
    store.advance { _ in }
    store.finish(.commit) { #expect($0 == nil) }
    queue.sync {}
    #expect(targets.last == windows[1].id)
    #expect(targets.count == 3)

    // A helper that rejects both AX notifications still shares activation with its host.
    let host = TestProcess(-1, .regular, "/Example/Client")
    store.observe(.current, resolve: { WindowSource($0, application: host) },
                  addNotification: { _, _, _, _ in .notificationUnsupported })
    queue.sync {}
    #expect(store.activationSource?.application === host)
    #expect(!CommandTab.isExternalActivation(host.processIdentifier, previous: getpid(), source: store.activationSource))
    store.stop()
    queue.sync {}
    #expect(store.activationSource == nil)
}

@Test @MainActor func minimizedWindowIsDetectedButNeverRestoredByHintOrCommit() async throws {
    _ = setupApplication
    let window = NSWindow(
        contentRect: NSRect(x: -16000, y: -16000, width: 420, height: 300),
        styleMask: [.titled, .miniaturizable], backing: .buffered, defer: false
    )
    let title = UUID().uuidString
    window.title = title
    window.alphaValue = 0
    window.isReleasedWhenClosed = false
    window.orderBack(nil)
    defer { window.close() }
    let before = DesktopWindow.windows(of: .current).first { $0.title == title }
    let target = try #require(before)
    #expect(!DesktopWindow.hasMinimizedWindow(in: .current))
    window.miniaturize(nil)
    let deadline = Date(timeIntervalSinceNow: 2)
    while !window.isMiniaturized && Date() < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
    try #require(window.isMiniaturized)
    #expect(DesktopWindow.hasMinimizedWindow(in: .current))
    // Keep the test host's accessory policy unchanged. Only regular apps count for the hint.
    let regular = NSRunningApplication.current.activationPolicy == .regular
    #expect(DesktopWindow.hasMinimizedWindows(in: [.current]) == regular)
    #expect(window.isMiniaturized)
    #expect(!DesktopWindow.windows(of: .current).contains { $0.id == target.id })
    #expect(!target.makeMain())
    #expect(window.isMiniaturized)
}
