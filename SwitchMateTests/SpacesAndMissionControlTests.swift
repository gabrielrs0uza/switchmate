import AppKit
import Carbon.HIToolbox.Events
import Defaults
import Foundation
@testable import SwitchMate
import Testing

struct SpacesAndMissionControlTests {
    private final class InMemoryDefaults: UserDefaults {
        var storage: [String: Any] = [:]

        override func object(forKey defaultName: String) -> Any? {
            storage[defaultName]
        }

        override func bool(forKey defaultName: String) -> Bool {
            (storage[defaultName] as? Bool) ?? false
        }

        override func set(_ value: Any?, forKey defaultName: String) {
            storage[defaultName] = value
        }

        override func set(_ value: Bool, forKey defaultName: String) {
            storage[defaultName] = value
        }

        override func removeObject(forKey defaultName: String) {
            storage[defaultName] = nil
        }
    }

    private static func rawSpace(id: Int, type: Int) -> [String: Any] {
        ["ManagedSpaceID": NSNumber(value: id), "type": NSNumber(value: type)]
    }

    private static func rawDisplay(identifier: String, currentSpaceID: Int, spaces: [(id: Int, type: Int)]) -> [String: Any] {
        [
            "Display Identifier": identifier,
            "Current Space": ["ManagedSpaceID": NSNumber(value: currentSpaceID)],
            "Spaces": spaces.map { rawSpace(id: $0.id, type: $0.type) },
        ]
    }

    private static func mockWindow(id: CGWindowID, title: String, spaceID: Int?) -> WindowInfo {
        let app = NSRunningApplication.current
        let appAX = AXUIElementCreateApplication(app.processIdentifier)
        let provider = MockPreviewWindow(
            windowID: id,
            frame: CGRect(x: 0, y: 0, width: 600, height: 400),
            title: title,
            owningApplicationBundleIdentifier: app.bundleIdentifier,
            owningApplicationProcessID: app.processIdentifier,
            isOnScreen: true,
            windowLayer: 0
        )
        return WindowInfo(
            windowProvider: provider,
            app: app,
            image: nil,
            axElement: appAX,
            appAxElement: appAX,
            closeButton: nil,
            lastAccessedTime: Date(),
            spaceID: spaceID,
            isMinimized: false,
            isHidden: false,
            readsAXTitle: false
        )
    }

    // MARK: - Multi-Monitor vs. Multi-Desktop Topology

    @Test func twoMonitorsWithOneDesktopEachIsNeverMultiSpace() {
        let topology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "DISPLAY-A", currentSpaceID: 10, spaces: [(10, 0)]),
            Self.rawDisplay(identifier: "DISPLAY-B", currentSpaceID: 20, spaces: [(20, 0)]),
        ])

        #expect(!topology.hasAnyMultiSpaceDisplay)
        #expect(!topology.hasMultipleSpaces(currentMonitorOnly: false, targetDisplayIdentifiers: ["DISPLAY-A"]))
        #expect(!topology.hasMultipleSpaces(currentMonitorOnly: true, targetDisplayIdentifiers: ["DISPLAY-A"]))
        #expect(!topology.hasMultipleSpaces(currentMonitorOnly: true, targetDisplayIdentifiers: ["DISPLAY-B"]))

        // Zero badges in every mode — Monitor B is never mislabeled as Desktop 2.
        for mode in SpaceBadgeDisplayMode.allCases {
            #expect(topology.badge(forWindowSpaceIDs: [10], mode: mode) == nil)
            #expect(topology.badge(forWindowSpaceIDs: [20], mode: mode) == nil)
        }
    }

    @Test func singleMonitorWithTwoDesktopsIsMultiSpace() {
        let topology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "BUILT-IN", currentSpaceID: 5, spaces: [(5, 0), (828, 0)]),
        ])

        #expect(topology.hasAnyMultiSpaceDisplay)
        #expect(topology.hasMultipleSpaces(currentMonitorOnly: false, targetDisplayIdentifiers: ["BUILT-IN"]))
        #expect(topology.hasMultipleSpaces(currentMonitorOnly: true, targetDisplayIdentifiers: ["BUILT-IN"]))
    }

    @Test func twoMonitorsMixedTopologyRespectsActiveDisplayScope() {
        // Display 1 has 2 Desktops (5 active, 828 hidden); Display 2 has 1 Desktop (757 active).
        let topology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "37D8832A-BUILT-IN", currentSpaceID: 5, spaces: [(5, 0), (828, 0)]),
            Self.rawDisplay(identifier: "80871CFF-DELL", currentSpaceID: 757, spaces: [(757, 0)]),
        ])

        // All displays scope: at least one managed display has > 1 Space.
        #expect(topology.hasMultipleSpaces(currentMonitorOnly: false, targetDisplayIdentifiers: ["80871CFF-DELL"]))

        // Display with pointer scope: Display 1 = true, Display 2 = false (case-insensitive UUID match).
        #expect(topology.hasMultipleSpaces(currentMonitorOnly: true, targetDisplayIdentifiers: ["37d8832a-built-in"]))
        #expect(!topology.hasMultipleSpaces(currentMonitorOnly: true, targetDisplayIdentifiers: ["80871cff-dell"]))

        // In `otherDesktops`: active windows on both monitors stay clean; hidden Desktop 2 gets badge `2`.
        #expect(topology.badge(forWindowSpaceIDs: [5], mode: .otherDesktops) == nil)
        #expect(topology.badge(forWindowSpaceIDs: [757], mode: .otherDesktops) == nil)
        #expect(topology.badge(forWindowSpaceIDs: [828], mode: .otherDesktops) == .desktop(2, isCurrent: false))

        // In `allDesktops`: Display 1 gets Desktop 1 (current) & 2 (hidden); Display 2 (1 Desktop) stays clean!
        #expect(topology.badge(forWindowSpaceIDs: [5], mode: .allDesktops) == .desktop(1, isCurrent: true))
        #expect(topology.badge(forWindowSpaceIDs: [828], mode: .allDesktops) == .desktop(2, isCurrent: false))
        #expect(topology.badge(forWindowSpaceIDs: [757], mode: .allDesktops) == nil)
    }

    @Test func spanningMainDisplayMatchesCurrentMonitorScope() {
        // When `Displays have separate Spaces` is OFF, macOS returns a single "Main" entry.
        let topology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "Main", currentSpaceID: 1, spaces: [(1, 0), (2, 0)]),
        ])

        #expect(topology.hasMultipleSpaces(currentMonitorOnly: true, targetDisplayIdentifiers: ["ANY-PHYSICAL-UUID"]))
        #expect(topology.hasMultipleSpaces(currentMonitorOnly: false, targetDisplayIdentifiers: []))
    }

    // MARK: - Fullscreen Spaces (type == 4) & Sticky Windows

    @Test func fullscreenSpacesAreDetectedWithoutSkewingDesktopNumbers() {
        // Display has Desktop 1 (active), Full Screen (type == 4, hidden), Desktop 2 (hidden).
        let topology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "BUILT-IN", currentSpaceID: 10, spaces: [(10, 0), (99, 4), (20, 0)]),
        ])

        #expect(topology.hasAnyMultiSpaceDisplay)
        #expect(topology.spacesByID[10]?.kind == .desktop(number: 1))
        #expect(topology.spacesByID[99]?.kind == .fullscreen)
        #expect(topology.spacesByID[20]?.kind == .desktop(number: 2))

        // Off-screen Full Screen window gets `.fullscreen(isCurrent: false)` in both badge modes.
        #expect(topology.badge(forWindowSpaceIDs: [99], mode: .otherDesktops) == .fullscreen(isCurrent: false))
        #expect(topology.badge(forWindowSpaceIDs: [99], mode: .allDesktops) == .fullscreen(isCurrent: false))
        #expect(topology.badge(forWindowSpaceIDs: [99], mode: .off) == nil)

        // When the Full Screen Space itself is active:
        let activeFullscreenTopology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "BUILT-IN", currentSpaceID: 99, spaces: [(10, 0), (99, 4)]),
        ])
        #expect(activeFullscreenTopology.hasAnyMultiSpaceDisplay)
        #expect(activeFullscreenTopology.badge(forWindowSpaceIDs: [99], mode: .otherDesktops) == nil)
        #expect(activeFullscreenTopology.badge(forWindowSpaceIDs: [99], mode: .allDesktops) == .fullscreen(isCurrent: true))
        #expect(activeFullscreenTopology.badge(forWindowSpaceIDs: [10], mode: .otherDesktops) == .desktop(1, isCurrent: false))
    }

    @Test func stickyAllDesktopsWindowsAreNeverFalselyBadgedAsOtherDesktop() {
        let topology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "BUILT-IN", currentSpaceID: 5, spaces: [(5, 0), (828, 0)]),
            Self.rawDisplay(identifier: "DELL", currentSpaceID: 757, spaces: [(757, 0)]),
        ])

        // Sticky window belongs to both Desktop 1 (active) and Desktop 2 (hidden) on BUILT-IN.
        #expect(topology.isWindowOnActiveSpace(spaceIDs: [828, 5], fallbackSpaceID: 828, isMinimized: false, isHidden: false, isWindowlessApp: false))
        #expect(topology.badge(forWindowSpaceIDs: [828, 5], mode: .otherDesktops) == nil)
        #expect(topology.badge(forWindowSpaceIDs: [828, 5], mode: .allDesktops) == nil)

        // Window straddling two monitors (active Desktop 1 on BUILT-IN + active Desktop on DELL) is NOT sticky.
        #expect(topology.badge(forWindowSpaceIDs: [5, 757], mode: .otherDesktops) == nil)
        #expect(topology.badge(forWindowSpaceIDs: [5, 757], mode: .allDesktops) == .desktop(1, isCurrent: true))
    }

    @Test func batchLiveSpaceLookupResolvesStickyWindowsAndFallsBackPerWindow() {
        let topology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "BUILT-IN", currentSpaceID: 5, spaces: [(5, 0), (828, 0), (99, 4)]),
        ])

        var fallbackCalls: [CGWindowID] = []
        let resolved = WindowSpaces.spacesByWindowID(
            for: [101, 102, 103, 104, 0],
            topology: topology,
            windowsInSpace: { spaceID in
                switch spaceID {
                case 5: [101, 103]
                case 828: [102, 103] // 103 is sticky across Spaces 5 and 828
                case 99: []
                default: []
                }
            },
            spacesForWindow: { wid in
                fallbackCalls.append(wid)
                return wid == 104 ? [99] : []
            }
        )

        #expect(resolved[101] == [5])
        #expect(resolved[102] == [828])
        #expect(resolved[103] == [5, 828])
        #expect(resolved[104] == [99])
        #expect(resolved[0] == nil)
        #expect(fallbackCalls == [104], "Only windows missing from the fast per-Space batch should invoke per-window fallback")
    }

    // MARK: - SpaceBadgeDisplayMode & Legacy showSpaceNumber Migration

    @Test func spaceBadgeDisplayModeDefaultsAndMigrationPreserveLegacySettings() {
        #expect(Defaults.Keys.spaceBadgeDisplayMode.defaultValue == .otherDesktops)
        #expect(SpaceBadgeDisplayMode.resolved(storedModeRaw: nil, legacyShowSpaceNumber: nil) == .otherDesktops)
        #expect(SpaceBadgeDisplayMode.resolved(storedModeRaw: nil, legacyShowSpaceNumber: true) == .allDesktops)
        #expect(SpaceBadgeDisplayMode.resolved(storedModeRaw: nil, legacyShowSpaceNumber: false) == .off)
        #expect(SpaceBadgeDisplayMode.resolved(storedModeRaw: "otherDesktops", legacyShowSpaceNumber: false) == .otherDesktops)

        // Fresh install stays on smart default `.otherDesktops`.
        let fresh = InMemoryDefaults()
        InteractionModeMigration.migrateIfNeeded(defaults: fresh)
        #expect(fresh.storage[Defaults.Keys.spaceBadgeDisplayMode.name] == nil)

        // Existing user who explicitly enabled legacy `showSpaceNumber = true` migrates to `.allDesktops`.
        let legacyEnabled = InMemoryDefaults()
        legacyEnabled.set(true, forKey: Defaults.Keys.launched.name)
        legacyEnabled.set(true, forKey: Defaults.Keys.showSpaceNumber.name)
        InteractionModeMigration.migrateIfNeeded(defaults: legacyEnabled)
        #expect(legacyEnabled.storage[Defaults.Keys.spaceBadgeDisplayMode.name] as? String == SpaceBadgeDisplayMode.allDesktops.rawValue)

        // Existing user who explicitly disabled legacy `showSpaceNumber = false` migrates to `.off`.
        let legacyDisabled = InMemoryDefaults()
        legacyDisabled.set(true, forKey: Defaults.Keys.launched.name)
        legacyDisabled.set(false, forKey: Defaults.Keys.showSpaceNumber.name)
        InteractionModeMigration.migrateIfNeeded(defaults: legacyDisabled)
        #expect(legacyDisabled.storage[Defaults.Keys.spaceBadgeDisplayMode.name] as? String == SpaceBadgeDisplayMode.off.rawValue)

        // Existing user who never touched `showSpaceNumber` gets the new smart default `.otherDesktops`.
        let legacyUntouched = InMemoryDefaults()
        legacyUntouched.set(true, forKey: Defaults.Keys.launched.name)
        InteractionModeMigration.migrateIfNeeded(defaults: legacyUntouched)
        #expect(legacyUntouched.storage[Defaults.Keys.spaceBadgeDisplayMode.name] == nil)

        // Re-running migration never overwrites an explicitly chosen mode.
        legacyEnabled.set(SpaceBadgeDisplayMode.otherDesktops.rawValue, forKey: Defaults.Keys.spaceBadgeDisplayMode.name)
        InteractionModeMigration.migrateIfNeeded(defaults: legacyEnabled)
        #expect(legacyEnabled.storage[Defaults.Keys.spaceBadgeDisplayMode.name] as? String == SpaceBadgeDisplayMode.otherDesktops.rawValue)
    }

    // MARK: - 2nd 3-Finger Swipe Up Escalation (Detector & Router)

    private func threeFingers(x: CGFloat = 0.2, y: CGFloat) -> [SwipeTouch] {
        (0 ..< 3).map { SwipeTouch(id: $0, position: CGPoint(x: x + CGFloat($0) * 0.1, y: y)) }
    }

    @Test func openingSwipeUpNeverAccidentallyEscalatesToMissionControl() {
        var detector = TrackpadSwipeDetector()
        let config = TrackpadSwipeConfiguration(
            fingers: 3,
            horizontal: false,
            sensitivity: 1,
            opensSwitcher: true,
            dismissesSwitcher: true,
            escalatesToMissionControl: true
        )

        var time: TimeInterval = 0
        #expect(detector.handle(threeFingers(y: 0.2), at: time, phase: .closed, configuration: config) == [])
        time += 0.02
        #expect(detector.handle(threeFingers(y: 0.25), at: time, phase: .closed, configuration: config) == [.open])

        let session = UUID()
        detector.bindOpenedSession(session)

        // Continuing to push upward on the SAME opening contact (`ownsSession == true`) must NEVER escalate.
        for y in [0.35, 0.50, 0.65, 0.80] as [CGFloat] {
            time += 0.02
            #expect(detector.handle(threeFingers(y: y), at: time, phase: .open(session), configuration: config) == [])
        }
    }

    @Test func secondThreeFingerSwipeUpEscalatesWhenAlreadyOpen() {
        var detector = TrackpadSwipeDetector()
        let config = TrackpadSwipeConfiguration(
            fingers: 3,
            horizontal: false,
            sensitivity: 1,
            opensSwitcher: true,
            dismissesSwitcher: true,
            escalatesToMissionControl: true
        )

        var time: TimeInterval = 0
        // 1st swipe opens.
        _ = detector.handle(threeFingers(y: 0.3), at: time, phase: .closed, configuration: config)
        time += 0.02
        #expect(detector.handle(threeFingers(y: 0.36), at: time, phase: .closed, configuration: config) == [.open])
        let session = UUID()
        detector.bindOpenedSession(session)

        // User lifts fingers (switcher stays open).
        time += 0.02
        #expect(detector.handle([], at: time, phase: .open(session), configuration: config) == [.release])

        // 2nd fresh 3-finger contact (`!ownsSession`) swipes fast up -> escalates!
        time += 0.15
        #expect(detector.handle(threeFingers(y: 0.30), at: time, phase: .open(session), configuration: config) == [])
        time += 0.05
        #expect(detector.handle(threeFingers(y: 0.42), at: time, phase: .open(session), configuration: config) == [.escalateToMissionControl])
        #expect(detector.eventToken == session)

        // Further upward motion in the spent contact does not fire again.
        time += 0.03
        #expect(detector.handle(threeFingers(y: 0.60), at: time, phase: .open(session), configuration: config) == [])
    }

    @Test func escalationRespectsToggleSpeedAndRouterGuards() {
        var disabledDetector = TrackpadSwipeDetector()
        let disabledConfig = TrackpadSwipeConfiguration(
            fingers: 3,
            horizontal: false,
            sensitivity: 1,
            opensSwitcher: true,
            dismissesSwitcher: true,
            escalatesToMissionControl: false
        )
        let session = UUID()
        #expect(disabledDetector.handle(threeFingers(y: 0.30), at: 0.0, phase: .open(session), configuration: disabledConfig) == [])
        #expect(disabledDetector.handle(threeFingers(y: 0.45), at: 0.05, phase: .open(session), configuration: disabledConfig) == [])

        // Router accepts escalation for an already-open unowned session.
        var state = TrackpadSwipeRoutingState(
            isSwitcherEnabled: true,
            isSwipeOpenEnabled: true,
            isSwipeDismissEnabled: true,
            isSwipeEscalateEnabled: true,
            currentSession: session,
            ownedSession: nil
        )
        #expect(TrackpadSwipeRouter.route(.escalateToMissionControl, token: session, state: state)
            == TrackpadSwipeRoute(action: .openMissionControl, clearsOwnership: true))

        // Router blocks escalation if ownedSession still matches token (defense-in-depth).
        state.ownedSession = session
        #expect(TrackpadSwipeRouter.route(.escalateToMissionControl, token: session, state: state)
            == TrackpadSwipeRoute(action: .ignore))

        // Router blocks escalation when toggle is off or token is stale.
        state.ownedSession = nil
        state.isSwipeEscalateEnabled = false
        #expect(TrackpadSwipeRouter.route(.escalateToMissionControl, token: session, state: state)
            == TrackpadSwipeRoute(action: .ignore))
        state.isSwipeEscalateEnabled = true
        #expect(TrackpadSwipeRouter.route(.escalateToMissionControl, token: UUID(), state: state)
            == TrackpadSwipeRoute(action: .ignore))
    }

    // MARK: - Mission Control Launcher, Keyboard ⌘↑ & Floating Top Bar

    @Test @MainActor func missionControlLauncherDismissesSynchronouslyBeforeTrigger() {
        var events: [String] = []
        var scheduled: (@MainActor () -> Void)?

        MissionControlLauncher.open(
            dismissSwitcher: { events.append("dismiss") },
            leadDelay: MissionControlLauncher.dismissLeadDelay,
            schedule: { action in
                events.append("scheduled")
                scheduled = action
            },
            trigger: {
                events.append("trigger")
                return .coreDock
            }
        )

        #expect(events == ["dismiss", "scheduled"])
        scheduled?()
        #expect(events == ["dismiss", "scheduled", "trigger"])
    }

    @Test func missionControlLauncherPrefersCoreDockWithWorkspaceFallback() {
        var openedURL: URL?
        let primary = MissionControlLauncher.triggerSystemMissionControl(
            sendCoreDockNotification: { name in
                #expect(name == MissionControlLauncher.notificationName)
                return true
            },
            openWorkspaceApplication: { url in
                openedURL = url
                return true
            }
        )
        #expect(primary == .coreDock)
        #expect(openedURL == nil)

        let fallback = MissionControlLauncher.triggerSystemMissionControl(
            sendCoreDockNotification: { _ in false },
            openWorkspaceApplication: { url in
                openedURL = url
                return true
            }
        )
        #expect(fallback == .workspaceFallback)
        #expect(openedURL != nil)
    }

    @Test func commandUpMatchesMissionControlWithoutConflictingWithControlArrows() {
        #expect(KeybindHelper.isMissionControlShortcut(keyCode: Int64(kVK_UpArrow), flags: [.maskCommand]))
        // Still works while holding Option during an ⌥ Tab hold session.
        #expect(KeybindHelper.isMissionControlShortcut(keyCode: Int64(kVK_UpArrow), flags: [.maskCommand, .maskAlternate]))
        // Plain Up, Control+Up (system Spaces), Shift+Cmd+Up, and Cmd+Down do not trigger it.
        #expect(!KeybindHelper.isMissionControlShortcut(keyCode: Int64(kVK_UpArrow), flags: []))
        #expect(!KeybindHelper.isMissionControlShortcut(keyCode: Int64(kVK_UpArrow), flags: [.maskControl]))
        #expect(!KeybindHelper.isMissionControlShortcut(keyCode: Int64(kVK_UpArrow), flags: [.maskCommand, .maskControl]))
        #expect(!KeybindHelper.isMissionControlShortcut(keyCode: Int64(kVK_UpArrow), flags: [.maskCommand, .maskShift]))
        #expect(!KeybindHelper.isMissionControlShortcut(keyCode: Int64(kVK_DownArrow), flags: [.maskCommand]))
    }

    @Test func topBarVisibilityRespectsSearchModeSessionPersistenceAndMultiSpaceGate() {
        // Hold-and-release with `whenStayingOpen`: top bar stays completely hidden (Pacote A preserved).
        let holdHidden = SwitcherTopBarConfiguration.resolve(
            persistence: .holdToSwitch,
            searchDisplayMode: .whenStayingOpen,
            showsSpaceFilter: true,
            showMissionControlButton: true,
            triggerKeyLabel: "/"
        )
        #expect(!holdHidden.hasVisibleContent)

        // Stay-open with single Desktop: Search + Mission Control button shown, Space filter HIDDEN.
        let stayOpenSingleDesktop = SwitcherTopBarConfiguration.resolve(
            persistence: .stayOpen,
            searchDisplayMode: .whenStayingOpen,
            showsSpaceFilter: false,
            showMissionControlButton: true,
            triggerKeyLabel: "/"
        )
        #expect(stayOpenSingleDesktop.showsSearchField)
        #expect(!stayOpenSingleDesktop.showsSpaceFilter)
        #expect(stayOpenSingleDesktop.showsMissionControlButton)

        // Stay-open with multiple Desktops: Space filter + Search + Mission Control button all shown.
        let stayOpenMultiDesktop = SwitcherTopBarConfiguration.resolve(
            persistence: .stayOpen,
            searchDisplayMode: .whenStayingOpen,
            showsSpaceFilter: true,
            showMissionControlButton: true,
            triggerKeyLabel: "/"
        )
        #expect(stayOpenMultiDesktop.showsSearchField)
        #expect(stayOpenMultiDesktop.showsSpaceFilter)
        #expect(stayOpenMultiDesktop.showsMissionControlButton)

        // Stay-open with Search == Off: Mission Control button still accessible cleanly!
        let searchOffStayOpen = SwitcherTopBarConfiguration.resolve(
            persistence: .stayOpen,
            searchDisplayMode: .off,
            showsSpaceFilter: false,
            showMissionControlButton: true,
            triggerKeyLabel: "/"
        )
        #expect(!searchOffStayOpen.showsSearchField)
        #expect(searchOffStayOpen.showsMissionControlButton)
        #expect(searchOffStayOpen.hasVisibleContent)

        // Stay-open with Search == Off, Mission Control button == Off, single Desktop -> hidden.
        let allOff = SwitcherTopBarConfiguration.resolve(
            persistence: .stayOpen,
            searchDisplayMode: .off,
            showsSpaceFilter: false,
            showMissionControlButton: false,
            triggerKeyLabel: "/"
        )
        #expect(!allOff.hasVisibleContent)
    }

    // MARK: - Empty-Desktop Graceful Open & Live Space Filter

    @Test func emptyDesktopPolicyOpensInStayOpenWhenCurrentSpaceHasZeroWindows() {
        // Empty Desktop while Current Space Only is active -> opens cleanly in `.stayOpen`.
        let emptyCurrentSpace = SwitcherEmptyDesktopDecision.resolve(
            visibleWindowCount: 0,
            totalWindowCount: 3,
            isCurrentSpaceFilterActive: true,
            requestedPersistence: .holdToSwitch
        )
        #expect(emptyCurrentSpace.shouldOpen)
        #expect(emptyCurrentSpace.effectivePersistence == .stayOpen)
        #expect(emptyCurrentSpace.isEmptyDesktopPresentation)

        // Even with zero windows across the entire Mac, Current Space Only still allows opening to search/launch.
        let totallyEmptyCurrentSpace = SwitcherEmptyDesktopDecision.resolve(
            visibleWindowCount: 0,
            totalWindowCount: 0,
            isCurrentSpaceFilterActive: true,
            requestedPersistence: .holdToSwitch
        )
        #expect(totallyEmptyCurrentSpace.shouldOpen)
        #expect(totallyEmptyCurrentSpace.effectivePersistence == .stayOpen)

        // Normal non-empty open preserves requested persistence.
        let normal = SwitcherEmptyDesktopDecision.resolve(
            visibleWindowCount: 2,
            totalWindowCount: 2,
            isCurrentSpaceFilterActive: true,
            requestedPersistence: .holdToSwitch
        )
        #expect(normal.shouldOpen)
        #expect(normal.effectivePersistence == .holdToSwitch)
        #expect(!normal.isEmptyDesktopPresentation)

        // All Spaces with 0 windows anywhere does not open.
        let emptyAllSpaces = SwitcherEmptyDesktopDecision.resolve(
            visibleWindowCount: 0,
            totalWindowCount: 0,
            isCurrentSpaceFilterActive: false,
            requestedPersistence: .stayOpen
        )
        #expect(!emptyAllSpaces.shouldOpen)
    }

    @Test @MainActor func previewStateCoordinatorTogglesSpacesLiveAndHandlesEmptyDesktop() throws {
        let screen = try #require(NSScreen.main ?? NSScreen.screens.first)
        let topology = SpaceTopologySnapshot.fromRawDisplays([
            Self.rawDisplay(identifier: "BUILT-IN", currentSpaceID: 20, spaces: [(10, 0), (20, 0)]),
            Self.rawDisplay(identifier: "DELL", currentSpaceID: 30, spaces: [(30, 0)]),
        ])
        let w1 = Self.mockWindow(id: 501, title: "Hidden Doc", spaceID: 10)
        let w2 = Self.mockWindow(id: 502, title: "Hidden Notes", spaceID: 10)

        let coordinator = PreviewStateCoordinator()
        coordinator.spaceTopologyProvider = { topology }
        coordinator.liveWindowSpacesProvider = { _, _ in [501: [10], 502: [10]] }
        coordinator.spaceBadgeModeProvider = { .otherDesktops }
        coordinator.installedAppIndex = InstalledAppIndex(apps: [
            IndexedApp(name: "Safari", alternateNames: [], bundleIdentifier: "com.apple.Safari", url: URL(fileURLWithPath: "/Applications/Safari.app")),
        ])
        coordinator.isAppLaunchingEnabled = { true }

        var frameRefreshCount = 0
        coordinator.onFrameRefreshNeeded = { frameRefreshCount += 1 }

        // Open on empty Desktop 2 (active space 20) with Current Space filter active.
        coordinator.initializeForWindowSwitcher(
            with: [w1, w2],
            bestGuessMonitor: screen,
            initialSpaceFilter: .currentSpace,
            currentMonitorOnly: true,
            explicitDisplayIdentifiers: ["BUILT-IN"]
        )
        coordinator.setShowing(true)

        #expect(coordinator.scopedHasMultipleSpaces)
        #expect(coordinator.filteredWindowIndices().isEmpty)
        #expect(coordinator.hasWindowsOnOtherSpaces)
        #expect(coordinator.currIndex == -1)

        // Typing a search query on the empty Desktop surfaces launchable apps immediately!
        coordinator.searchQuery = "saf"
        #expect(coordinator.launchableApps.map(\.name) == ["Safari"])
        #expect(coordinator.filteredWindowIndices() == [2])

        // Clearing search returns to empty Desktop; clicking "Show All Desktops" expands live!
        coordinator.searchQuery = ""
        let refreshesBefore = frameRefreshCount
        coordinator.setSpaceFilter(.allSpaces)
        #expect(coordinator.filteredWindowIndices() == [0, 1])
        #expect(coordinator.currIndex == 0)
        #expect(frameRefreshCount > refreshesBefore)
        #expect(coordinator.spaceBadge(for: w1) == .desktop(1, isCurrent: false))

        // Scoping to DELL (1 Desktop) hides both Space filter and Desktop badges!
        coordinator.refreshSpaceTopology(
            for: [w1, w2],
            currentMonitorOnly: true,
            explicitDisplayIdentifiers: ["DELL"]
        )
        #expect(!coordinator.scopedHasMultipleSpaces)
        #expect(coordinator.spaceBadge(for: w1) == nil)
    }

    // MARK: - CLI & Settings Search Catalog Sync

    @Test func cliRegistrySupportsSpaceBadgesMissionControlButtonAndSwipeEscalation() throws {
        let defaults = InMemoryDefaults()
        let registry = SwitchMateCLIRegistry(defaults: defaults)

        #expect(try registry.get(key: "showMissionControlButton")["currentValue"] as? Bool == true)
        #expect(try registry.get(key: "trackpadSwipeUpAgainForMissionControl")["currentValue"] as? Bool == true)
        #expect(try registry.get(key: "spaceBadgeDisplayMode")["currentValue"] as? String == "otherDesktops")

        _ = try registry.set(key: "spaceBadgeDisplayMode", rawValue: "off")
        #expect(defaults.storage["showSpaceNumber"] as? Bool == false)
        #expect(try registry.get(key: "spaceBadgeDisplayMode")["currentValue"] as? String == "off")

        _ = try registry.set(key: "spaceBadgeDisplayMode", rawValue: "allDesktops")
        #expect(defaults.storage["showSpaceNumber"] as? Bool == true)
        #expect(try registry.get(key: "spaceBadgeDisplayMode")["currentValue"] as? String == "allDesktops")

        _ = try registry.reset(key: "spaceBadgeDisplayMode")
        #expect(try registry.get(key: "spaceBadgeDisplayMode")["currentValue"] as? String == "otherDesktops")
        #expect(defaults.storage["showSpaceNumber"] == nil)

        // Legacy stored `showSpaceNumber` without `spaceBadgeDisplayMode` is honored by CLI reads.
        defaults.set(true, forKey: "showSpaceNumber")
        #expect(try registry.get(key: "spaceBadgeDisplayMode")["currentValue"] as? String == "allDesktops")
    }

    @Test func settingsSearchCatalogReflectsPromotedDesktopBadgesAndMissionControlSettings() {
        let byID = Dictionary(uniqueKeysWithValues: SettingsSearchCatalog.items.map { ($0.id, $0) })

        let badges = byID["appearance.spaceNumber"]
        #expect(badges?.tab == SettingsTab.switcher.rawValue)
        #expect(badges?.section == String(localized: "Show Windows From"))
        #expect(badges?.isAdvanced == false)

        let mcButton = byID["windowSwitcher.showMissionControlButton"]
        #expect(mcButton?.tab == SettingsTab.switcher.rawValue)
        #expect(mcButton?.section == String(localized: "Search & App Launcher"))
        #expect(mcButton?.isAdvanced == false)

        let swipeUp = byID["gestures.trackpadSwipeUpForMissionControl"]
        #expect(swipeUp?.tab == SettingsTab.trackpad.rawValue)
        #expect(swipeUp?.section == String(localized: "Trackpad Gestures"))
        #expect(swipeUp?.isAdvanced == false)
    }

    // MARK: - Spotlight-Grade Top Bar Geometry & Appearance

    @Test func topBarUsesFullCapsuleGeometryAndPanelBreathingRoom() {
        #expect(SearchWindow.pillCornerRadius == SearchWindow.topBarHeight / 2)
        #expect(SearchWindow.missionControlButtonSize == SearchWindow.topBarHeight)
        #expect(SearchWindow.panelInset > 0)
        #expect(SearchWindow.panelHeight == SearchWindow.topBarHeight + SearchWindow.panelInset * 2)
    }

    @Test func topBarAppearanceMappingHonorsAppAppearanceMode() {
        #expect(SearchWindow.nsAppearance(for: .system) == nil)
        #expect(SearchWindow.nsAppearance(for: .light)?.name == .aqua)
        #expect(SearchWindow.nsAppearance(for: .dark)?.name == .darkAqua)
    }

    @Test func topBarPlaceholderUsesHighContrastInkInLightAndDarkModes() throws {
        let light = SearchWindow.styledPlaceholder("Search windows or apps…", isDark: false)
        let dark = SearchWindow.styledPlaceholder("Search windows or apps…", isDark: true)

        #expect(light.string == "Search windows or apps…")
        #expect(dark.string == "Search windows or apps…")

        let lightColor = try #require(light.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
        let darkColor = try #require(dark.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)

        let lightRGB = try #require(lightColor.usingColorSpace(.sRGB))
        let darkRGB = try #require(darkColor.usingColorSpace(.sRGB))

        #expect(abs(lightRGB.alphaComponent - 0.58) < 0.02)
        #expect(abs(darkRGB.alphaComponent - 0.68) < 0.02)
        #expect(lightRGB.redComponent < 0.25)
        #expect(darkRGB.redComponent > 0.75)
    }

    // MARK: - Mission Control Overlay Detection & Cache Guards

    private static func makeTestImage(width: Int, height: Int) -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        )!
        context.setFillColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    @Test func missionControlClassifierReturnsFalseForNormalDesktopAndDockWindows() {
        let screens = [CGSize(width: 1512, height: 982), CGSize(width: 2560, height: 1440)]
        let normalDesktopWindows: [MissionControlWindowDescriptor] = [
            // Normal Dock bar (full-screen width/height at layer 20 with nil name on macOS 27.2)
            MissionControlWindowDescriptor(ownerName: "Dock", layer: 20, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)),
            // WindowManager wallpaper & small edge handle
            MissionControlWindowDescriptor(ownerName: "WindowManager", windowName: "Wallpaper", layer: -2_147_483_624, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)),
            MissionControlWindowDescriptor(ownerName: "WindowManager", layer: 0, bounds: CGRect(x: 750, y: 214, width: 12, height: 52)),
            MissionControlWindowDescriptor(ownerName: "WindowManager", layer: 16, bounds: CGRect(x: 601, y: -1410, width: 160, height: 88)),
            // Window Server menubar & normal app windows
            MissionControlWindowDescriptor(ownerName: "Window Server", windowName: "Menubar", layer: 24, bounds: CGRect(x: 0, y: 0, width: 1512, height: 33)),
            MissionControlWindowDescriptor(ownerName: "Slack", layer: 0, bounds: CGRect(x: 0, y: 33, width: 1200, height: 800)),
            MissionControlWindowDescriptor(ownerName: "Safari", layer: 0, bounds: CGRect(x: 100, y: 100, width: 1400, height: 900)),
            // Zero-alpha WindowManager overlay must be ignored
            MissionControlWindowDescriptor(ownerName: "WindowManager", layer: 19, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982), alpha: 0.0),
        ]

        #expect(!MissionControlState.isMissionControlActive(windows: normalDesktopWindows, screenSizes: screens))
    }

    @Test func missionControlClassifierDetectsWindowManagerAndLegacyDockOverlays() {
        let screens = [CGSize(width: 1512, height: 982), CGSize(width: 2560, height: 1440)]

        // macOS 15-27 WindowManager full-display Exposé overlay (layer 19)
        let windowManagerOverlay = [
            MissionControlWindowDescriptor(ownerName: "WindowManager", layer: 19, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)),
        ]
        #expect(MissionControlState.isMissionControlActive(windows: windowManagerOverlay, screenSizes: screens))

        // macOS 15-27 WindowManager Spaces Bar strip (layer 14)
        let spacesBarStrip = [
            MissionControlWindowDescriptor(ownerName: "WindowManager", layer: 14, bounds: CGRect(x: 0, y: 0, width: 1512, height: 128)),
        ]
        #expect(MissionControlState.isMissionControlActive(windows: spacesBarStrip, screenSizes: screens))

        // macOS 13-14 legacy Dock Exposé overlay (layer 18)
        let legacyDockOverlay = [
            MissionControlWindowDescriptor(ownerName: "Dock", layer: 18, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)),
        ]
        #expect(MissionControlState.isMissionControlActive(windows: legacyDockOverlay, screenSizes: screens))

        // Explicit Mission Control titled window owned by Dock
        let namedOverlay = [
            MissionControlWindowDescriptor(ownerName: "Dock", windowName: "Mission Control", layer: 20, bounds: CGRect(x: 0, y: 0, width: 1512, height: 982)),
        ]
        #expect(MissionControlState.isMissionControlActive(windows: namedOverlay, screenSizes: screens))
    }

    @Test func missionControlLaunchGraceWindowExpiresPromptly() {
        let triggerDate = Date(timeIntervalSince1970: 1000)
        MissionControlState.recordLaunchTriggered(at: triggerDate)
        defer { MissionControlState.clearLaunchGrace() }

        #expect(MissionControlState.isWithinLaunchGrace(now: triggerDate.addingTimeInterval(0.1)))
        #expect(!MissionControlState.isWithinLaunchGrace(now: triggerDate.addingTimeInterval(MissionControlState.launchGraceInterval + 0.05)))
    }

    @Test func missionControlCacheGuardPreservesExistingValidThumbnail() {
        let validImage = Self.makeTestImage(width: 800, height: 600)
        let shrunkenFrame = Self.makeTestImage(width: 800, height: 600)
        let tinyFrame = Self.makeTestImage(width: 4, height: 4)
        let originalCapturedTime = Date(timeIntervalSince1970: 2000)
        let incomingCapturedTime = Date(timeIntervalSince1970: 2010)

        var existing = Self.mockWindow(id: 701, title: "Slack", spaceID: 10)
        existing.image = validImage
        existing.imageCapturedTime = originalCapturedTime
        existing.needsImageRefresh = false

        var incoming = Self.mockWindow(id: 701, title: "Slack", spaceID: 10)
        incoming.image = shrunkenFrame
        incoming.imageCapturedTime = incomingCapturedTime
        incoming.needsImageRefresh = false

        // While Mission Control is active, existing valid image and timestamp MUST stay untouched.
        let guarded = WindowUtil.mergeCachedWindow(
            existing: existing,
            incoming: incoming,
            isMissionControlActive: true
        )
        #expect(guarded.image === validImage)
        #expect(guarded.imageCapturedTime == originalCapturedTime)
        #expect(guarded.needsImageRefresh == true)

        // With no existing image while Mission Control is active, incoming frame is dropped.
        var emptyExisting = existing
        emptyExisting.image = nil
        let dropped = WindowUtil.mergeCachedWindow(
            existing: emptyExisting,
            incoming: incoming,
            isMissionControlActive: true
        )
        #expect(dropped.image == nil)
        #expect(dropped.needsImageRefresh == true)

        // Once Mission Control is inactive, a valid capture replaces the old image and clears dirty.
        let updated = WindowUtil.mergeCachedWindow(
            existing: guarded,
            incoming: incoming,
            isMissionControlActive: false
        )
        #expect(updated.image === shrunkenFrame)
        #expect(updated.imageCapturedTime == incomingCapturedTime)
        #expect(updated.needsImageRefresh == false)

        // Tiny degenerate image when Mission Control is inactive still preserves existing image.
        var tinyIncoming = incoming
        tinyIncoming.image = tinyFrame
        let keptExisting = WindowUtil.mergeCachedWindow(
            existing: updated,
            incoming: tinyIncoming,
            isMissionControlActive: false
        )
        #expect(keptExisting.image === shrunkenFrame)
    }

    @Test func markingSkippedWindowDirtyKeepsGoodImageAndLeavesSiblingsClean() {
        let cache = SpaceWindowCacheManager()
        let skippedImage = Self.makeTestImage(width: 640, height: 400)
        let siblingImage = Self.makeTestImage(width: 640, height: 400)

        var skippedWindow = Self.mockWindow(id: 801, title: "Notes", spaceID: 5)
        skippedWindow.image = skippedImage
        skippedWindow.needsImageRefresh = false

        var siblingWindow = Self.mockWindow(id: 802, title: "Safari", spaceID: 5)
        siblingWindow.image = siblingImage
        siblingWindow.needsImageRefresh = false

        let pid = skippedWindow.app.processIdentifier
        cache.writeCache(pid: pid, windowSet: [skippedWindow, siblingWindow])
        cache.markImagesNeedingRefresh(pid: pid, windowID: 801)

        let stored = cache.readCache(pid: pid)
        let storedSkipped = stored.first(where: { $0.id == 801 })
        let storedSibling = stored.first(where: { $0.id == 802 })

        #expect(storedSkipped?.image === skippedImage, "Marking a skipped window dirty must never blank out its cached thumbnail")
        #expect(storedSkipped?.needsImageRefresh == true)
        #expect(storedSibling?.image === siblingImage)
        #expect(storedSibling?.needsImageRefresh == false, "Unrelated cached windows must stay clean so they are not recaptured in bursts")

        // Once Mission Control exits, only the skipped window requires recapture; the fresh sibling stays cached.
        let freshIDs = WindowUtil.freshCachedWindowIDs(for: pid, from: stored)
        #expect(!freshIDs.contains(801))
        #expect(freshIDs.contains(802))
    }

    @Test func thumbnailCachePolicyHonorsCacheLifespanAndMissionControlSkipFlag() {
        // Fresh and clean anywhere within the 30s lifespan -> reuse cached (no aggressive 2s recapture bursts!).
        #expect(ThumbnailCachePolicy.evaluate(
            hasCachedImage: true,
            imageAge: 1.2,
            isDirty: false,
            hardCacheLifespan: 30
        ) == .useCached)

        #expect(ThumbnailCachePolicy.evaluate(
            hasCachedImage: true,
            imageAge: 4.5,
            isDirty: false,
            hardCacheLifespan: 30
        ) == .useCached)

        #expect(ThumbnailCachePolicy.evaluate(
            hasCachedImage: true,
            imageAge: 29.0,
            isDirty: false,
            hardCacheLifespan: 30
        ) == .useCached)

        // Window whose capture was skipped during Mission Control -> recapture once after Mission Control exits.
        #expect(ThumbnailCachePolicy.evaluate(
            hasCachedImage: true,
            imageAge: 0.3,
            isDirty: true,
            hardCacheLifespan: 30
        ) == .captureRequired)

        // Past hard cache lifespan (Settings -> Keep captured images for) -> capture required.
        #expect(ThumbnailCachePolicy.evaluate(
            hasCachedImage: true,
            imageAge: 35.0,
            isDirty: false,
            hardCacheLifespan: 30
        ) == .captureRequired)

        // Hard lifespan == 0 -> always capture required.
        #expect(ThumbnailCachePolicy.evaluate(
            hasCachedImage: true,
            imageAge: 0.1,
            isDirty: false,
            hardCacheLifespan: 0
        ) == .captureRequired)

        // Missing cached image -> capture required.
        #expect(ThumbnailCachePolicy.evaluate(
            hasCachedImage: false,
            imageAge: 0.1,
            isDirty: false,
            hardCacheLifespan: 30
        ) == .captureRequired)

        // forceRefresh overrides fresh cache.
        #expect(ThumbnailCachePolicy.evaluate(
            hasCachedImage: true,
            imageAge: 0.1,
            isDirty: false,
            hardCacheLifespan: 30,
            forceRefresh: true
        ) == .captureRequired)
    }

    @Test func thumbnailSizePresetsUseSmoothBalancedProgression() {
        #expect(AppearanceSettingsView.ThumbnailSize.small.width == 240)
        #expect(AppearanceSettingsView.ThumbnailSize.medium.width == 300)
        #expect(AppearanceSettingsView.ThumbnailSize.large.width == 360)
        #expect(AppearanceSettingsView.ThumbnailSize.extraLarge.width == 420)
        #expect(AppearanceSettingsView.ThumbnailSize.custom.width == nil)
        #expect(AppearanceSettingsView.ThumbnailSize.medium.width == Defaults.Keys.previewWidth.defaultValue)
    }
}
