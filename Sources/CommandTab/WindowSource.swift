import AppKit
import Darwin

/// The process that owns a window supplies its AX handle and receives activation.
/// Its enclosing application supplies the name and icon shown in the switcher.
struct WindowSource {
    let process: NSRunningApplication
    let application: NSRunningApplication
    var pid: pid_t { process.processIdentifier }
    var isHelper: Bool { pid != application.processIdentifier }

    init(_ process: NSRunningApplication, application: NSRunningApplication? = nil) {
        self.process = process
        self.application = application ?? process
    }

    /// Consider only processes with a visible, normal-layer surface. A helper
    /// is a fallback for an otherwise absent app, not an extra app of its own.
    static func visible(in stack: WindowStack, applications: [NSRunningApplication],
                        parentOf: (pid_t) -> pid_t? = parentPID(of:)) -> [WindowSource] {
        let owners = Set(stack.entries.map(\.pid))
        var seen = Set<pid_t>()
        var processes: [pid_t: NSRunningApplication] = [:]
        for app in applications where !app.isTerminated { processes[app.processIdentifier] = app }
        return stack.entries.compactMap { entry in
            guard seen.insert(entry.pid).inserted, let process = processes[entry.pid] else { return nil }
            if process.activationPolicy == .regular { return WindowSource(process) }
            guard process.activationPolicy == .accessory, !process.isHidden,
                  let parentPID = parentOf(entry.pid), !owners.contains(parentPID),
                  let parent = processes[parentPID], parent.activationPolicy == .regular, !parent.isHidden,
                  isEmbedded(process.bundleURL, in: parent.bundleURL) else { return nil }
            return WindowSource(process, application: parent)
        }
    }

    static func isEmbedded(_ child: URL?, in parent: URL?) -> Bool {
        // The running bundle may be an extensionless directory inside an
        // updater-managed installation. Both URLs come from NSRunningApplication.
        guard let child, let parent, child.isFileURL, parent.isFileURL else { return false }
        let root = parent.standardizedFileURL.appendingPathComponent("Contents").path + "/"
        return child.standardizedFileURL.path.hasPrefix(root)
    }

    static func parentPID(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return pid_t(info.pbi_ppid)
    }

    func acceptsFocus(from front: pid_t?) -> Bool {
        guard let front, !process.isTerminated, !application.isTerminated else { return false }
        return front == pid || front == application.processIdentifier
    }

    static func focusSource(for front: NSRunningApplication, sources: [WindowSource]) -> WindowSource? {
        // A host may own a hidden placeholder. Observe the real window process
        // whether macOS reports the host or its embedded child as frontmost.
        guard !front.isTerminated else { return nil }
        if let source = sources.first(where: { $0.acceptsFocus(from: front.processIdentifier) }) { return source }
        return front.activationPolicy == .regular ? WindowSource(front) : nil
    }

    static func observedSource(for front: NSRunningApplication) -> WindowSource? {
        guard !front.isTerminated, front.activationPolicy != .prohibited else { return nil }
        let fallback = front.activationPolicy == .regular ? WindowSource(front) : nil
        guard let stack = WindowStack.current() else { return fallback }
        if fallback != nil && stack.entries.contains(where: { $0.pid == front.processIdentifier }) {
            return fallback
        }
        return focusSource(for: front, sources: visible(in: stack, applications: NSWorkspace.shared.runningApplications))
    }
}
