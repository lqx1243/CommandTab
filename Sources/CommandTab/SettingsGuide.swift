import AppKit
import ServiceManagement

// The switcher owns its Accessibility panel. Only --login-guide runs a separate event loop.
@MainActor
final class SettingsGuide: NSPanel {
    enum Purpose: CaseIterable {
        case accessibility, login

        var title: AppStrings.Key { self == .login ? .loginTitle : .accessibilityTitle }
        var steps: AppStrings.Key { self == .login ? .loginSteps : .accessibilitySteps }
    }

    let purpose: Purpose
    static let settingsID = "com.apple.systempreferences"
    static let size = NSSize(width: 344, height: 196)
    private let direction = NSImageView()
    private let appURL: URL
    private var pending: DispatchWorkItem?

    private var statusTimer: Timer?
    private let isEnabled: () -> Bool
    private var onFinish: ((Bool) -> Void)?

    // Keep the system's three-part release number separate from a hotfix suffix.
    static func displayVersion(_ info: [String: Any]) -> String {
        guard let version = info["CFBundleShortVersionString"] as? String else { return "" }
        guard let revision = info["CommandTabRevision"] as? String, !revision.isEmpty else { return version }
        return "\(version).\(revision)"
    }

    static func runLoginGuide() {
        let bundle = Bundle.main
        let strings = AppStrings.current
        guard bundle.bundleURL.pathExtension.lowercased() == "app" else {
            FileHandle.standardError.write(Data((strings[.needAppBundle] + "\n").utf8))
            exit(2)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        SMAppService.openSystemSettingsLoginItems()
        let enabled = { SMAppService.mainApp.status == .enabled }
        if enabled() {
            print(strings[.loginEnabled])
            return
        }
        let version = displayVersion(bundle.infoDictionary ?? [:])
        let panel = SettingsGuide(purpose: .login, appURL: bundle.bundleURL, version: version, strings: strings,
                                  isEnabled: enabled) { confirmed in
            if confirmed { print(strings[.loginEnabled]) }
            // Only this command's event loop is running. The switcher is a separate process.
            app.terminate(nil)
        }
        panel.schedulePlacement()
        withExtendedLifetime(panel) { app.run() }
    }

    func showAccessibilitySettings() {
        // The deep link is best-effort. Keep the manual route in the card on every OS.
        let workspace = NSWorkspace.shared
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        if !workspace.open(url), let settings = workspace.urlForApplication(withBundleIdentifier: Self.settingsID) {
            workspace.open(settings)
        }
        schedulePlacement()
    }

    init(purpose: Purpose, appURL: URL, version: String, strings: AppStrings,
         isEnabled: @escaping () -> Bool, onFinish: @escaping (Bool) -> Void) {
        self.purpose = purpose
        self.appURL = appURL
        self.isEnabled = isEnabled
        self.onFinish = onFinish
        let closeTitle = strings[.closeGuide]
        super.init(contentRect: NSRect(origin: .zero, size: Self.size),
                   styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        title = strings[purpose.title]
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        level = .floating
        animationBehavior = .none
        let body = NSView(frame: NSRect(origin: .zero, size: Self.size))
        contentView = body

        func label(_ value: String, _ rect: NSRect, _ font: NSFont) -> NSTextField {
            let field = NSTextField(labelWithString: value)
            field.font = font
            field.frame = rect
            body.addSubview(field)
            return field
        }
        direction.frame = NSRect(x: 16, y: 156, width: 25, height: 25)
        direction.contentTintColor = .controlAccentColor
        direction.imageScaling = .scaleProportionallyUpOrDown
        body.addSubview(direction)
        _ = label(title, NSRect(x: 47, y: 158, width: 250, height: 21),
                  .systemFont(ofSize: 15, weight: .semibold))
        let close = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill",
                                           accessibilityDescription: closeTitle)!,
                             target: self, action: #selector(dismissGuide))
        close.isBordered = false
        close.contentTintColor = .secondaryLabelColor
        close.toolTip = closeTitle
        close.frame = NSRect(x: 305, y: 156, width: 25, height: 25)
        body.addSubview(close)

        let steps = label(strings[purpose.steps], NSRect(x: 16, y: 97, width: 312, height: 52),
                          .systemFont(ofSize: 13))
        steps.maximumNumberOfLines = 0
        steps.lineBreakMode = .byWordWrapping
        let icon = NSImageView(frame: NSRect(x: 13, y: 50, width: 44, height: 44))
        icon.image = NSWorkspace.shared.icon(forFile: appURL.path)
        icon.imageScaling = .scaleProportionallyUpOrDown
        body.addSubview(icon)
        _ = label("CommandTab \(version)", NSRect(x: 62, y: 72, width: 264, height: 18),
                  .systemFont(ofSize: 13, weight: .medium))
        let path = label((appURL.path as NSString).abbreviatingWithTildeInPath,
                         NSRect(x: 62, y: 54, width: 264, height: 16), .systemFont(ofSize: 12))
        path.textColor = .secondaryLabelColor
        path.lineBreakMode = .byTruncatingMiddle
        path.toolTip = appURL.path

        let reveal = NSButton(title: strings[.revealApp],
                              target: self, action: #selector(revealApp))
        let closeButton = NSButton(title: closeTitle, target: self, action: #selector(dismissGuide))
        for button in [reveal, closeButton] {
            button.bezelStyle = .rounded
            button.sizeToFit()
            body.addSubview(button)
        }
        reveal.setFrameOrigin(NSPoint(x: 12, y: 10))
        closeButton.setFrameOrigin(NSPoint(x: Self.size.width - closeButton.frame.width - 12, y: 10))
    }

    @objc func dismissGuide() { finish(confirmed: false) }

    private func finish(confirmed: Bool) {
        guard let onFinish else { return }
        self.onFinish = nil
        pending?.cancel()
        pending = nil
        statusTimer?.invalidate()
        statusTimer = nil
        orderOut(nil)
        onFinish(confirmed)
    }

    // Check again before presentation in case access was granted during placement.
    @objc func checkStatus() {
        guard onFinish != nil else { return }
        if isEnabled() { finish(confirmed: true) }
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
    }

    // A cold launch can activate Settings before its window exists. Limit retries
    // to the opening transition and never track the user as they move windows.
    private func schedulePlacement(attempt: Int = 0) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.place(attempt: attempt) }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(450 + attempt * 200), execute: work)
    }

    private func place(attempt: Int) {
        pending = nil
        guard onFinish != nil else { return }
        let screens = NSScreen.screens
        guard let primary = screens.first else { dismissGuide(); return }
        var window: NSRect?
        if let settings = NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsID).first,
           let frame = WindowStack.current()?.entries.first(where: {
               $0.pid == settings.processIdentifier && $0.frame.width > 300 && $0.frame.height > 200
           })?.frame {
            window = NSRect(x: frame.minX, y: primary.frame.maxY - frame.maxY,
                            width: frame.width, height: frame.height)
        }
        if window == nil, attempt < 2 {
            schedulePlacement(attempt: attempt + 1)
            return
        }
        let screen = window.flatMap { rect in screens.first { $0.frame.contains(NSPoint(x: rect.midX, y: rect.midY)) } }
            ?? NSScreen.main ?? primary
        let (origin, symbol) = Self.placement(beside: window, visible: screen.visibleFrame)
        direction.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        setFrameOrigin(origin)
        checkStatus()
        guard onFinish != nil else { return }
        orderFrontRegardless()
        // The main app already checks Accessibility on its preferences timer.
        guard purpose == .login else { return }
        statusTimer = Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(checkStatus),
                                           userInfo: nil, repeats: true)
        statusTimer?.tolerance = 0.2
    }

    // Point toward the window, without guessing where the + button is.
    static func placement(beside window: NSRect?, visible: NSRect) -> (NSPoint, String) {
        let safe = visible.insetBy(dx: 10, dy: 10)
        func fit(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: floor(max(safe.minX, min(x, safe.maxX - size.width))),
                    y: floor(max(safe.minY, min(y, safe.maxY - size.height))))
        }
        if let w = window, safe.intersects(w) {
            let x = w.midX - size.width / 2
            let y = w.midY - size.height / 2
            if w.minY - safe.minY >= size.height + 8 {
                return (fit(x, w.minY - size.height - 8), "arrow.up.circle.fill")
            }
            if safe.maxX - w.maxX >= size.width + 8 {
                return (fit(w.maxX + 8, y), "arrow.left.circle.fill")
            }
            if w.minX - safe.minX >= size.width + 8 {
                return (fit(w.minX - size.width - 8, y), "arrow.right.circle.fill")
            }
            if safe.maxY - w.maxY >= size.height + 8 {
                return (fit(x, w.maxY + 8), "arrow.down.circle.fill")
            }
        }
        return (fit(safe.minX, safe.minY), "gearshape.fill")
    }
}
