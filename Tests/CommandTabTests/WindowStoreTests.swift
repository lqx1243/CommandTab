import AppKit
import Testing
import os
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
        let store = WindowStore(queue: queue, snapshot: { ([], nil) }, canSwitch: { true }, checkMinimized: { true })
        var results: [Bool] = []
        queue.suspend()
        store.advance { _ in }
        store.finish(.commit) { if let hint = $0 { results.append(hint) } }
        store.advance { _ in }
        store.finish(end) { _ in Issue.record("Cancelled gesture committed") }
        queue.resume()
        await drainStore(queue)
        #expect(results == (end == .cancel ? [true] : []))

        store.advance { _ in }
        store.finish(.commit) { if let hint = $0 { results.append(hint) } }
        await drainStore(queue)
        #expect(results.count == (end == .cancel ? 2 : 1))
    }
}

@Test @MainActor func stopInvalidatesQueuedWorkAndEmptyHintsAreReadOncePerGesture() async {
    let queue = DispatchQueue(label: "test.stop")
    var checks = 0
    let store = WindowStore(queue: queue, snapshot: { ([], nil) }, canSwitch: { true }, checkMinimized: {
        checks += 1
        return checks == 1
    })
    var hints: [Bool] = []
    queue.suspend()
    for _ in 0..<3 {
        store.advance { if case let .empty(value) = $0 { hints.append(value) } }
    }
    store.finish(.commit) { #expect($0 == nil) }
    store.stop()
    queue.resume()
    await drainStore(queue)
    #expect(hints == [true, true, true])
    #expect(checks == 1)
    store.advance { _ in }
    store.finish(.commit) { if let hint = $0 { hints.append(hint) } }
    await drainStore(queue)
    #expect(hints == [true, true, true, false])
}

// The delegate uses its real queue and panel, but never starts the status item,
// posts events or checks another app's windows. UI deadlines are simulated.
@MainActor private final class GestureFixture {
    let queue = DispatchQueue(label: "test.delegate")
    let start = DispatchTime.now()
    var jobs: [(deadline: DispatchTime, run: @MainActor @Sendable () -> Void)] = []
    var held = true
    let panel: OffscreenPanel
    let switcher: SwitcherPanel
    let minimized: Bool
    let allowed = OSAllocatedUnfairLock(initialState: true)
    let sawOverview = OSAllocatedUnfairLock(initialState: false)
    lazy var app = CommandTab(
        store: WindowStore(queue: queue, snapshot: { [allowed] in allowed.withLock { $0 } ? ([], nil) : nil },
                           canSwitch: { [allowed, sawOverview] in
                               let result = allowed.withLock { $0 }
                               if !result { sawOverview.withLock { $0 = true } }
                               return result
                           },
                           checkMinimized: { [minimized] in minimized }),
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
    // This preview is scheduled before two more steps arrive together.
    await drainStore(test.queue)
    try #require(test.jobs.count == 1)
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
    await drainStore(test.queue)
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

@Test @MainActor func cancelledBeforeEnumerationFinishesSkipsSchedulingAndPanelCleanup() async {
    let test = GestureFixture()
    let initialDismissals = test.panel.dismissals
    test.queue.suspend()
    test.app.advance()
    test.app.endGesture(.cancel)
    test.queue.resume()
    await drainStore(test.queue)
    #expect(test.jobs.isEmpty)
    #expect(test.panel.dismissals == initialDismissals)
    #expect(!test.panel.isVisible)
}

@Test(arguments: [false, true]) @MainActor
func emptyQuickTapUsesHintDeadlineAndOldTimerCannotDismissNewNotice(_ minimized: Bool) async throws {
    let test = GestureFixture(minimized: minimized)
    let initialDismissals = test.panel.dismissals
    test.app.advance()
    test.held = false
    test.app.endGesture(.commit)
    await drainStore(test.queue)
    // The commit needs a dismissal timer but no delayed preview.
    try #require(test.jobs.count == 1)
    #expect(test.panel.isVisible)
    #expect(test.panel.dismissals == initialDismissals)
    #expect(test.jobs[0].deadline == test.start + .milliseconds(minimized ? 1600 : 850))
    test.held = true
    test.app.advance()
    await drainStore(test.queue)
    try #require(test.jobs.count == 2)
    #expect(!test.panel.isVisible)
    #expect(test.panel.dismissals == initialDismissals + 1)
    test.jobs[1].run()
    test.jobs[0].run()
    test.switcher.finishAnimations()
    #expect(test.panel.isVisible)
    test.app.endGesture(.commit)
    await drainStore(test.queue)
    try #require(test.jobs.count == 3)
    test.jobs[2].run()
    test.switcher.finishAnimations()
    #expect(!test.panel.isVisible)
}

@Test @MainActor func unavailableSnapshotDoesNotScanOrResumeOnRepeat() async {
    let queue = DispatchQueue(label: "test.overviewStart")
    var snapshots = 0, scans = 0
    let store = WindowStore(queue: queue, snapshot: {
        snapshots += 1
        return snapshots == 1 ? nil : ([], nil)
    }, canSwitch: { true }, checkMinimized: {
        scans += 1
        return true
    })
    // Even if the overview ends before key-up, this gesture has no snapshot.
    for _ in 0..<3 {
        store.advance { preview in
            if let preview { Issue.record("Unexpected preview: \(preview)") }
        }
    }
    store.finish(.commit) { #expect($0 == nil) }
    await drainStore(queue)
    #expect(snapshots == 1)
    #expect(scans == 0)

    store.advance { _ in }
    store.finish(.commit) { #expect($0 == true) }
    await drainStore(queue)
    #expect(snapshots == 2)
    #expect(scans == 1)
}

@Test @MainActor func enteringOverviewAfterMinimizedScanSuppressesQuickNotice() async {
    let queue = DispatchQueue(label: "test.overviewRelease")
    var allowed = true
    let store = WindowStore(queue: queue, snapshot: { ([], nil) }, canSwitch: { allowed },
                            checkMinimized: { allowed = false; return true })
    store.advance { _ in }
    var finished = false
    store.finish(.commit) {
        #expect($0 == nil)
        finished = true
    }
    await drainStore(queue)
    #expect(finished)
}

@Test @MainActor func blockedQuickTapCannotCommitAfterTheAXQueueCatchesUp() async throws {
    let test = GestureFixture(minimized: true)
    test.queue.suspend()
    do {
        defer { test.queue.resume() }
        test.allowed.withLock { $0 = false }
        test.app.advance()
        test.app.endGesture(.commit)
        let deadline = ContinuousClock.now + .seconds(2)
        while !test.sawOverview.withLock({ $0 }) && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(test.sawOverview.withLock { $0 })
        test.allowed.withLock { $0 = true }
    }
    await drainStore(test.queue)
    for job in test.jobs { job.run() }
    #expect(!test.panel.isVisible)
}

@Test(arguments: [false, true]) @MainActor
func overviewDismissesHeldOrReleasedPanelAndInvalidatesOldCallbacks(_ released: Bool) async throws {
    let test = GestureFixture(minimized: true)
    test.app.advance()
    await drainStore(test.queue)
    try #require(test.jobs.count == 1)
    test.jobs[0].run()
    if released {
        test.app.endGesture(.commit)
        await drainStore(test.queue)
    }
    try #require(test.panel.isVisible)
    let stale = test.jobs
    test.allowed.withLock { $0 = false }
    let deadline = ContinuousClock.now + .seconds(2)
    while test.panel.isVisible && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(!test.panel.isVisible)
    test.allowed.withLock { $0 = true }
    if !released { test.app.endGesture(.commit) }
    await drainStore(test.queue)
    for job in stale { job.run() }
    #expect(!test.panel.isVisible)

    test.app.advance()
    await drainStore(test.queue)
    try #require(test.jobs.count == stale.count + 1)
    test.jobs.last?.run()
    #expect(test.panel.isVisible)
    test.app.endGesture(.cancel)
    await drainStore(test.queue)
}
