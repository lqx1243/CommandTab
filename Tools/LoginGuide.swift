import AppKit
import ServiceManagement

// Temporary companion to System Settings. Runs only via make login-guide.
@MainActor
final class LoginGuide: NSPanel {
    static let settingsID = "com.apple.systempreferences"
    static let size = NSSize(width: 344, height: 196)
    private let direction = NSImageView()
    private let appURL: URL
    private var pending: DispatchWorkItem?

    init(appURL: URL, version: String, chinese: Bool) {
        self.appURL = appURL
        let closeTitle = chinese ? "关闭" : "Close"
        let instructions = chinese
            ? "在「登录时打开」下点「＋」，选择下方应用。\n如果习惯手动启动，直接关闭此提示即可。"
            : "Under Open at Login, click + and choose the app below. If you prefer to start it manually, just close this guide."
        super.init(contentRect: NSRect(origin: .zero, size: Self.size),
                   styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        title = chinese ? "登录时打开 CommandTab" : "Open CommandTab at login"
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

        let steps = label(instructions, NSRect(x: 16, y: 97, width: 312, height: 52),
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

        let reveal = NSButton(title: chinese ? "在访达中显示" : "Show in Finder",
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

    @objc func dismissGuide() {
        pending?.cancel()
        orderOut(nil)
        NSApp.stop(nil)
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
    }

    func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
        schedulePlacement()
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
        let screens = NSScreen.screens
        guard let primary = screens.first else { dismissGuide(); return }
        var window: NSRect?
        if let settings = NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsID).first,
           let entries = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] {
            for entry in entries {
                guard entry[kCGWindowOwnerPID as String] as? pid_t == settings.processIdentifier,
                      entry[kCGWindowLayer as String] as? Int == 0,
                      let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                      let frame = CGRect(dictionaryRepresentation: bounds),
                      frame.width > 300, frame.height > 200 else { continue }
                window = NSRect(x: frame.minX, y: primary.frame.maxY - frame.maxY,
                                width: frame.width, height: frame.height)
                break
            }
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
        orderFrontRegardless()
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

#if !PACKAGE_APP_TESTS
MainActor.assumeIsolated {
    let args = CommandLine.arguments
    guard args.count == 3 else {
        FileHandle.standardError.write(Data("Run make login-guide from the source directory.\n".utf8))
        exit(1)
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let language = Locale.preferredLanguages.lazy.compactMap {
        Locale(identifier: $0).language.languageCode?.identifier
    }.first { $0 == "zh" || $0 == "en" }
    let guide = LoginGuide(appURL: URL(fileURLWithPath: args[1]), version: args[2], chinese: language == "zh")
    guide.openSettings()
    withExtendedLifetime(guide) { app.run() }
}
#endif
