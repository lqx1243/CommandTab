import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import Testing
@testable import CommandTab

private let tab = Int64(kVK_Tab)

@Test @MainActor func delegateCancelsSwitchingOnlyWhenAnotherApplicationActivates() throws {
    _ = NSApplication.shared
    let delegate = CommandTab()
    let keys = HotKeys { _ in }
    defer { keys.stop() }
    func activate(_ app: NSRunningApplication) {
        let notification = Notification(name: NSWorkspace.didActivateApplicationNotification,
                                        userInfo: [NSWorkspace.applicationUserInfoKey: app])
        delegate.handleActivation(notification, keys: keys)
    }
    // A prohibited process never requests a live AX observer.
    let first = TestProcess(-1, .prohibited, nil)
    activate(first)
    let captured = try routeTab(keys, .keyDown, .maskCommand)
    try #require(captured && keys.hasGesture)
    activate(.current)
    activate(first)
    #expect(keys.hasGesture)
    activate(TestProcess(-2, .prohibited, nil))
    #expect(!keys.hasGesture)
    let release = try routeTab(keys, .keyUp, [])
    #expect(release)
}

@Test func copyPasteAndOtherTabShortcutsPassThrough() {
    var filter = ShortcutFilter()
    for key in [kVK_ANSI_C, kVK_ANSI_V] {
        #expect(filter.route(.keyDown, keyCode: Int64(key), flags: .maskCommand, repeating: false) == .pass)
        #expect(filter.route(.keyUp, keyCode: Int64(key), flags: .maskCommand, repeating: false) == .pass)
    }
    let combinations: [CGEventFlags] = [
        [], .maskAlternate, .maskControl, .maskShift,
        [.maskCommand, .maskAlternate], [.maskCommand, .maskControl], [.maskCommand, .maskShift],
        [.maskCommand, .maskSecondaryFn],
    ]
    for flags in combinations {
        #expect(filter.route(.keyDown, keyCode: tab, flags: flags, repeating: false) == .pass)
        #expect(filter.route(.keyUp, keyCode: tab, flags: flags, repeating: false) == .pass)
    }
}

@Test func commandTabConsumesRepeatsAndAllowsAnotherTapWhileCommandIsHeld() {
    var filter = ShortcutFilter()
    for _ in 0..<2 {
        #expect(filter.route(.keyDown, keyCode: tab, flags: .maskCommand, repeating: false) == .press)
        #expect(filter.route(.keyDown, keyCode: tab, flags: .maskCommand, repeating: true) == .consume)
        #expect(filter.route(.keyUp, keyCode: tab, flags: .maskCommand, repeating: false) == .release)
    }
    #expect(filter.route(.keyUp, keyCode: tab, flags: [], repeating: false) == .pass)
}

@Test func capsLockDoesNotBlockSwitchingWhenCommandIsReleasedFirst() {
    var filter = ShortcutFilter()
    let flags: CGEventFlags = [.maskCommand, .maskAlphaShift]
    #expect(filter.route(.keyDown, keyCode: tab, flags: flags, repeating: false) == .press)
    #expect(filter.route(.flagsChanged, keyCode: Int64(kVK_Command), flags: .maskAlphaShift, repeating: false) == .pass)
    #expect(filter.route(.keyDown, keyCode: tab, flags: .maskAlphaShift, repeating: true) == .consume)
    #expect(filter.route(.keyUp, keyCode: tab, flags: .maskAlphaShift, repeating: false) == .release)
    #expect(filter.route(.keyDown, keyCode: tab, flags: .maskAlphaShift, repeating: false) == .pass)
}

@Test func pressingCommandDuringAnOrdinaryTabRepeatDoesNotStartSwitching() {
    var filter = ShortcutFilter()
    #expect(filter.route(.keyDown, keyCode: tab, flags: [], repeating: false) == .pass)
    #expect(filter.route(.keyDown, keyCode: tab, flags: .maskCommand, repeating: true) == .pass)
    #expect(filter.route(.keyUp, keyCode: tab, flags: .maskCommand, repeating: false) == .pass)
}

@Test func unrelatedEventsNeverStartOrEndACommandTabPress() {
    var filter = ShortcutFilter()
    #expect(filter.route(.mouseMoved, keyCode: tab, flags: .maskCommand, repeating: false) == .pass)
    #expect(filter.route(.keyDown, keyCode: tab, flags: .maskCommand, repeating: false) == .press)
    #expect(filter.route(.leftMouseDown, keyCode: tab, flags: .maskCommand, repeating: false) == .pass)
    #expect(filter.route(.keyUp, keyCode: Int64(kVK_ANSI_C), flags: .maskCommand, repeating: false) == .pass)
    #expect(filter.route(.keyUp, keyCode: tab, flags: [], repeating: false) == .release)
}

@Test func quickTapAdvancesOnceAndCommitsOnlyOnCommandRelease() {
    let start = ContinuousClock.now
    var session = HotKeys.Session.idle
    #expect(session.press(at: start) == .forward)
    session.releaseTab()
    #expect(session.tick(at: start + .seconds(1), commandDown: true) == nil)
    #expect(session.tick(at: start + .seconds(2), commandDown: false) == .commit)
    #expect(session.tick(at: start + .seconds(3), commandDown: false) == nil)
}

@Test func holdRepeatsOnItsOwnScheduleAndIgnoresSystemRepeat() {
    let start = ContinuousClock.now
    var session = HotKeys.Session.idle
    #expect(session.press(at: start) == .forward)
    #expect(session.press(at: start + .milliseconds(300)) == nil)
    #expect(session.tick(at: start + .milliseconds(429), commandDown: true) == nil)
    #expect(session.tick(at: start + .milliseconds(430), commandDown: true) == .forward)
    #expect(session.tick(at: start + .milliseconds(669), commandDown: true) == nil)
    #expect(session.tick(at: start + .milliseconds(670), commandDown: true) == .forward)
    #expect(session.tick(at: start + .milliseconds(910), commandDown: false) == .commit)
}

@Test func sustainedHoldAcceleratesGraduallyAndStopsAtTheMinimumInterval() {
    let start = ContinuousClock.now
    for (held, interval) in [(1000, 240), (1375, 210), (1750, 180), (2125, 150), (2500, 120), (8000, 120)] {
        var session = HotKeys.Session.idle
        let now = start + .milliseconds(held)
        #expect(session.press(at: start) == .forward)
        #expect(session.tick(at: now, commandDown: true) == .forward)
        #expect(session.tick(at: now + .milliseconds(interval - 1), commandDown: true) == nil)
        #expect(session.tick(at: now + .milliseconds(interval), commandDown: true) == .forward)
    }
}

@Test func releasingTabResetsAccelerationWhileCommandIsStillDown() {
    let start = ContinuousClock.now
    var session = HotKeys.Session.idle
    #expect(session.press(at: start) == .forward)
    #expect(session.tick(at: start + .seconds(3), commandDown: true) == .forward)
    session.releaseTab()
    let again = start + .seconds(4)
    #expect(session.press(at: again) == .forward)
    #expect(session.tick(at: again + .milliseconds(429), commandDown: true) == nil)
    #expect(session.tick(at: again + .milliseconds(430), commandDown: true) == .forward)
    #expect(session.tick(at: again + .milliseconds(669), commandDown: true) == nil)
    #expect(session.tick(at: again + .milliseconds(670), commandDown: true) == .forward)
}

@Test func anotherTabPressAdvancesImmediatelyAndRestartsHoldDelay() {
    let start = ContinuousClock.now
    var session = HotKeys.Session.idle
    #expect(session.press(at: start) == .forward)
    session.releaseTab()
    #expect(session.press(at: start + .milliseconds(100)) == .forward)
    #expect(session.tick(at: start + .milliseconds(430), commandDown: true) == nil)
    #expect(session.tick(at: start + .milliseconds(530), commandDown: true) == .forward)
    session.releaseTab()
    #expect(session.tick(at: start + .seconds(1), commandDown: true) == nil)
}

@Test func delayedTimerDoesNotCatchUpOrCommitTwice() {
    let start = ContinuousClock.now
    var session = HotKeys.Session.idle
    #expect(session.press(at: start) == .forward)
    #expect(session.tick(at: start + .seconds(2), commandDown: true) == .forward)
    #expect(session.tick(at: start + .milliseconds(2010), commandDown: true) == nil)
    #expect(session.tick(at: start + .seconds(3), commandDown: false) == .commit)
    session.releaseTab()
    #expect(session.tick(at: start + .seconds(4), commandDown: false) == nil)
    #expect(session.press(at: start + .seconds(5)) == .forward)
}

@Test func timerSleepsUntilRepeatDeadlineOrLowFrequencyReleaseCheck() {
    let start = ContinuousClock.now
    var session = HotKeys.Session.idle
    #expect(session.nextCheckDelay(at: start) == nil)
    #expect(session.press(at: start) == .forward)
    #expect(session.nextCheckDelay(at: start) == 0.43)
    #expect(session.nextCheckDelay(at: start + .milliseconds(400)) == 0.03)
    let first = start + .milliseconds(430)
    #expect(session.tick(at: first, commandDown: true) == .forward)
    #expect(session.nextCheckDelay(at: first) == 0.24)
    session.releaseTab()
    #expect(session.nextCheckDelay(at: first) == 0.25)
    #expect(session.tick(at: first, commandDown: false) == .commit)
    #expect(session.nextCheckDelay(at: first) == nil)
}

// Direct routing only. Never register a tap or post events to the system.
@MainActor private func routeTab(_ keys: HotKeys, _ type: CGEventType, _ flags: CGEventFlags,
                                 repeating: Bool = false) throws -> Bool {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Tab), keyDown: type == .keyDown))
    event.flags = flags
    event.setIntegerValueField(.keyboardEventAutorepeat, value: repeating ? 1 : 0)
    return keys.consume(type, event: event)
}

private func drainHotKeyActions() async {
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
}

private let modifiers: [CGEventFlags] = [.maskShift, .maskAlternate, .maskControl, .maskSecondaryFn]

@Test(arguments: modifiers) @MainActor
func otherTabCombinationBetweenPressesPassesThroughAndCancelsSelection(_ extra: CGEventFlags) async throws {
    var actions: [HotKeys.Action] = []
    let keys = HotKeys { actions.append($0) }
    let combination: CGEventFlags = [.maskCommand, extra]
    #expect(try routeTab(keys, .keyDown, .maskCommand))
    #expect(try routeTab(keys, .keyUp, .maskCommand))
    await drainHotKeyActions()
    #expect(actions == [.forward])
    #expect(try !routeTab(keys, .flagsChanged, combination))
    #expect(keys.hasGesture)
    #expect(try !routeTab(keys, .keyDown, combination))
    #expect(!keys.hasGesture)
    #expect(try !routeTab(keys, .keyDown, combination, repeating: true))
    #expect(try !routeTab(keys, .keyUp, combination))
    #expect(try !routeTab(keys, .flagsChanged, []))
    await drainHotKeyActions()
    #expect(actions == [.forward, .interrupted])
}

@Test(arguments: modifiers) @MainActor
func addingModifierDuringHoldCancelsButKeepsCapturedTabPaired(_ extra: CGEventFlags) async throws {
    var actions: [HotKeys.Action] = []
    let keys = HotKeys { actions.append($0) }
    let combination: CGEventFlags = [.maskCommand, extra]
    #expect(try routeTab(keys, .keyDown, .maskCommand))
    #expect(try !routeTab(keys, .flagsChanged, combination))
    #expect(!keys.hasGesture)
    #expect(try routeTab(keys, .keyDown, combination, repeating: true))
    #expect(try !routeTab(keys, .flagsChanged, []))
    #expect(try routeTab(keys, .keyUp, []))
    await drainHotKeyActions()
    #expect(actions == [.interrupted])
}

@Test @MainActor func missingModifierNotificationsAreCaughtByRepeatAndReleaseChecks() async throws {
    var actions: [HotKeys.Action] = []
    let keys = HotKeys { actions.append($0) }
    #expect(try routeTab(keys, .keyDown, .maskCommand))
    #expect(try routeTab(keys, .keyDown, [.maskCommand, .maskShift], repeating: true))
    #expect(!keys.hasGesture)
    #expect(try routeTab(keys, .keyUp, .maskCommand))
    #expect(try routeTab(keys, .keyDown, .maskCommand))
    #expect(try routeTab(keys, .keyUp, .maskCommand))
    keys.poll(flags: .maskCommand)
    #expect(keys.hasGesture)
    keys.poll(flags: [])
    #expect(!keys.hasGesture)
    #expect(try !routeTab(keys, .flagsChanged, []))
    await drainHotKeyActions()
    #expect(actions == [.interrupted, .forward, .commit])
}

@Test @MainActor func interruptingNewGesturePreservesAlreadyConfirmedSteps() async throws {
    var actions: [HotKeys.Action] = []
    let keys = HotKeys { actions.append($0) }
    #expect(try routeTab(keys, .keyDown, .maskCommand))
    #expect(try routeTab(keys, .keyUp, .maskCommand))
    #expect(try !routeTab(keys, .flagsChanged, []))
    #expect(!keys.hasGesture)
    #expect(try routeTab(keys, .keyDown, .maskCommand))
    #expect(try !routeTab(keys, .flagsChanged, [.maskCommand, .maskControl]))
    #expect(try routeTab(keys, .keyUp, []))
    await drainHotKeyActions()
    #expect(actions == [.forward, .commit, .interrupted])
}

@Test @MainActor func environmentalCancellationInvalidatesEvenQueuedCommit() async throws {
    var actions: [HotKeys.Action] = []
    let keys = HotKeys { actions.append($0) }
    #expect(try routeTab(keys, .keyDown, .maskCommand))
    #expect(try !routeTab(keys, .flagsChanged, []))
    keys.cancel(includingCommitted: true)
    #expect(try routeTab(keys, .keyUp, []))
    await drainHotKeyActions()
    #expect(actions.isEmpty)
}
