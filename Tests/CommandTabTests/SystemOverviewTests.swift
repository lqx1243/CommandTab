import CoreGraphics
import Foundation
import Testing
@testable import CommandTab

private let primary = CGRect(x: 0, y: 0, width: 1470, height: 956)
private let secondary = CGRect(x: -1920, y: -420, width: 1920, height: 1080)
private let manager: pid_t = 42

private func surface(_ layer: Int, _ frame: CGRect, pid: pid_t = manager) -> [String: Any] {
    [kCGWindowLayer as String: layer, kCGWindowOwnerPID as String: pid,
     kCGWindowBounds as String: frame.dictionaryRepresentation,
     kCGWindowAlpha as String: 1.0]
}

private func active(_ row: [String: Any]) -> Bool {
    SystemOverview.isActive(in: [row], windowManagerPIDs: { [manager] }, displays: { [primary, secondary] })
}

@Test(arguments: [18, 19])
func overviewRequiresAFullDisplayOnTheCorrectScreen(_ layer: Int) {
    #expect(active(surface(layer, primary)))
    #expect(active(surface(layer, secondary.insetBy(dx: 2, dy: 3))))
    #expect(!active(surface(layer, secondary.offsetBy(dx: 0, dy: 420))))
    #expect(!active(surface(layer, primary.offsetBy(dx: -primary.width, dy: 0))))
    #expect(!active(surface(layer, primary.insetBy(dx: 0, dy: 20))))
    #expect(!active(surface(layer, primary.union(secondary))))
}

@Test func spacesBarCanAppearAloneDuringOverviewTransitions() {
    for screen in [primary, secondary] {
        let bar = screen.divided(atDistance: 128, from: .minYEdge).slice
        #expect(active(surface(14, bar)))
        #expect(active(surface(14, bar.offsetBy(dx: 0, dy: -64))))
        #expect(!active(surface(14, bar.offsetBy(dx: 0, dy: -128))))
        #expect(!active(surface(14, bar.offsetBy(dx: 0, dy: 75))))
        #expect(!active(surface(14, bar.insetBy(dx: 40, dy: 0))))
        #expect(!active(surface(14, screen)))
    }
}

@Test func overviewIgnoresOrdinaryWindowsAndStageIconsBeforeDoingLookups() {
    var hidden = surface(19, primary)
    hidden[kCGWindowAlpha as String] = 0.0
    var offscreen = surface(18, secondary)
    offscreen[kCGWindowIsOnscreen as String] = false
    let rows = [surface(0, primary), surface(20, primary), surface(101, primary),
                surface(19, CGRect(x: -90, y: 0, width: 66, height: 82)),
                surface(14, primary.divided(atDistance: 32, from: .minYEdge).slice),
                hidden, offscreen, [kCGWindowLayer as String: 19]]
    let found = SystemOverview.isActive(in: rows, windowManagerPIDs: {
        Issue.record("Unexpected process lookup")
        return []
    }, displays: {
        Issue.record("Unexpected display lookup")
        return []
    })
    #expect(!found)
}

@Test func overviewVerifiesProcessIdentityAndReusesLookupsOnlyWithinASnapshot() {
    var impostor = surface(18, primary, pid: 7)
    impostor[kCGWindowOwnerName as String] = "WindowManager"
    #expect(!active(impostor))
    var processReads = 0, displayReads = 0
    let rows = [impostor, surface(19, primary.offsetBy(dx: 80, dy: 0)), surface(18, primary)]
    func scan(_ owners: [pid_t], _ screens: [CGRect]) -> Bool {
        SystemOverview.isActive(in: rows, windowManagerPIDs: {
            processReads += 1
            return owners
        }, displays: {
            displayReads += 1
            return screens
        })
    }
    #expect(scan([manager], [primary]))
    #expect(!scan([], [primary]))
    #expect(!scan([manager], []))
    #expect(processReads == 3)
    #expect(displayReads == 2)
}
