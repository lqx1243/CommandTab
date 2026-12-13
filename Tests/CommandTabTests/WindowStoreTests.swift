import AppKit
import Testing
@testable import CommandTab

@Test func bothWindowNotificationsAreAttemptedEvenWhenTheFirstSucceeds() {
    for focused in [AXError.success, .notificationUnsupported] {
        for main in [AXError.success, .notificationUnsupported] {
            var names: [String] = []
            let keep = WindowStore.registerNotifications { name in
                names.append(name as String)
                return name as String == kAXFocusedWindowChangedNotification ? focused : main
            }
            #expect(names == [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification])
            #expect(keep == (focused == .success || main == .success))
        }
    }
}

@Test func mainOnlyApplicationsSupplyAnIdentityWhenFocusedWindowIsMissing() {
    // Use distinct local AX handles as stand-ins. No requests leave the test.
    let main = AXUIElementCreateApplication(getpid())
    let focused = AXUIElementCreateSystemWide()
    func onlyMain(_ name: String) -> CFTypeRef? { name == kAXMainWindowAttribute ? main : nil }
    #expect(DesktopWindow.focusTarget(fallbackToMain: true, read: onlyMain) == main)
    #expect(DesktopWindow.focusTarget(fallbackToMain: false, read: onlyMain) == nil)
    let result = DesktopWindow.focusTarget(fallbackToMain: true) { name in
        name == kAXFocusedWindowAttribute ? focused : main
    }
    #expect(result == focused)
}

// Wait for a serial batch and the UI callbacks it enqueued, without blocking AppKit.
private func drainStore(_ queue: DispatchQueue) async {
    await withCheckedContinuation { continuation in
        queue.async { DispatchQueue.main.async { continuation.resume() } }
    }
}

@Test @MainActor func queuedReleaseSurvivesOnlyAnOrdinaryCancellation() async {
    for end in [WindowStore.End.cancel, .invalidate] {
        let queue = DispatchQueue(label: "test.pendingRelease")
        let store = WindowStore(queue: queue, snapshot: { ([], nil) }, checkMinimized: { true })
        var results: [Bool] = []
        queue.suspend()
        store.advance { _ in }
        store.finish(.commit) { results.append($0) }
        store.advance { _ in }
        store.finish(end) { _ in Issue.record("Cancelled gesture committed") }
        queue.resume()
        await drainStore(queue)
        #expect(results == (end == .cancel ? [true] : []))

        store.advance { _ in }
        store.finish(.commit) { results.append($0) }
        await drainStore(queue)
        #expect(results.count == (end == .cancel ? 2 : 1))
    }
}

@Test @MainActor func stopInvalidatesQueuedWorkAndEmptyHintsAreReadOncePerGesture() async {
    let queue = DispatchQueue(label: "test.stop")
    var checks = 0
    let store = WindowStore(queue: queue, snapshot: { ([], nil) }, checkMinimized: {
        checks += 1
        return checks == 1
    })
    var hints: [Bool] = []
    queue.suspend()
    for _ in 0..<3 {
        store.advance { if case let .empty(value) = $0 { hints.append(value) } }
    }
    store.finish(.commit) { _ in Issue.record("Committed after stop") }
    store.stop()
    queue.resume()
    await drainStore(queue)
    #expect(hints == [true, true, true])
    #expect(checks == 1)
    store.advance { _ in }
    store.finish(.commit) { hints.append($0) }
    await drainStore(queue)
    #expect(hints == [true, true, true, false])
}

// The delegate uses its real queue and panel, but never starts the status item,
// posts events, checks another app's windows, or waits for a wall-clock deadline.
@MainActor private final class GestureFixture {
    let queue = DispatchQueue(label: "test.delegate")
    let start = DispatchTime.now()
    var jobs: [(deadline: DispatchTime, run: @MainActor @Sendable () -> Void)] = []
    var held = true
    let panel: OffscreenPanel
    let switcher: SwitcherPanel
    let minimized: Bool
    lazy var app = CommandTab(
        store: WindowStore(queue: queue, snapshot: { ([], nil) }, checkMinimized: { [minimized] in minimized }),
        panel: switcher, now: { [unowned self] in start },
        schedule: { [unowned self] in jobs.append(($0, $1)) },
        commandDown: { [unowned self] in held }
    )

    init(minimized: Bool = false) {
        _ = NSApplication.shared
        self.minimized = minimized
        panel = OffscreenPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: true)
        switcher = SwitcherPanel(panel: panel)
    }
}

@Test @MainActor func onlyLatestHeldStepCanPresentAfterTheInitialDelay() async throws {
    let test = GestureFixture()
    test.app.advance()
    test.app.advance()
    await drainStore(test.queue)
    try #require(test.jobs.count == 2)
    #expect(test.jobs.allSatisfy { $0.deadline == test.start + .milliseconds(110) })
    #expect(!test.panel.isVisible)
    test.jobs[0].run()
    #expect(!test.panel.isVisible)
    test.jobs[1].run()
    #expect(test.panel.isVisible)
    test.app.endGesture(.cancel)
    await drainStore(test.queue)
    #expect(!test.panel.isVisible)
    #expect(test.jobs.count == 2)
}

@Test @MainActor func stalePreviewsCannotShowAfterCancellationOrCommandRelease() async throws {
    let test = GestureFixture()
    test.app.advance()
    test.app.endGesture(.invalidate)
    test.app.advance()
    await drainStore(test.queue)
    try #require(test.jobs.count == 2)
    test.jobs[0].run()
    #expect(!test.panel.isVisible)
    test.held = false
    test.jobs[1].run()
    #expect(!test.panel.isVisible)
    test.app.endGesture(.cancel)
    await drainStore(test.queue)
    #expect(test.jobs.count == 2)
}

@Test(arguments: [false, true]) @MainActor
func emptyQuickTapUsesHintDeadlineAndOldTimerCannotDismissNewNotice(_ minimized: Bool) async throws {
    let test = GestureFixture(minimized: minimized)
    test.app.advance()
    test.held = false
    test.app.endGesture(.commit)
    await drainStore(test.queue)
    try #require(test.jobs.count == 2)
    #expect(test.panel.isVisible)
    #expect(test.jobs[1].deadline == test.start + .milliseconds(minimized ? 1600 : 850))
    test.held = true
    test.app.advance()
    await drainStore(test.queue)
    try #require(test.jobs.count == 3)
    test.jobs[0].run()
    #expect(!test.panel.isVisible)
    test.jobs[2].run()
    test.jobs[1].run()
    test.switcher.finishAnimations()
    #expect(test.panel.isVisible)
    test.app.endGesture(.commit)
    await drainStore(test.queue)
    try #require(test.jobs.count == 4)
    test.jobs[3].run()
    test.switcher.finishAnimations()
    #expect(!test.panel.isVisible)
}
