import AppKit
import Testing
@testable import CommandTab

final class TestProcess: NSRunningApplication, @unchecked Sendable {
    let pid: pid_t
    let policy: NSApplication.ActivationPolicy
    let location: URL?
    var mockHidden = false
    var exited = false
    override var processIdentifier: pid_t { pid }
    override var activationPolicy: NSApplication.ActivationPolicy { policy }
    override var bundleURL: URL? { location }
    override var isHidden: Bool { mockHidden }
    override var isTerminated: Bool { exited }

    init(_ pid: pid_t, _ policy: NSApplication.ActivationPolicy, _ path: String?) {
        self.pid = pid
        self.policy = policy
        self.location = path.map { URL(fileURLWithPath: $0) }
        super.init()
    }
}

private let frame = CGRect(x: 0, y: 33, width: 1470, height: 835)
private let helperOnly = WindowStack(entries: [.init(pid: 20, frame: frame), .init(pid: 20, frame: frame)])

@Test func anEmbeddedWindowOwnerKeepsItsIdentityAndUsesTheHostForDisplay() throws {
    for path in ["/Example/Client", "/Example/Other.app"] {
        let host = TestProcess(10, .regular, path)
        let child = TestProcess(20, .accessory, path + "/Contents/Frameworks/Renderer.app")
        let sources = WindowSource.visible(in: helperOnly, applications: [host, child], parentOf: { _ in 10 })
        try #require(sources.count == 1)
        #expect(sources[0].isHelper)
        #expect(sources[0].application === host)
        #expect(sources[0].process === child)
        #expect(WindowSource.focusSource(for: host, sources: sources)?.process === child)
        #expect(WindowSource.focusSource(for: child, sources: sources)?.process === child)
    }
}

@Test func existingHostWindowsDoNotAcquireExtraHelperCards() {
    let host = TestProcess(10, .regular, "/Example/Client")
    let helper = TestProcess(20, .accessory, "/Example/Client/Contents/Renderer.app")
    let both = WindowStack(entries: [.init(pid: 20, frame: frame), .init(pid: 10, frame: frame)])
    let list = WindowSource.visible(in: both, applications: [helper, host], parentOf: { _ in 10 })
    #expect(list.map(\.pid) == [10])
    #expect(list.first?.isHelper == false)
    #expect(WindowSource.focusSource(for: host, sources: list)?.process === host)
}

@Test func unrelatedBackgroundHiddenAndOrphanProcessesAreExcluded() {
    let host = TestProcess(10, .regular, "/Example/Client")
    let helper = TestProcess(20, .accessory, "/Example/Client/Contents/Renderer.app")
    func excluded(_ child: TestProcess, _ parent: pid_t? = 10) -> Bool {
        WindowSource.visible(in: helperOnly, applications: [host, child], parentOf: { _ in parent }).isEmpty
    }
    for path in [nil, "/Example/Client-B/Contents/Fake.app", "/Example/Client/Contents/../Other.app"] {
        #expect(excluded(TestProcess(20, .accessory, path)))
    }
    #expect(excluded(TestProcess(20, .prohibited, "/Example/Client/Contents/Worker.app")))
    #expect(excluded(helper, nil))
    #expect(excluded(helper, 30))
    helper.mockHidden = true
    #expect(excluded(helper))
    helper.mockHidden = false
    host.mockHidden = true
    #expect(excluded(helper))
    host.mockHidden = false
    host.exited = true
    #expect(excluded(helper))
}

@Test func onlyStandardDocumentLikeHelperWindowsCanPass() {
    for role in [nil, kAXUnknownSubrole, kAXDialogSubrole, kAXFloatingWindowSubrole] {
        #expect(!DesktopWindow.isDocument(subrole: role, main: true, focused: true, hasMinimizeButton: true))
    }
    #expect(!DesktopWindow.isDocument(subrole: kAXStandardWindowSubrole, main: false, focused: false, hasMinimizeButton: false))
    #expect(DesktopWindow.isDocument(subrole: kAXStandardWindowSubrole, main: true, focused: false, hasMinimizeButton: false))
    #expect(DesktopWindow.isDocument(subrole: kAXStandardWindowSubrole, main: false, focused: true, hasMinimizeButton: false))
    #expect(DesktopWindow.isDocument(subrole: kAXStandardWindowSubrole, main: false, focused: false, hasMinimizeButton: true))
}

@Test func processInfoReturnsTheActualParentOfTheTestRunner() {
    #expect(WindowSource.parentPID(of: getpid()) == getppid())
}

@Test @MainActor func onlyTheVerifiedHostAndWindowOwnerShareFocus() throws {
    let host = TestProcess(10, .regular, "/Example/Client")
    let child = TestProcess(20, .accessory, "/Example/Client/Contents/Renderer.app")
    let sources = WindowSource.visible(in: helperOnly, applications: [host, child], parentOf: { _ in 10 })
    let source = try #require(WindowSource.focusSource(for: host, sources: sources))
    #expect(source.acceptsFocus(from: 10))
    #expect(source.acceptsFocus(from: 20))
    #expect(!source.acceptsFocus(from: 30))
    #expect(!source.acceptsFocus(from: nil))
    #expect(!CommandTab.isExternalActivation(20, previous: 10, source: source))
    #expect(!CommandTab.isExternalActivation(10, previous: 20, source: source))
    #expect(!CommandTab.isExternalActivation(10, previous: 10, source: nil))
    #expect(!CommandTab.isExternalActivation(getpid(), previous: 10, source: nil))
    #expect(CommandTab.isExternalActivation(30, previous: 10, source: source))
    #expect(CommandTab.isExternalActivation(20, previous: 30, source: source))
    #expect(CommandTab.isExternalActivation(20, previous: 10, source: nil))
    child.exited = true
    #expect(!source.acceptsFocus(from: 10))
    #expect(!source.acceptsFocus(from: 20))
}
