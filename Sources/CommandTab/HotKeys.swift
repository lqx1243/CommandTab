import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// Only a captured Tab's own repeat and key-up belong to us. In particular,
/// releasing Command or clicking a tile must not leak that Tab to the new app.
struct ShortcutFilter {
    enum Decision: Equatable { case pass, press, release, consume }

    private var captured = false
    static let extraModifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]

    mutating func route(_ type: CGEventType, keyCode: Int64, flags: CGEventFlags, repeating: Bool) -> Decision {
        guard keyCode == Int64(kVK_Tab) else { return .pass }
        switch type {
        case .keyDown:
            if repeating { return captured ? .consume : .pass }
            captured = flags.contains(.maskCommand) && flags.isDisjoint(with: Self.extraModifiers)
            return captured ? .press : .pass
        case .keyUp:
            defer { captured = false }
            return captured ? .release : .pass
        default:
            return .pass
        }
    }
}

@MainActor
final class HotKeys {
    enum Action: Equatable { case forward, commit, interrupted }

    enum Session {
        case idle, betweenPresses
        case holding(since: ContinuousClock.Instant, repeatAt: ContinuousClock.Instant)

        mutating func press(at now: ContinuousClock.Instant) -> Action? {
            if case .holding = self { return nil } // Ignore keyboard auto-repeat.
            self = .holding(since: now, repeatAt: now + .milliseconds(430))
            return .forward
        }

        mutating func releaseTab() {
            if case .holding = self { self = .betweenPresses }
        }

        func nextCheckDelay(at now: ContinuousClock.Instant) -> TimeInterval? {
            switch self {
            case .idle: return nil
            case .betweenPresses: return 0.25 // Only a fallback for missing flagsChanged.
            case .holding(_, let deadline): return max(0, now.duration(to: deadline) / .seconds(1))
            }
        }

        mutating func tick(at now: ContinuousClock.Instant, commandDown: Bool) -> Action? {
            if case .idle = self { return nil }
            guard commandDown else {
                self = .idle
                return .commit
            }
            guard case let .holding(start, deadline) = self, now >= deadline else { return nil }
            // From 1 s to 2.5 s of continuous Tab hold, shorten the interval from 240 to 120 ms.
            let elapsed = start.duration(to: now)
            let progress = min(1, max(0, (elapsed - .seconds(1)) / .milliseconds(1500)))
            let interval = Duration.milliseconds(240 - 120 * progress)
            // A delayed timer should never skip across several windows at once.
            self = .holding(since: start, repeatAt: now + interval)
            return .forward
        }
    }

    // A cancelled gesture may still have steps waiting on the main queue.
    // Keep those separate from a previous gesture already confirmed by key-up.
    private final class Gesture { var cancelled = false }
    private var gesture: Gesture?
    var hasGesture: Bool { gesture != nil }

    private let onAction: (Action) -> Void
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var filter = ShortcutFilter()
    private var timer: Timer?
    private var session = Session.idle
    private var revision = 0
    var isActive: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    init(onAction: @escaping (Action) -> Void) {
        self.onAction = onAction
    }

    deinit {
        timer?.invalidate()
        if let tap { CFMachPortInvalidate(tap) }
    }

    func start() -> Bool {
        guard tap == nil else { return isActive }
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: mask,
                                           callback: Self.handleEvent, userInfo: context) else { return false }
        guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            CFMachPortInvalidate(port)
            return false
        }
        self.tap = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        guard isActive else {
            stop()
            return false
        }
        return true
    }

    func stop() {
        cancel(includingCommitted: true)
        if let tap { CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        tap = nil
        filter = ShortcutFilter()
    }

    func cancel(includingCommitted: Bool = false) {
        if includingCommitted { revision &+= 1 }
        gesture?.cancelled = true
        resetSession()
    }

    private func resetSession() {
        gesture = nil
        session = .idle
        timer?.invalidate()
        timer = nil
    }

    private func interrupt() {
        guard hasGesture else { return }
        cancel()
        deliver(.interrupted)
    }

    // Do not convert to NSEvent or extract text. Everything except Tab and
    // modifier transitions goes straight back to the system, unmodified.
    private static let handleEvent: CGEventTapCallBack = { _, type, event, context in
        let original = Unmanaged.passUnretained(event)
        guard let context else { return original }
        let owner = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
        let consumed = MainActor.assumeIsolated { owner.consume(type, event: event) }
        return consumed ? nil : original
    }

    func consume(_ type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            cancel()
            if type == .tapDisabledByTimeout, let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            deliver(.interrupted)
            return false
        }
        if type == .flagsChanged {
            poll(flags: event.flags)
            return false
        }
        guard type == .keyDown || type == .keyUp else { return false }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        guard code == Int64(kVK_Tab) else { return false }
        let repeating = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        switch filter.route(type, keyCode: code, flags: event.flags, repeating: repeating) {
        case .pass:
            if type == .keyDown { interrupt() }
            return false
        case .press: press()
        case .release, .consume:
            // Even if a modifier change was missed, the original Tab stays
            // captured through its last repeat and key-up.
            if !event.flags.isDisjoint(with: ShortcutFilter.extraModifiers) {
                interrupt()
            } else if type == .keyUp && hasGesture {
                session.releaseTab()
                scheduleTimer()
            }
        }
        return true
    }

    private func press() {
        guard let action = session.press(at: .now) else { return }
        if gesture == nil { gesture = Gesture() }
        scheduleTimer()
        deliver(action)
    }

    private func scheduleTimer() {
        timer?.invalidate()
        guard let delay = session.nextCheckDelay(at: .now) else { timer = nil; return }
        let timer = Timer(fire: Date(timeIntervalSinceNow: delay), interval: 0, repeats: false) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.timer === timer else { return }
                self.poll(flags: CGEventSource.flagsState(.combinedSessionState))
            }
        }
        if case .betweenPresses = session { timer.tolerance = 0.025 }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func poll(flags: CGEventFlags) {
        guard hasGesture else { return }
        if case .holding = session, !flags.isDisjoint(with: ShortcutFilter.extraModifiers) {
            interrupt()
            return
        }
        let action = session.tick(at: .now, commandDown: flags.contains(.maskCommand))
        if action == .commit { resetSession() } else { scheduleTimer() }
        if let action { deliver(action) }
    }

    // Never query AX or present UI inside the synchronous system callback.
    private func deliver(_ action: Action) {
        let token = revision
        let pending = gesture
        DispatchQueue.main.async { [weak self] in
            guard let self, self.revision == token, pending?.cancelled != true else { return }
            self.onAction(action)
        }
    }
}
