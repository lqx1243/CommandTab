import AppKit
import QuartzCore

/// Move the two windows in opposite directions inside a fixed 20 × 18 pt template.
/// Only the short entrance and return schedule frames. Holding Tab costs no ticks.
@MainActor
final class MenuIconMotion {
    static let last = 9
    static let frames = (0...last).map { CommandTab.menuIcon(offset: CGFloat($0) / 2) }
    private var timer: Timer?
    private var index = 0
    private var target = 0

    func setSwitching(_ active: Bool, on button: NSButton) {
        let next = active ? Self.last : 0
        guard next != target else { return }
        timer?.invalidate()
        timer = nil
        target = next
        guard index != target else { return }

        // Reverse from the current frame on a quick release. Skip missed frames
        // if the main loop was busy instead of extending the animation.
        let start = CACurrentMediaTime()
        let from = index
        let interval = 1.0 / 60
        let timer = Timer(fire: Date(timeIntervalSinceNow: interval), interval: interval, repeats: true) {
            [weak self, weak button] timer in
            MainActor.assumeIsolated {
                guard let self, let button, self.timer === timer else { timer.invalidate(); return }
                let steps = max(1, Int(((CACurrentMediaTime() - start) / interval).rounded()))
                let frame = from < next ? min(from + steps, next) : max(from - steps, next)
                if frame != self.index {
                    self.index = frame
                    button.image = Self.frames[frame]
                }
                if frame == next {
                    timer.invalidate()
                    self.timer = nil
                }
            }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func reset(on button: NSButton? = nil) {
        timer?.invalidate()
        timer = nil
        if index != 0 { button?.image = Self.frames[0] }
        index = 0
        target = 0
    }
}
