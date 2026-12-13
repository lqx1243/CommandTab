import AppKit
import Testing
@testable import CommandTab

@Test @MainActor func menuFramesRetainTemplateSizeAndAccessibilityLabel() {
    _ = NSApplication.shared
    #expect(MenuIconMotion.frames.count == 10)
    for image in MenuIconMotion.frames {
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 20, height: 18))
        #expect(image.accessibilityDescription == AppStrings.current[.activeStatus])
    }
}

@Test @MainActor func onlyFirstValidSelectionStartsTheMenuMotion() {
    _ = NSApplication.shared
    let panel = OffscreenPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: true)
    let switcher = SwitcherPanel(panel: panel)
    func item(_ index: Int) -> SwitcherPanel.Item { .init(name: "Sample", title: "", icon: nil) }
    switcher.beginGesture()
    #expect(!switcher.show(count: 0, selected: 0, itemAt: item))
    #expect(switcher.show(count: 2, selected: 1, itemAt: item))
    #expect(!switcher.show(count: 2, selected: 0, itemAt: item))
    switcher.hide()
    switcher.beginGesture()
    #expect(switcher.show(count: 2, selected: 1, itemAt: item))
    switcher.hide()
}

@Test @MainActor func menuMotionReturnsAfterReleaseAndNeverOverwritesAWarnedState() async throws {
    _ = NSApplication.shared
    let button = NSButton()
    let frames = MenuIconMotion.frames
    let motion = MenuIconMotion()
    button.image = frames[0]
    motion.setSwitching(true, on: button)
    motion.setSwitching(false, on: button)
    #expect(button.image === frames[0])

    func waitFor(_ image: NSImage) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while button.image !== image && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(button.image === image)
    }
    motion.setSwitching(true, on: button)
    try await waitFor(frames[MenuIconMotion.last])
    motion.setSwitching(true, on: button)
    #expect(button.image === frames.last)
    motion.setSwitching(false, on: button)
    try await waitFor(frames[0])

    motion.setSwitching(true, on: button)
    try await waitFor(frames[MenuIconMotion.last])
    motion.setSwitching(false, on: button)
    motion.reset(on: button)
    #expect(button.image === frames[0])
    motion.setSwitching(true, on: button)
    motion.reset()
    let warning = NSImage(size: NSSize(width: 16, height: 16))
    button.image = warning
    try await Task.sleep(for: .milliseconds(200))
    #expect(button.image === warning)
}
