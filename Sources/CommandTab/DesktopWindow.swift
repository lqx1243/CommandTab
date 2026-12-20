import AppKit
import ApplicationServices

/// AX handles distinguish documents even when two windows have identical titles.
struct DesktopWindow: Identifiable {
    let id: AXUIElement
    private let source: WindowSource
    var app: NSRunningApplication { source.application }
    let title: String
    private let main: Bool
    private let frame: CGRect?

    private static func read(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success
        else { return nil }
        return result
    }

    static func focused(in pid: pid_t, fallbackToMain: Bool = false) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        return focusTarget(fallbackToMain: fallbackToMain) { read(app, $0) }
    }

    static func focusTarget(fallbackToMain: Bool, read: (String) -> CFTypeRef?) -> AXUIElement? {
        func window(_ attribute: String) -> AXUIElement? {
            guard let value = read(attribute),
                  CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return (value as! AXUIElement)
        }
        return window(kAXFocusedWindowAttribute) ?? (fallbackToMain ? window(kAXMainWindowAttribute) : nil)
    }

    private static let stateAttributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXMinimizedAttribute]
    private static let detailAttributes = (stateAttributes + [
        kAXTitleAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXMainAttribute,
    ]) as CFArray

    private static func windowValues(_ element: AXUIElement, attributes: CFArray) -> [AnyObject]? {
        var result: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, attributes, [], &result) == .success,
              let values = result as? [AnyObject], values.count == CFArrayGetCount(attributes),
              values[0] as? String == kAXWindowRole,
              let subrole = values[1] as? String,
              [kAXStandardWindowSubrole, kAXDialogSubrole].contains(subrole)
        else { return nil }
        return values
    }

    private init?(_ element: AXUIElement, source: WindowSource, focused: AXUIElement?) {
        guard let values = Self.windowValues(element, attributes: Self.detailAttributes),
              values[2] as? Bool != true else { return nil }
        self.source = source
        id = element
        title = values[3] as? String ?? ""
        main = values[6] as? Bool ?? false
        if source.isHelper {
            guard Self.isDocument(subrole: values[1] as? String, main: main, focused: element == focused,
                                  hasMinimizeButton: Self.hasMinimizeButton(element)) else { return nil }
        }

        var origin = CGPoint.zero
        var size = CGSize.zero
        if CFGetTypeID(values[4]) == AXValueGetTypeID(),
           CFGetTypeID(values[5]) == AXValueGetTypeID(),
           AXValueGetValue(values[4] as! AXValue, .cgPoint, &origin),
           AXValueGetValue(values[5] as! AXValue, .cgSize, &size) {
            frame = CGRect(origin: origin, size: size)
        } else {
            frame = nil
        }
    }

    // Do not use titles (often shared by menus and documents) to infer identity.
    static func isDocument(subrole: String?, main: Bool, focused: Bool,
                           hasMinimizeButton: @autoclosure () -> Bool) -> Bool {
        subrole == kAXStandardWindowSubrole && (main || focused || hasMinimizeButton())
    }

    private static func hasMinimizeButton(_ window: AXUIElement) -> Bool {
        guard let button = read(window, kAXMinimizeButtonAttribute) else { return false }
        return CFGetTypeID(button) == AXUIElementGetTypeID()
    }

    private static func handles(of app: NSRunningApplication) -> [AXUIElement] {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        return read(element, kAXWindowsAttribute) as? [AXUIElement] ?? []
    }

    static func windows(of app: NSRunningApplication) -> [DesktopWindow] {
        windows(from: WindowSource(app), activePID: nil, current: nil)
    }

    private static func windows(from source: WindowSource, activePID: pid_t?, current: AXUIElement?) -> [DesktopWindow] {
        var seen = Set<AXUIElement>()
        let focus = source.isHelper && source.pid != activePID ? focused(in: source.pid) : current
        return handles(of: source.process).compactMap {
            seen.insert($0).inserted ? DesktopWindow($0, source: source, focused: focus) : nil
        }
    }

    // An empty-desktop hint needs only the window role and explicit minimized state.
    // Hiding an application alone does not mean any of its windows are minimized.
    static func hasMinimizedWindow(in app: NSRunningApplication) -> Bool {
        handles(of: app).contains { handle in
            guard let values = windowValues(handle, attributes: stateAttributes as CFArray) else { return false }
            return values[2] as? Bool == true
        }
    }

    static func hasMinimizedWindows(in applications: [NSRunningApplication]) -> Bool {
        applications.contains { app in
            !app.isTerminated && app.activationPolicy == .regular && hasMinimizedWindow(in: app)
        }
    }

    // WindowServer supplies stacking order and geometry only. Titles come from AX.
    static func snapshot() -> SwitcherState<DesktopWindow>.Snapshot? {
        // A system overview or an unavailable window list is not an empty Space.
        guard let stack = WindowStack.current(forSwitching: true) else { return nil }
        let workspace = NSWorkspace.shared
        let front = workspace.frontmostApplication
        // Never fall back to every AX handle on every desktop. Query only apps
        // that currently own a regular surface on at least one display.
        let sources = WindowSource.visible(in: stack, applications: workspace.runningApplications)
        return snapshot(in: stack, sources: sources, front: front)
    }

    static func snapshot(in stack: WindowStack, sources: [WindowSource],
                         front: NSRunningApplication?) -> SwitcherState<DesktopWindow>.Snapshot {
        let active = front.flatMap { WindowSource.focusSource(for: $0, sources: sources)?.process }
        let current = active.flatMap { focused(in: $0.processIdentifier) }
        let windows = sources.flatMap { Self.windows(from: $0, activePID: active?.processIdentifier, current: current) }
        let candidates = windows.map {
            WindowStack.Candidate(pid: $0.source.pid, frame: $0.frame, focused: $0.id == current,
                                  main: $0.main, hidden: $0.app.isHidden || $0.source.process.isHidden,
                                  requiresExactMatch: $0.source.isHelper)
        }
        let ordered = stack.order(candidates).map { windows[$0] }
        if let active, active.activationPolicy == .accessory, !ordered.contains(where: { $0.id == current }) {
            return (ordered, ordered.first { $0.source.pid == active.processIdentifier && $0.main }?.id)
        }
        return (ordered, current)
    }

    // Select the document before activating its app, which may have many other windows.
    func makeMain(ifAllowed: () -> Bool = { true }) -> Bool {
        guard !app.isTerminated, !source.process.isTerminated,
              Self.read(id, kAXRoleAttribute) as? String == kAXWindowRole
        else { return false }
        // A window may have been minimized since the gesture started. Leave it in the Dock.
        guard Self.read(id, kAXMinimizedAttribute) as? Bool != true else { return false }
        if source.isHelper {
            guard let frame, let stack = WindowStack.current(),
                  stack.entries.contains(where: { $0.matches(pid: source.pid, frame: frame) }) else { return false }
        }
        // AX reads above may block. Check after them, immediately before changing focus.
        guard ifAllowed() else { return false }
        let main = AXUIElementSetAttributeValue(id, kAXMainAttribute as CFString, kCFBooleanTrue)
        if main == .invalidUIElement { return false }
        let raised = AXUIElementPerformAction(id, kAXRaiseAction as CFString)
        return raised == .success || (raised == .actionUnsupported && main == .success)
    }

    func raise(ifAllowed: () -> Bool) {
        guard AXIsProcessTrusted(), !app.isHidden, !source.process.isHidden,
              makeMain(ifAllowed: ifAllowed) else { return }
        if !source.process.isActive {
            source.process.activate(options: [])
            AXUIElementPerformAction(id, kAXRaiseAction as CFString)
        }
    }
}
