import AppKit
import ApplicationServices
import os

/// Serialize AX requests, including a release that arrives while enumeration is in flight.
/// Never block the keyboard handler or the panel on another application's AX server.
final class WindowStore {
    enum End { case commit, cancel, invalidate }

    enum Preview {
        case selection(windows: [DesktopWindow], index: Int)
        case empty(hasMinimizedWindows: Bool)
    }

    private let queue: DispatchQueue
    private let snapshot: () -> SwitcherState<DesktopWindow>.Snapshot
    private let checkMinimized: () -> Bool
    private let raise: (DesktopWindow) -> Void
    private var state = SwitcherState<DesktopWindow>()
    private var hasMinimizedWindows = false
    private var observer: AXObserver?
    // A verified host/helper pair shares activation even when AX notifications are unavailable.
    private let activation = OSAllocatedUnfairLock<WindowSource?>(initialState: nil)
    var activationSource: WindowSource? { activation.withLock { $0 } }
    private let context = OSAllocatedUnfairLock(initialState: 0)

    init(queue: DispatchQueue = DispatchQueue(label: "CommandTab.windows", qos: .userInitiated),
         snapshot: @escaping () -> SwitcherState<DesktopWindow>.Snapshot = DesktopWindow.snapshot,
         checkMinimized: @escaping () -> Bool = {
             DesktopWindow.hasMinimizedWindows(in: NSWorkspace.shared.runningApplications)
         },
         raise: @escaping (DesktopWindow) -> Void = { $0.raise() }) {
        self.queue = queue
        self.snapshot = snapshot
        self.checkMinimized = checkMinimized
        self.raise = raise
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.08)
    }

    func advance(_ show: @escaping @MainActor (Preview) -> Void) {
        queue.async { [self] in
            state.advance {
                let snapshot = self.snapshot()
                // Minimized apps may have no on-screen surfaces. Only look for
                // them on an empty desktop, once per gesture, off the UI thread.
                hasMinimizedWindows = snapshot.windows.isEmpty && checkMinimized()
                return snapshot
            }
            let preview: Preview
            if let index = state.selected {
                preview = .selection(windows: state.windows, index: index)
            } else {
                preview = .empty(hasMinimizedWindows: hasMinimizedWindows)
            }
            DispatchQueue.main.async { show(preview) }
        }
    }

    func finish(_ end: End, clicked: Int? = nil, onEmpty: @escaping @MainActor (Bool) -> Void) {
        // A new gesture's cancellation only discards its own snapshot. An
        // environment change also invalidates earlier releases still in queue.
        let generation = context.withLock {
            if end == .invalidate { $0 &+= 1 }
            return $0
        }
        queue.async { [self] in
            // Apply the click to the same frozen list as the keyboard. Never
            // fall back to a different keyboard target for an invalid click.
            if let clicked, !state.select(clicked) {
                _ = state.finish()
                return
            }
            let target = state.finish()
            guard end == .commit, context.withLock({ $0 == generation }) else { return }
            if let target {
                raise(target)
            } else {
                DispatchQueue.main.async { [hasMinimizedWindows] in onEmpty(hasMinimizedWindows) }
            }
        }
    }

    func stop() {
        context.withLock { $0 &+= 1 }
        queue.async { [self] in
            removeObserver()
            state = SwitcherState()
            hasMinimizedWindows = false
        }
    }

    static func registerNotifications(_ add: (CFString) -> AXError) -> Bool {
        let focused = add(kAXFocusedWindowChangedNotification as CFString)
        let main = add(kAXMainWindowChangedNotification as CFString)
        return focused == .success || main == .success
    }

    // Workspace notifications cover application changes. Only the frontmost process
    // needs an AX observer to notice focus moving between its own windows.
    func observe(_ app: NSRunningApplication?,
                 resolve: @escaping (NSRunningApplication) -> WindowSource? = WindowSource.observedSource,
                 addNotification: @escaping (AXObserver, AXUIElement, CFString, UnsafeMutableRawPointer?) -> AXError
                    = AXObserverAddNotification) {
        queue.async { [self] in
            removeObserver()
            guard let app, let source = resolve(app) else { return }
            activation.withLock { $0 = source }
            let pid = source.pid
            let element = AXUIElementCreateApplication(pid)
            var newObserver: AXObserver?
            let result = AXObserverCreate(pid, { observer, changed, name, context in
                guard let context else { return }
                let store = Unmanaged<WindowStore>.fromOpaque(context).takeUnretainedValue()
                store.focusChanged(observer, changed: changed, mainChanged: name as String == kAXMainWindowChangedNotification)
            }, &newObserver)
            if result == .success, let newObserver {
                let context = Unmanaged.passUnretained(self).toOpaque()
                if Self.registerNotifications({
                    addNotification(newObserver, element, $0, context)
                }) {
                    observer = newObserver
                    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(newObserver), .commonModes)
                }
            }
            if let window = DesktopWindow.focused(in: pid, fallbackToMain: true) { state.noteFocus(window) }
        }
    }

    private func focusChanged(_ sender: AXObserver, changed: AXUIElement, mainChanged: Bool) {
        queue.async { [self] in
            guard sender === observer, let source = activationSource,
                  source.acceptsFocus(from: NSWorkspace.shared.frontmostApplication?.processIdentifier) else { return }
            // Keep the actual event target during rapid A → B → C changes. Some
            // apps send the application element instead, requiring a fresh read.
            if changed != AXUIElementCreateApplication(source.pid) {
                state.noteFocus(changed)
            } else if let focused = DesktopWindow.focused(in: source.pid, fallbackToMain: mainChanged) {
                state.noteFocus(focused)
            }
        }
    }

    private func removeObserver() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        activation.withLock { $0 = nil }
    }
}
