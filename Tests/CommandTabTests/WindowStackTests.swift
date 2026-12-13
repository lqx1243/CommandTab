import CoreGraphics
import Foundation
import Testing
@testable import CommandTab

private let large = CGRect(x: 0, y: 33, width: 1470, height: 835)
private let small = CGRect(x: 100, y: 200, width: 620, height: 400)

private func candidate(_ frame: CGRect?, pid: pid_t = 1, focused: Bool = false,
                       main: Bool = false, hidden: Bool = false) -> WindowStack.Candidate {
    .init(pid: pid, frame: frame, focused: focused, main: main, hidden: hidden)
}

@Test func floatingOverlayAndHiddenPanelsDoNotBecomeExtraChoices() {
    let stack = WindowStack(entries: [.init(pid: 1, frame: large)])
    let items = [
        candidate(CGRect(x: 678, y: -52, width: 1138, height: 1815)),
        candidate(CGRect(x: 0, y: 0, width: 1470, height: 33)),
        candidate(large, focused: true),
        candidate(nil),
    ]
    #expect(stack.order(items) == [2])
}

@Test func onlyOneChoicePerRealWindowEvenWithMultipleAXHandles() {
    let stack = WindowStack(entries: [.init(pid: 1, frame: large)])
    #expect(stack.order([candidate(large), candidate(large, main: true)]) == [1])
    #expect(stack.order([candidate(large, main: true), candidate(large, focused: true)]) == [1])
}

@Test func identicallyPositionedWindowsRetainSeparateStackSlots() {
    let stack = WindowStack(entries: [
        .init(pid: 1, frame: large), .init(pid: 2, frame: large), .init(pid: 1, frame: large),
    ])
    let items = [candidate(large), candidate(large, focused: true), candidate(large, pid: 2)]
    #expect(stack.order(items) == [1, 2, 0])
}

@Test func preservesTwoDocumentsAndFractionalBounds() {
    let stack = WindowStack(entries: [.init(pid: 1, frame: small), .init(pid: 1, frame: large)])
    #expect(stack.order([candidate(large), candidate(small.offsetBy(dx: -0.5, dy: 1))]) == [1, 0])
}

@Test func missingBoundsCannotBorrowASlotFromAnotherProcess() {
    let stack = WindowStack(entries: [.init(pid: 1, frame: large), .init(pid: 2, frame: small)])
    #expect(stack.order([candidate(large), candidate(nil, main: true), candidate(nil, pid: 2, main: true)]) == [0, 2])
}

@Test func missingBoundsCannotDisplaceAnUnmatchedWindowFromTheSameProcess() {
    let stack = WindowStack(entries: [.init(pid: 1, frame: large)])
    let drifted = candidate(large.offsetBy(dx: 4, dy: 0), main: true)
    #expect(stack.order([drifted, candidate(nil)]).isEmpty)
    #expect(stack.order([candidate(nil, focused: true), drifted]).isEmpty)
}

@Test func missingBoundsNeedOneCredibleHandleAndOneUnclaimedSurface() {
    let one = WindowStack(entries: [.init(pid: 1, frame: large)])
    let two = WindowStack(entries: [.init(pid: 1, frame: large), .init(pid: 1, frame: small)])
    let focused = candidate(nil, focused: true)
    #expect(one.order([focused]) == [0])
    #expect(one.order([candidate(nil)]).isEmpty)
    #expect(one.order([candidate(nil, main: true, hidden: true)]).isEmpty)
    #expect(one.order([focused, candidate(nil)]).isEmpty)
    #expect(two.order([focused]).isEmpty)
}

@Test func missingBoundsAreResolvedAfterExactAndTitleBarMatches() {
    let secondDisplay = small.offsetBy(dx: -1440, dy: 0)
    let stack = WindowStack(entries: [
        .init(pid: 1, frame: small), .init(pid: 1, frame: large), .init(pid: 1, frame: secondDisplay),
    ])
    let cropped = large.divided(atDistance: 32, from: .minYEdge).remainder
    let windows = [candidate(cropped, main: true), candidate(secondDisplay), candidate(nil, focused: true)]
    #expect(stack.order(windows) == [2, 0, 1])
}

@Test func aMainWindowOnAnotherDesktopCannotClaimAnUnrelatedSurface() {
    let stack = WindowStack(entries: [.init(pid: 1, frame: large)])
    #expect(stack.order([candidate(small, main: true), candidate(large, hidden: true)]).isEmpty)
    let withoutTitleBar = CGRect(x: large.minX, y: large.minY + 32,
                                 width: large.width, height: large.height - 32)
    #expect(stack.order([candidate(small, main: true), candidate(withoutTitleBar, focused: true)]) == [1])
}

@Test func switchingSpacesExcludesHiddenAndOffSpaceWindowsButKeepsBothDisplays() {
    let secondDisplay = small.offsetBy(dx: -1440, dy: 0)
    let stack = WindowStack(entries: [.init(pid: 1, frame: large), .init(pid: 2, frame: secondDisplay)])
    let candidates = [
        candidate(large, pid: 3, hidden: true),
        candidate(small, pid: 1),
        candidate(secondDisplay, pid: 2),
        candidate(large, pid: 1, focused: true),
        candidate(large, pid: 4, main: true)
    ]
    #expect(stack.order(candidates) == [3, 2])
    #expect(WindowStack(entries: []).order(candidates).isEmpty)
}

private func helperWindow(_ frame: CGRect?, main: Bool = false, hidden: Bool = false) -> WindowStack.Candidate {
    .init(pid: 2, frame: frame, focused: false, main: main, hidden: hidden, requiresExactMatch: true)
}

@Test func helperDuplicatesNeedSeparateVisibleSurfaces() {
    let surface = WindowStack.Entry(pid: 2, frame: large)
    let windows = [helperWindow(large), helperWindow(large, main: true), helperWindow(small)]
    #expect(WindowStack(entries: [surface]).order(windows) == [1])
    // Even same-title windows with identical bounds are distinct if both are on screen.
    #expect(WindowStack(entries: [surface, surface]).order(windows) == [1, 0])
}

@Test func helperCannotUseMissingBoundsOrTitleBarFallback() {
    let stack = WindowStack(entries: [.init(pid: 2, frame: large)])
    let cropped = large.divided(atDistance: 32, from: .minYEdge).remainder
    #expect(stack.order([helperWindow(nil, main: true)]).isEmpty)
    #expect(stack.order([helperWindow(cropped, main: true)]).isEmpty)
    #expect(stack.order([candidate(nil, pid: 2, main: true)]) == [0])
    #expect(stack.order([candidate(cropped, pid: 2, main: true)]) == [0])
}

@Test func helperMatchesOnlyItsOwnVisibleSurfaceOnTheCurrentSpace() {
    let windows = [helperWindow(large, hidden: true), helperWindow(small, main: true)]
    let first = WindowStack(entries: [.init(pid: 2, frame: large), .init(pid: 1, frame: small)])
    let second = WindowStack(entries: [.init(pid: 2, frame: small)])
    #expect(first.order(windows).isEmpty)
    #expect(second.order(windows) == [1])
}

@Test(.enabled(if: CGSessionCopyCurrentDictionary() != nil, "Requires a Quartz GUI session"))
func currentStackReturnsValidWindowServerMetadata() throws {
    let stack = try #require(WindowStack.current())
    // An empty desktop is valid. No particular application or window is required.
    let valid = stack.entries.allSatisfy { entry in
        let frame = entry.frame
        return entry.pid > 0 && !frame.isEmpty && !frame.isInfinite &&
            frame.minX.isFinite && frame.minY.isFinite && frame.maxX.isFinite && frame.maxY.isFinite
    }
    #expect(valid)
}
