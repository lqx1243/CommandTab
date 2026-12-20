import AppKit
import CoreGraphics

/// Recognize system overlays in an existing on-screen window list. The layer
/// numbers are observed conventions, so require a matching owner and display.
enum SystemOverview {
    static func isActive(in rows: [[String: Any]]) -> Bool {
        isActive(in: rows, windowManagerPIDs: {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.WindowManager")
                .compactMap { $0.isTerminated ? nil : $0.processIdentifier }
        }, displays: displayBounds)
    }

    static func isActive(in rows: [[String: Any]], windowManagerPIDs: () -> [pid_t],
                         displays: () -> [CGRect]) -> Bool {
        // Defer both lookups until needed, and reuse them only for this snapshot.
        lazy var owners = windowManagerPIDs()
        lazy var screens = displays()
        for row in rows {
            guard let layer = row[kCGWindowLayer as String] as? Int,
                  layer == 18 || layer == 19 || layer == 14,
                  (row[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  row[kCGWindowIsOnscreen as String] as? Bool != false,
                  let pid = row[kCGWindowOwnerPID as String] as? pid_t, pid > 0,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  // Stage Manager icons can share layer 19 even at rest.
                  frame.size.width >= 256, frame.size.height >= 48,
                  owners.contains(pid) else { continue }

            let tolerance: CGFloat = 4
            for screen in screens where !screen.isEmpty {
                guard abs(frame.minX - screen.minX) <= tolerance,
                      abs(frame.maxX - screen.maxX) <= tolerance else { continue }
                if layer == 14 {
                    // The Spaces bar can slide in before the shield and leave after it.
                    if frame.height <= screen.height / 3, frame.minY <= screen.minY + tolerance,
                       frame.maxY > screen.minY + tolerance { return true }
                } else if abs(frame.minY - screen.minY) <= tolerance,
                          abs(frame.maxY - screen.maxY) <= tolerance {
                    return true // Show Desktop (18) or Mission Control / App Exposé (19).
                }
            }
        }
        return false
    }

    // CG display bounds and window frames share global, top-left coordinates.
    private static func displayBounds() -> [CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map(CGDisplayBounds)
    }
}
