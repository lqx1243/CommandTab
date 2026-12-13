import Testing
@testable import CommandTab

private struct Window: Identifiable, Equatable {
    let id: Int
    var title = "同一应用的同名窗口"
}

private typealias State = SwitcherState<Window>
private let a = Window(id: 1), b = Window(id: 2), c = Window(id: 3)

@Test func quickSwitchTogglesBetweenTheLastTwoWindows() {
    var state = State()
    for window in [c, a, b] { state.noteFocus(window.id) }
    state.advance { ([c, a, b], b.id) }
    #expect(state.windows == [b, a, c])
    #expect(state.finish() == a)
    state.advance { ([a, c, b], a.id) }
    #expect(state.finish() == b)
}

@Test func orderIsFrozenAndWrapsAtTheEnd() {
    var state = State()
    var reads = 0
    func snapshot() -> State.Snapshot {
        reads += 1
        return ([a, b, c], a.id)
    }
    for index in [1, 2, 0, 1, 2, 0] {
        state.advance(snapshot: snapshot)
        #expect(state.selected == index)
        state.noteFocus(c.id)
    }
    #expect(reads == 1)
    #expect(state.finish() == a)
}

@Test func finishingReleasesSnapshotWithoutInventingFocusChanges() {
    var state = State()
    state.noteFocus(b.id)
    state.advance { ([a, b, c], a.id) }
    state.advance { ([a, b, c], a.id) }
    #expect(state.finish() == c)
    #expect(state.selected == nil)
    #expect(state.windows.isEmpty)
    state.advance { ([a, c, b], a.id) }
    #expect(state.finish() == b)
}

@Test func closedWindowsAreExcludedAndTitlesDoNotDefineIdentity() {
    var state = State()
    for id in [a.id, b.id, c.id] { state.noteFocus(id) }
    let renamed = Window(id: a.id, title: "Renamed")
    state.advance { ([renamed, c], c.id) }
    #expect(state.windows == [c, renamed])
    #expect(state.finish() == renamed)
}

@Test func visitingAnotherSpacePreservesTheOrderOnReturn() {
    var state = State()
    for id in [a.id, c.id, b.id] { state.noteFocus(id) }
    state.advance { ([], nil) }
    #expect(state.finish() == nil)
    let other = Window(id: 4)
    state.advance { ([other], other.id) }
    #expect(state.windows == [other])
    #expect(state.finish() == other)
    state.advance { ([a, b, c], b.id) }
    #expect(state.finish() == c)
}

@Test func emptySingleAndUnfocusedDesktops() {
    var state = State()
    state.advance { ([], nil) }
    #expect(state.finish() == nil)
    state.advance { ([a], a.id) }
    #expect(state.finish() == a)
    state.advance { ([b, c], a.id) }
    #expect(state.finish() == b)
    state.advance { ([b, c], nil) }
    #expect(state.finish() == b)
}

@Test func anUnobservedWindowUsesItsInitialStackingOrder() {
    var state = State()
    state.advance { ([c, b, a], b.id) }
    #expect(state.windows == [b, c, a])
    #expect(state.finish() == c)
}

@Test func returningFromAnotherAppSelectsTheExactDocument() {
    var state = State()
    let editorA = Window(id: 11, title: "Untitled")
    let editorB = Window(id: 12, title: "Untitled")
    let finder = Window(id: 20, title: "Downloads")
    for window in [editorA, finder, editorB] { state.noteFocus(window.id) }
    state.advance { ([editorA, editorB, finder], editorB.id) }
    #expect(state.finish() == finder)
    state.advance { ([finder, editorA, editorB], finder.id) }
    #expect(state.finish() == editorB)
}

@Test func emptyDesktopIsCheckedOnlyOncePerGesture() {
    var state = State()
    var reads = 0
    for _ in 0..<20 {
        state.advance {
            reads += 1
            return ([], nil)
        }
    }
    #expect(reads == 1)
    #expect(state.selected == nil)
    #expect(state.finish() == nil)
    state.advance { ([b, c], nil) }
    #expect(state.finish() == b)
}

@Test func clickingIdenticallyTitledWindowsUsesTheDisplayedOrder() {
    var state = State()
    for window in [c, a, b] { state.noteFocus(window.id) }
    state.advance { ([a, c, b], b.id) }
    #expect(state.windows == [b, a, c])
    #expect(state.select(2) == true)
    #expect(state.finish() == c)
}

@Test func keyboardContinuesFromTheClickedGlobalIndexWithoutReloading() {
    var state = State()
    let windows = (0..<10_000).map { Window(id: $0) }
    state.advance { (windows, nil) }
    #expect(state.select(9_407) == true)
    #expect(state.selected == 9_407)
    state.advance { ([], nil) }
    #expect(state.selected == 9_408)
    #expect(state.select(9_999) == true)
    state.advance { ([], nil) }
    #expect(state.finish() == windows.first)
}

@Test func invalidClicksPreserveTheSelectionOrEmptySnapshot() {
    var state = State()
    #expect(state.select(0) == false)
    state.advance { ([], nil) }
    #expect(state.select(0) == false)
    #expect(state.finish() == nil)
    state.advance { ([a, b, c], a.id) }
    for index in [Int.min, -1, 3, Int.max] {
        #expect(state.select(index) == false)
    }
    #expect(state.finish() == b)
}

@Test func cancellingAfterClickIgnoresLateClicksAndPreservesHistory() {
    var state = State()
    state.noteFocus(b.id)
    state.advance { ([a, b, c], a.id) }
    #expect(state.select(2) == true)
    _ = state.finish() // Cancel without activating the highlighted window.
    #expect(state.select(0) == false)
    #expect(state.selected == nil)
    state.advance { ([a, c, b], a.id) }
    #expect(state.windows == [a, b, c])
    #expect(state.finish() == b)
}
