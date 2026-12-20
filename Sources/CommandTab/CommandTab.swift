import AppKit
import ApplicationServices

struct MenuBarPreferences {
    static let domain = Bundle.main.bundleIdentifier ?? "local.commandtab.CommandTab"
    // A bare SwiftPM executable has no app bundle to select its defaults domain.
    private static let store: UserDefaults = {
        if Bundle.main.bundleIdentifier != nil { return .standard }
        return UserDefaults(suiteName: domain) ?? .standard
    }()

    let showIcon: Bool
    let animateIcon: Bool

    init(defaults: UserDefaults = MenuBarPreferences.store) {
        showIcon = defaults.object(forKey: "ShowMenuBarIcon") as? Bool ?? true
        animateIcon = defaults.object(forKey: "AnimateMenuBarIcon") as? Bool ?? true
    }

    func statusJSON(running: Bool?) throws -> String {
        let fields: [String: Bool?] = [
            "running": running, "showMenuBarIcon": showIcon, "animateMenuBarIcon": animateIcon
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(fields), as: UTF8.self)
    }
}

@main
@MainActor
final class CommandTab: NSObject, NSApplicationDelegate {
    static func main() throws {
        // Exit before starting AppKit, requesting access or installing a keyboard filter.
        if CommandLine.arguments.dropFirst().first == "--version" {
            guard let version = AppVersion().commandLine else {
                FileHandle.standardError.write(Data("Run --version from inside CommandTab.app.\n".utf8))
                exit(2)
            }
            print(version)
            return
        }
        if CommandLine.arguments.dropFirst().first == "--status" {
            let instances = NSRunningApplication.runningApplications(withBundleIdentifier: MenuBarPreferences.domain)
            let running = otherInstanceRunning(in: instances, sessionVisible: CGSessionCopyCurrentDictionary() != nil)
            print(try MenuBarPreferences().statusJSON(running: running))
            return
        }
        // A guide has its own short-lived process, even if the switcher is running.
        if CommandLine.arguments.dropFirst().contains("--login-guide") {
            SettingsGuide.runLoginGuide()
            return
        }
        let application = NSApplication.shared
        let delegate = CommandTab()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    static func otherInstanceRunning(in instances: [NSRunningApplication], sessionVisible: @autoclosure () -> Bool) -> Bool? {
        if instances.contains(where: { $0.processIdentifier != getpid() && !$0.isTerminated }) { return true }
        // A visible session only makes "not seen" meaningful to this caller.
        // Never use this diagnostic to decide whether to reset Accessibility.
        return sessionVisible() ? false : nil
    }

    private let store: WindowStore
    private let panel: SwitcherPanel
    private let now: () -> DispatchTime
    private let schedule: (DispatchTime, @escaping @MainActor @Sendable () -> Void) -> Void
    private let commandDown: () -> Bool
    private var frontPID: pid_t?
    private lazy var hotKeys = HotKeys { [weak self] action in self?.handle(action) }
    private var status: NSStatusItem?
    private var menuPreferences = MenuBarPreferences()
    private let iconMotion = MenuIconMotion()
    private var settingsTimer: Timer?
    private var previouslyTrusted: Bool?
    private var accessibilityGuide: SettingsGuide?
    private var revision = 0
    private var showAfter: DispatchTime?
    private var emptyUntil: DispatchTime?
    private var overviewWatch: Task<Void, Never>?

    deinit { overviewWatch?.cancel() }

    init(store: WindowStore = WindowStore(), panel: SwitcherPanel? = nil,
         now: @escaping () -> DispatchTime = { .now() },
         schedule: @escaping (DispatchTime, @escaping @MainActor @Sendable () -> Void) -> Void = {
             DispatchQueue.main.asyncAfter(deadline: $0, execute: $1)
         },
         commandDown: @escaping () -> Bool = {
             CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand)
         }) {
        self.store = store
        self.panel = panel ?? SwitcherPanel()
        self.now = now
        self.schedule = schedule
        self.commandDown = commandDown
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.onPick = { [weak self] index in
            guard let self, self.hotKeys.isActive, self.hotKeys.hasGesture, self.showAfter != nil else { return }
            self.hotKeys.cancel()
            self.endGesture(.commit, clicked: index)
        }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(activated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(displayOptionsChanged),
                           name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            center.addObserver(self, selector: #selector(interrupted), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)

        checkSettings()
        settingsTimer = Timer.scheduledTimer(
            timeInterval: 2, target: self, selector: #selector(checkSettings), userInfo: nil, repeats: true
        )
        settingsTimer?.tolerance = 0.5
    }

    @objc private func checkSettings() {
        let previous = menuPreferences
        menuPreferences = MenuBarPreferences()
        if previous.animateIcon && !menuPreferences.animateIcon {
            iconMotion.reset(on: status?.button)
        }
        // A same-named entry in Settings cannot establish trust for this running build.
        let trusted = AXIsProcessTrusted()
        guard trusted != previouslyTrusted else {
            // Leave a temporary Quit menu or ongoing animation alone on ordinary
            // ticks. A disabled shortcut can still need a warning while trusted.
            if menuPreferences.showIcon != previous.showIcon && hotKeys.isActive { updateStatus(.activeStatus) }
            return
        }
        updateAccessibilityGuide(trusted: trusted, atLaunch: previouslyTrusted == nil)
        if trusted {
            guard hotKeys.start() else {
                let alert = NSAlert()
                alert.messageText = AppStrings.current[.shortcutError]
                alert.informativeText = AppStrings.current[.shortcutRecovery]
                alert.addButton(withTitle: AppStrings.current[.quitButton])
                alert.runModal()
                NSApp.terminate(nil)
                return
            }
            observe(NSWorkspace.shared.frontmostApplication)
        } else {
            hotKeys.stop()
            endGesture(.invalidate)
            store.stop()
        }
        previouslyTrusted = trusted
        updateStatus(trusted ? .activeStatus : .permissionStatus)
    }

    // Closing the guide doesn't stop polling. Later revocation shows the warning icon only.
    func updateAccessibilityGuide(trusted: Bool, atLaunch: Bool,
                                  present: @MainActor (SettingsGuide) -> Void = { $0.showAccessibilitySettings() }) {
        if trusted {
            accessibilityGuide?.dismissGuide()
            return
        }
        guard atLaunch, accessibilityGuide == nil else { return }
        let bundle = Bundle.main
        let version = AppVersion().release
        let guide = SettingsGuide(purpose: .accessibility, appURL: bundle.bundleURL, version: version,
                                  strings: .current, isEnabled: { AXIsProcessTrusted() }) { [weak self] _ in
            self?.accessibilityGuide = nil
        }
        accessibilityGuide = guide
        present(guide)
    }

    // A hidden icon is never a reason to suppress a permission or shortcut warning.
    static func shouldShowIcon(for key: AppStrings.Key, showWhenActive: Bool, reopened: Bool) -> Bool {
        key != .activeStatus || showWhenActive || reopened
    }

    private func updateStatus(_ key: AppStrings.Key, reopened: Bool = false) {
        iconMotion.reset()
        guard Self.shouldShowIcon(for: key, showWhenActive: menuPreferences.showIcon, reopened: reopened) else {
            if let status { NSStatusBar.system.removeStatusItem(status) }
            status = nil
            return
        }

        if status == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let menu = NSMenu()
            menu.addItem(withTitle: AppStrings.current[.quitMenu], action: #selector(NSApplication.terminate(_:)),
                         keyEquivalent: "")
            item.menu = menu
            status = item
        }
        guard let status else { return }
        let label = AppStrings.current[key]
        status.button?.image = key == .activeStatus ? Self.menuIcon() :
            NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: label)
        status.button?.toolTip = label
        status.button?.setAccessibilityLabel(label)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if status == nil && previouslyTrusted == true {
            updateStatus(.activeStatus, reopened: true)
        }
        return false
    }

    // A filled foreground window with a cut-out title bar. A template lets AppKit
    // adapt the glyph to the menu bar background and selection state.
    static func menuIcon(offset: CGFloat = 0) -> NSImage {
        let icon = NSImage(size: NSSize(width: 20, height: 18), flipped: true) { _ in
            NSColor.black.setFill()
            let rear = NSBezierPath(roundedRect: NSRect(x: 5 - offset, y: 1, width: 14.5, height: 11.5),
                                    xRadius: 2.5, yRadius: 2.5)
            rear.appendRoundedRect(NSRect(x: 6.5 - offset, y: 2.5, width: 11.5, height: 8.5), xRadius: 1, yRadius: 1)
            rear.windingRule = .evenOdd
            rear.fill()
            NSRect(x: offset - 1, y: 4.5, width: 17, height: 13).fill(using: .clear)

            let front = NSBezierPath(roundedRect: NSRect(x: 0.5 + offset, y: 6, width: 14, height: 11),
                                     xRadius: 2, yRadius: 2)
            front.appendRoundedRect(NSRect(x: 2.5 + offset, y: 8.5, width: 10, height: 1.5), xRadius: 0.75, yRadius: 0.75)
            front.windingRule = .evenOdd
            front.fill()
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = AppStrings.current[.activeStatus]
        return icon
    }

    @objc private func activated(_ notification: Notification) {
        guard hotKeys.isActive else { return }
        handleActivation(notification, keys: hotKeys)
    }

    func handleActivation(_ notification: Notification, keys: HotKeys) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.processIdentifier != getpid() else { return }
        if keys.hasGesture,
           Self.isExternalActivation(app.processIdentifier, previous: frontPID, source: store.activationSource) {
            keys.cancel()
            endGesture(.cancel)
        }
        observe(app)
    }

    private func observe(_ app: NSRunningApplication?) {
        frontPID = app?.processIdentifier
        store.observe(app)
    }

    static func isExternalActivation(_ pid: pid_t, previous: pid_t?, source: WindowSource?) -> Bool {
        guard pid != getpid(), pid != previous else { return false }
        // The system may report either end of an already verified host/helper pair.
        if let source, source.acceptsFocus(from: previous), source.acceptsFocus(from: pid) { return false }
        return true
    }

    @objc private func displayOptionsChanged(_ notification: Notification) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.finishAnimations()
            iconMotion.reset(on: status?.button)
        }
    }

    @objc private func interrupted(_ notification: Notification) {
        guard hotKeys.isActive else { return }
        interruptSwitching()
        if notification.name == NSWorkspace.activeSpaceDidChangeNotification {
            observe(NSWorkspace.shared.frontmostApplication)
        }
    }

    private func interruptSwitching() {
        hotKeys.cancel(includingCommitted: true)
        endGesture(.invalidate)
    }

    private func watchForOverview() {
        overviewWatch?.cancel()
        overviewWatch = store.watchForOverview { [weak self] in
            guard let self else { return }
            // An old notice may overlap a new key event awaiting delivery.
            if self.showAfter != nil { self.hotKeys.cancel(includingCommitted: true) }
            self.endGesture(.invalidate)
        }
    }

    private func handle(_ action: HotKeys.Action) {
        guard AXIsProcessTrusted() else {
            checkSettings()
            return
        }
        switch action {
        case .forward:
            if !menuPreferences.showIcon, status != nil, hotKeys.isActive { updateStatus(.activeStatus) }
            advance()
        case .commit:
            endGesture(.commit)
        case .interrupted:
            endGesture(hotKeys.isActive ? .cancel : .invalidate)
            if !hotKeys.isActive {
                // Respect a disabled tap. Leave the system shortcut available.
                hotKeys.stop()
                store.stop()
                updateStatus(.interruptedStatus)
            }
        }
    }

    func advance() {
        if showAfter == nil {
            emptyUntil = nil
            panel.beginGesture()
            watchForOverview()
        }
        // A quick tap commits without flashing the panel. Ignore late snapshots.
        let deadline = showAfter ?? now() + .milliseconds(110)
        showAfter = deadline
        revision += 1
        let token = revision
        store.advance { [weak self] preview in
            // Avoid retaining a stale window list until the display deadline.
            guard let self, token == self.revision else { return }
            guard let preview else {
                self.interruptSwitching()
                return
            }
            self.schedule(deadline) { [weak self] in
                guard let self, token == self.revision, self.commandDown() else { return }
                switch preview {
                case .empty(let minimized):
                    self.presentEmptyNotice(hasMinimizedWindows: minimized)
                case .selection(let windows, let selected):
                    let appeared = self.panel.show(count: windows.count, selected: selected) { index in
                        let window = windows[index]
                        return SwitcherPanel.Item(name: window.app.localizedName ?? "", title: window.title,
                                                  icon: window.app.icon)
                    }
                    if appeared, self.menuPreferences.animateIcon, let button = self.status?.button,
                       !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                        self.iconMotion.setSwitching(true, on: button)
                    }
                }
            }
        }
    }

    private func presentEmptyNotice(hasMinimizedWindows: Bool) {
        guard emptyUntil == nil else { return }
        panel.showEmpty(hasMinimizedWindows: hasMinimizedWindows)
        emptyUntil = now() + .milliseconds(hasMinimizedWindows ? 1600 : 850)
    }

    func endGesture(_ end: WindowStore.End, clicked: Int? = nil) {
        if end == .commit, let button = status?.button {
            iconMotion.setSwitching(false, on: button)
        } else {
            iconMotion.reset(on: status?.button)
        }
        revision += 1
        let token = revision
        let hadGesture = showAfter != nil
        showAfter = nil
        // Keep checking while the release waits for AX, even for a quick tap.
        if end != .commit { overviewWatch?.cancel() }
        store.finish(end, clicked: clicked) { [weak self] minimized in
            guard let self, token == self.revision else { return }
            guard hadGesture, let minimized else {
                self.overviewWatch?.cancel()
                if self.emptyUntil != nil {
                    self.emptyUntil = nil
                    self.panel.hide(animated: false)
                }
                return
            }
            self.presentEmptyNotice(hasMinimizedWindows: minimized)
            guard let deadline = self.emptyUntil else { return }
            self.schedule(deadline) { [weak self] in
                guard let self, token == self.revision else { return }
                self.overviewWatch?.cancel()
                self.emptyUntil = nil
                self.panel.hide(animated: true)
            }
        }
        if end != .commit || emptyUntil == nil {
            emptyUntil = nil
            panel.hide(animated: end == .commit)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        overviewWatch?.cancel()
        iconMotion.reset()
        settingsTimer?.invalidate()
        accessibilityGuide?.dismissGuide()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        hotKeys.stop()
        store.stop()
    }
}
