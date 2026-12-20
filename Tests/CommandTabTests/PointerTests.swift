import AppKit
import Carbon.HIToolbox
import Testing
@testable import CommandTab

// Exercise real AppKit hit testing without ordering the test panel on the desktop.
final class OffscreenPanel: NSPanel {
    private var shown = false
    private(set) var dismissals = 0
    override var isVisible: Bool { shown }
    override func orderFrontRegardless() { shown = true }
    override func orderOut(_ sender: Any?) {
        dismissals += 1
        shown = false
    }
}

@MainActor
private func fixture() -> (OffscreenPanel, SwitcherPanel) {
    _ = NSApplication.shared
    let panel = OffscreenPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: true)
    let switcher = SwitcherPanel(panel: panel)
    switcher.beginGesture()
    return (panel, switcher)
}

@MainActor
private func sample(_ index: Int) -> SwitcherPanel.Item {
    .init(name: "Sample", title: "Document", icon: nil)
}

@Test @MainActor func firstClickOnTitleIconOrAppNameTargetsTheWholeCard() throws {
    let (panel, switcher) = fixture()
    var picks: [Int] = []
    switcher.onPick = { picks.append($0) }
    switcher.show(count: 3, selected: 1, itemAt: sample)
    #expect(!panel.ignoresMouseEvents)
    #expect(panel.becomesKeyOnlyIfNeeded)
    let root = try #require(panel.contentView as? SwitcherPanel.Backdrop)
    let tiles = root.cards.subviews.compactMap { $0 as? SwitcherPanel.Tile }
    try #require(tiles.count == 3)
    let target = tiles[0]
    #expect(target.trackingAreas.first?.options.contains(.activeAlways) == true)
    let hover = try #require(NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: .command,
        timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1, trackingNumber: 1, userData: nil))
    target.mouseEntered(with: hover)
    #expect(target.hovered && !target.selected)
    #expect(tiles[1].selected && picks.isEmpty)
    target.mouseExited(with: hover)
    #expect(!target.hovered)

    try #require(target.subviews.count == 3)
    for child in target.subviews {
        let point = root.convert(NSPoint(x: child.bounds.midX, y: child.bounds.midY), from: child)
        let hit = try #require(root.hitTest(point))
        #expect(hit === target)
        #expect(!hit.needsPanelToBecomeKey)
        let click = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: .command,
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        #expect(hit.acceptsFirstMouse(for: click))
        hit.mouseDown(with: click)
    }
    #expect(picks == [0, 0, 0])
    #expect(target.selected && !tiles[1].selected)
    #expect(!(root.hitTest(NSPoint(x: 25, y: 25)) is SwitcherPanel.Tile))
    switcher.hide()
    switcher.showEmpty(hasMinimizedWindows: true)
    #expect(panel.ignoresMouseEvents)
    switcher.hide()
}

@Test @MainActor func clickingAfterScrollingUsesTheGlobalIndexAndRejectsStaleCards() throws {
    let (panel, switcher) = fixture()
    let root = try #require(panel.contentView as? SwitcherPanel.Backdrop)
    var picks: [Int] = []
    switcher.onPick = { picks.append($0) }
    switcher.show(count: 397, selected: 0, itemAt: sample)
    let first = try #require(root.cards.subviews.first as? SwitcherPanel.Tile)
    switcher.show(count: 397, selected: 395, itemAt: sample)
    let last = try #require(root.cards.subviews.last as? SwitcherPanel.Tile)
    let click = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: .command,
        timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
    first.mouseDown(with: click)
    last.mouseDown(with: click)
    switcher.hide()
    switcher.beginGesture()
    switcher.show(count: 397, selected: 396, itemAt: sample)
    last.mouseDown(with: click)
    #expect(picks == [396])
    switcher.hide()
}

// These events go directly to the routing code. No system tap or event posting.
@Test @MainActor func mouseCommitDiscardsQueuedStepsAndDoesNotCommitAgainOnRelease() async throws {
    var actions: [HotKeys.Action] = []
    let keys = HotKeys { actions.append($0) }
    let down = try #require(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Tab), keyDown: true))
    down.flags = .maskCommand
    let up = try #require(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Tab), keyDown: false))
    up.flags = []
    #expect(keys.consume(.keyDown, event: down))
    keys.cancel()
    down.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
    #expect(keys.consume(.keyDown, event: down))
    #expect(!keys.consume(.flagsChanged, event: up))
    #expect(keys.consume(.keyUp, event: up))
    await Task.yield()
    #expect(actions.isEmpty)

    down.setIntegerValueField(.keyboardEventAutorepeat, value: 0)
    #expect(keys.consume(.keyDown, event: down))
    #expect(keys.consume(.keyUp, event: up))
    #expect(!keys.consume(.flagsChanged, event: up))
    try await Task.sleep(for: .milliseconds(50))
    #expect(actions == [.forward, .commit])
}

@Test @MainActor func interruptedFilterCancelsPendingStepsAndDoesNotCommit() async throws {
    var actions: [HotKeys.Action] = []
    let keys = HotKeys { actions.append($0) }
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Tab), keyDown: true))
    event.flags = .maskCommand
    #expect(!keys.isActive)
    for interruption in [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput] {
        #expect(keys.consume(.keyDown, event: event))
        #expect(!keys.consume(interruption, event: event))
        #expect(keys.consume(.keyUp, event: event))
        try await Task.sleep(for: .milliseconds(20))
        #expect(actions == [.interrupted])
        actions.removeAll()
    }
    #expect(keys.consume(.keyDown, event: event))
    keys.stop()
    try await Task.sleep(for: .milliseconds(20))
    #expect(actions.isEmpty)
    #expect(!keys.consume(.keyUp, event: event))
}
