import ApplicationServices
import Cocoa
@testable import SwitchMate
import Testing

@Suite(.serialized)
struct SwitcherCardTransitionTests {
    // MARK: - Decision

    @Test func closingANonLastWindowRemovesOnlyThatWindow() {
        let transition = SwitcherCardTransition.after(
            .close, appHasOtherWindows: true, listsWindowlessApps: true,
            appIsWindowlessCandidate: true, appIsTerminated: false
        )
        #expect(transition == .removeWindow)
    }

    @Test func closingTheLastWindowOfARunningAppShowsItsWindowlessCard() {
        let transition = SwitcherCardTransition.after(
            .close, appHasOtherWindows: false, listsWindowlessApps: true,
            appIsWindowlessCandidate: true, appIsTerminated: false
        )
        #expect(transition == .becomeWindowless)
    }

    @Test func closingTheLastWindowRemovesItWhenWindowlessAppsAreHidden() {
        let transition = SwitcherCardTransition.after(
            .close, appHasOtherWindows: false, listsWindowlessApps: false,
            appIsWindowlessCandidate: true, appIsTerminated: false
        )
        #expect(transition == .removeWindow)
    }

    @Test func closingTheLastWindowRemovesItWhenTheAppIsFilteredOut() {
        let transition = SwitcherCardTransition.after(
            .close, appHasOtherWindows: false, listsWindowlessApps: true,
            appIsWindowlessCandidate: false, appIsTerminated: false
        )
        #expect(transition == .removeWindow)
    }

    @Test func closingTheLastWindowOfAnAppThatQuitRemovesTheApp() {
        let transition = SwitcherCardTransition.after(
            .close, appHasOtherWindows: false, listsWindowlessApps: true,
            appIsWindowlessCandidate: true, appIsTerminated: true
        )
        #expect(transition == .removeApp)
    }

    @Test(arguments: [true, false])
    func quittingRemovesTheAppRegardlessOfSettings(listsWindowlessApps: Bool) {
        for hasOtherWindows in [true, false] {
            let transition = SwitcherCardTransition.after(
                .quit, appHasOtherWindows: hasOtherWindows, listsWindowlessApps: listsWindowlessApps,
                appIsWindowlessCandidate: true, appIsTerminated: false
            )
            #expect(transition == .removeApp)
        }
    }

    // MARK: - Applying to the switcher list

    @Test @MainActor func windowlessCardTakesTheClosedWindowsSlotAndKeepsSelection() throws {
        let other = try #require(otherRunningApp())
        let coordinator = PreviewStateCoordinator()
        coordinator.windows = [
            window(of: other, id: 1),
            window(of: .current, id: 2),
            window(of: other, id: 3),
        ]
        coordinator.currIndex = 1

        coordinator.apply(.becomeWindowless, at: 1)

        #expect(coordinator.windows.count == 3)
        #expect(coordinator.windows[1].isWindowlessApp)
        #expect(coordinator.windows[1].app.processIdentifier == NSRunningApplication.current.processIdentifier)
        #expect(coordinator.windows[0].id == 1 && coordinator.windows[2].id == 3)
        #expect(coordinator.currIndex == 1)
    }

    @Test @MainActor func removingAWindowKeepsTheAppsOtherCards() throws {
        let other = try #require(otherRunningApp())
        let coordinator = PreviewStateCoordinator()
        coordinator.windows = [window(of: other, id: 1), window(of: .current, id: 2), window(of: .current, id: 3)]
        coordinator.currIndex = 1

        coordinator.apply(.removeWindow, at: 1)

        #expect(coordinator.windows.map(\.id) == [1, 3])
        #expect(coordinator.currIndex == 1)
    }

    @Test @MainActor func quitRemovesEveryCardOfTheApp() throws {
        let other = try #require(otherRunningApp())
        let coordinator = PreviewStateCoordinator()
        coordinator.listsWindowlessApps = true
        coordinator.windows = [
            window(of: .current, id: 1),
            window(of: other, id: 2),
            window(of: .current, id: 3),
            WindowInfo.windowlessEntry(for: .current),
        ]
        coordinator.currIndex = 2

        coordinator.handleCardAction(.quit, at: 2)

        #expect(coordinator.windows.count == 1)
        #expect(coordinator.windows[0].id == 2)
        #expect(!coordinator.windows.contains { $0.isWindowlessApp })
        #expect(coordinator.currIndex == 0)
    }

    @Test @MainActor func closeOfANonLastListedWindowRemovesOnlyThatWindow() throws {
        let other = try #require(otherRunningApp())
        let coordinator = PreviewStateCoordinator()
        coordinator.listsWindowlessApps = true
        coordinator.windows = [window(of: other, id: 1), window(of: other, id: 2), window(of: .current, id: 3)]
        coordinator.currIndex = 0

        coordinator.handleCardAction(.close, at: 0)

        #expect(coordinator.windows.map(\.id) == [2, 3])
        #expect(!coordinator.windows.contains { $0.isWindowlessApp })
    }

    // MARK: - Helpers

    private func otherRunningApp() -> NSRunningApplication? {
        let ownPid = NSRunningApplication.current.processIdentifier
        return NSWorkspace.shared.runningApplications.first { $0.processIdentifier != ownPid && !$0.isTerminated }
    }

    private func window(of app: NSRunningApplication, id: CGWindowID) -> WindowInfo {
        let appAX = AXUIElementCreateApplication(app.processIdentifier)
        return WindowInfo(
            windowProvider: MockPreviewWindow(
                windowID: id,
                frame: CGRect(x: 0, y: 0, width: 800, height: 600),
                title: "Window \(id)",
                owningApplicationBundleIdentifier: app.bundleIdentifier,
                owningApplicationProcessID: app.processIdentifier,
                isOnScreen: false,
                windowLayer: 0
            ),
            app: app,
            image: nil,
            axElement: appAX,
            appAxElement: appAX,
            closeButton: nil,
            lastAccessedTime: Date(),
            isMinimized: false,
            isHidden: false,
            readsAXTitle: false
        )
    }
}
