import CoreGraphics
import Foundation

/// AX sometimes reports more "standard windows" than the app actually draws.
/// One visible, normal-layer WindowServer entry can back only one AX window.
struct WindowStack {
    struct Entry {
        let pid: pid_t
        let frame: CGRect

        func matches(pid: pid_t, frame: CGRect) -> Bool {
            // AX can use fractional points, while WindowServer rounds to pixels.
            self.pid == pid && !frame.isEmpty &&
                abs(frame.minX - self.frame.minX) <= 2 && abs(frame.minY - self.frame.minY) <= 2 &&
                abs(frame.maxX - self.frame.maxX) <= 2 && abs(frame.maxY - self.frame.maxY) <= 2
        }
    }

    struct Candidate {
        let pid: pid_t
        let frame: CGRect?
        let focused: Bool
        let main: Bool
        let hidden: Bool
        var requiresExactMatch = false
    }

    let entries: [Entry]

    private static func visibleRows() -> [[String: Any]]? {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]]
    }

    static func canSwitchNow() -> Bool {
        guard let rows = visibleRows() else { return false }
        return !SystemOverview.isActive(in: rows)
    }

    static func current(forSwitching: Bool = false) -> WindowStack? {
        // Use the same frame for the overview check and the window candidates.
        guard let info = visibleRows(), !forSwitching || !SystemOverview.isActive(in: info) else { return nil }
        let entries: [Entry] = info.compactMap { row in
            guard row[kCGWindowLayer as String] as? Int == 0,
                  (row[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = row[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds), !frame.isEmpty
            else { return nil }
            return Entry(pid: pid, frame: frame)
        }
        return WindowStack(entries: entries)
    }

    /// Only include windows backed by the currently displayed Spaces. A hidden
    /// application has no reliable on-screen placement until the user unhides it.
    func order(_ candidates: [Candidate]) -> [Int] {
        var remaining = candidates.indices.filter { !candidates[$0].hidden }
        var slots = Array<Int?>(repeating: nil, count: entries.count)
        for (slot, surface) in entries.enumerated() {
            let matches = remaining.filter {
                let window = candidates[$0]
                guard let frame = window.frame else { return false }
                return surface.matches(pid: window.pid, frame: frame)
            }
            guard let index = matches.first(where: { candidates[$0].focused }) ??
                matches.first(where: { candidates[$0].main }) ?? matches.first else { continue }
            remaining.removeAll { $0 == index }
            slots[slot] = index
        }
        // Some applications include the title bar in only one API. Match those
        // windows before considering any AX handles without geometry.
        for slot in entries.indices where slots[slot] == nil {
            let surface = entries[slot]
            guard let index = remaining.first(where: {
                let window = candidates[$0]
                guard window.pid == surface.pid, !window.requiresExactMatch, window.main || window.focused,
                      let frame = window.frame else { return false }
                return abs(frame.minX - surface.frame.minX) <= 2 &&
                    abs(frame.maxX - surface.frame.maxX) <= 2 &&
                    abs(frame.maxY - surface.frame.maxY) <= 2 &&
                    abs(frame.minY - surface.frame.minY) <= 64
            }) else { continue }
            remaining.removeAll { $0 == index }
            slots[slot] = index
        }
        // A missing frame is usable only for an unambiguous one-to-one pairing.
        // Count all unmatched handles, including those whose bounds disagreed.
        let vacant = entries.indices.filter { slots[$0] == nil }
        let surfaces = Dictionary(grouping: vacant) { entries[$0].pid }
        let handles = Dictionary(grouping: remaining) { candidates[$0].pid }
        for (pid, indices) in handles where indices.count == 1 {
            let index = indices[0]
            let window = candidates[index]
            guard !window.requiresExactMatch, window.frame == nil, window.focused || window.main,
                  let available = surfaces[pid], available.count == 1 else { continue }
            slots[available[0]] = index
        }
        return slots.compactMap { $0 }
    }
}
