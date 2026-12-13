/// History stores identities only. A gesture keeps its own fixed, short-lived list.
struct SwitcherState<Window: Identifiable> {
    typealias Snapshot = (windows: [Window], focused: Window.ID?)

    private var recent: [Window.ID] = []
    private var hasSnapshot = false
    private(set) var windows: [Window] = []
    private(set) var selected: Int?

    mutating func noteFocus(_ id: Window.ID) {
        guard recent.first != id else { return }
        recent.removeAll { $0 == id }
        recent.insert(id, at: 0)
        // Bound retained handles even when many windows open and close between gestures.
        if recent.count > 512 { recent.removeLast() }
    }

    mutating func advance(snapshot: () -> Snapshot) {
        if !hasSnapshot {
            hasSnapshot = true
            let (candidates, focused) = snapshot()
            // A window missing from this Space may still be open on another.
            // Rank only current candidates against the bounded ID history.
            if let focused, candidates.contains(where: { $0.id == focused }) {
                noteFocus(focused)
                selected = 0
            }

            // Stable sort preserves front-to-back order for windows we haven't observed yet.
            let rank = Dictionary(uniqueKeysWithValues: recent.enumerated().map { ($1, $0) })
            windows = candidates.sorted {
                rank[$0.id, default: Int.max] < rank[$1.id, default: Int.max]
            }
        }
        guard !windows.isEmpty else { return }
        if let index = selected {
            selected = (index + 1) % windows.count
        } else {
            // The desktop or a menu-bar application may have no eligible focused window.
            selected = 0
        }
    }

    /// The panel sends an index into this gesture's full list, even when scrolled.
    mutating func select(_ index: Int) -> Bool {
        guard hasSnapshot, windows.indices.contains(index) else { return false }
        selected = index
        return true
    }

    mutating func finish() -> Window? {
        defer {
            windows = []
            selected = nil
            hasSnapshot = false
        }
        guard let selected else { return nil }
        return windows[selected]
    }
}
