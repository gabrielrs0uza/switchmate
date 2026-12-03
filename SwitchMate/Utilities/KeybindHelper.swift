import AppKit
import Carbon
import Carbon.HIToolbox.Events
import Defaults

private class KeybindHelperUserInfo {
    let instance: KeybindHelper
    init(instance: KeybindHelper) {
        self.instance = instance
    }
}

struct UserKeyBind: Codable, Equatable, Defaults.Serializable {
    var keyCode: UInt16
    var modifierFlags: Int
}

struct AlternateKeybind: Codable, Defaults.Serializable, Identifiable, Equatable {
    var id = UUID()
    var keyCode: UInt16 = 0
    var modifierFlags: Int = 0
    var mode: SwitcherInvocationMode = .activeAppOnly

    func resolved(primaryModifierFlags: Int) -> UserKeyBind? {
        guard keyCode != 0 else { return nil }
        return UserKeyBind(keyCode: keyCode, modifierFlags: modifierFlags == 0 ? primaryModifierFlags : modifierFlags)
    }

    static var first: AlternateKeybind {
        get {
            AlternateKeybind(
                keyCode: Defaults[.alternateKeybindKey],
                modifierFlags: Defaults[.alternateKeybindModifierFlags],
                mode: Defaults[.alternateKeybindMode]
            )
        }
        set {
            Defaults[.alternateKeybindKey] = newValue.keyCode
            Defaults[.alternateKeybindModifierFlags] = newValue.modifierFlags
            Defaults[.alternateKeybindMode] = newValue.mode
        }
    }

    static var all: [AlternateKeybind] {
        [first] + Defaults[.additionalAlternateKeybinds]
    }
}

enum ShortcutModifier: CaseIterable, Identifiable {
    case control
    case option
    case command

    var id: Self { self }

    var mask: Int {
        switch self {
        case .control: Defaults[.Int64maskControl]
        case .option: Defaults[.Int64maskAlternate]
        case .command: Defaults[.Int64maskCommand]
        }
    }

    var symbol: String {
        switch self {
        case .control: "⌃"
        case .option: "⌥"
        case .command: "⌘"
        }
    }

    var localizedName: String {
        switch self {
        case .control: String(localized: "Control")
        case .option: String(localized: "Option")
        case .command: String(localized: "Command")
        }
    }

    private var eventFlag: CGEventFlags {
        switch self {
        case .control: .maskControl
        case .option: .maskAlternate
        case .command: .maskCommand
        }
    }

    func isContained(in modifierFlags: Int) -> Bool {
        modifierFlags & Int(eventFlag.rawValue) != 0
    }

    static func contained(in modifierFlags: Int) -> [ShortcutModifier] {
        allCases.filter { $0.isContained(in: modifierFlags) }
    }

    static func modifierFlags(for modifiers: [ShortcutModifier]) -> Int {
        modifiers.reduce(0) { $0 | $1.mask }
    }
}

/// Runs switcher sessions. A session starts when it is claimed (keyboard, trackpad or script),
/// and ends when a window is selected or the session is cancelled. `currentSessionId` changes at
/// both ends, which is what invalidates in-flight discovery, rendering and stale gesture events.
private class WindowSwitchingCoordinator {
    private var isProcessingSwitcher = false
    private var uiRenderingTask: Task<Void, Never>?
    private var windowRefreshTask: Task<Void, Never>?
    private var openingTask: Task<Void, Never>?
    private var currentSessionId = UUID()
    /// Set while a claimed session is still discovering its windows.
    private var openingSessionId: UUID?
    /// When true, initialization should complete but immediately select the window instead of showing UI
    private var shouldSelectImmediately = false
    /// Whether the active or opening session closes on release or stays open until picked/dismissed.
    private(set) var sessionPersistence: SwitcherSessionPersistence = .holdToSwitch
    /// Set when the user presses `/` before the delayed panel render has presented.
    private var shouldFocusSearchOnRender = false

    private static var lastUpdateAllWindowsTime: Date?
    private static let updateAllWindowsThrottleInterval: TimeInterval = 5.0

    @MainActor
    func handleWindowSwitching(
        previewCoordinator: SharedPreviewWindowCoordinator,
        isModifierPressed: Bool,
        isShiftPressed: Bool,
        mode: SwitcherInvocationMode = .allWindows,
        persistence: SwitcherSessionPersistence = .holdToSwitch
    ) async {
        guard !isProcessingSwitcher else { return }
        isProcessingSwitcher = true
        defer { isProcessingSwitcher = false }

        let coordinator = previewCoordinator.windowSwitcherCoordinator

        if coordinator.isKeybindSessionActive {
            step(backward: isShiftPressed, previewCoordinator: previewCoordinator)
        } else if isModifierPressed, let sessionId = claimSession(previewCoordinator: previewCoordinator, persistence: persistence) {
            await initializeWindowSwitching(
                previewCoordinator: previewCoordinator,
                mode: mode,
                sessionId: sessionId
            )
        }
    }

    /// Moves the selection one step in an active session.
    @MainActor
    func step(backward: Bool, previewCoordinator: SharedPreviewWindowCoordinator) {
        let coordinator = previewCoordinator.windowSwitcherCoordinator
        guard coordinator.isKeybindSessionActive else { return }

        coordinator.hasMovedSinceOpen = false
        coordinator.initialHoverLocation = nil

        if backward {
            coordinator.cycleBackward()
        } else {
            coordinator.cycleForward()
        }
    }

    /// Starts a session without waiting for it to appear. Returns its token, or nil if a session
    /// is already running.
    @MainActor
    func openSession(
        previewCoordinator: SharedPreviewWindowCoordinator,
        mode: SwitcherInvocationMode = .allWindows,
        persistence: SwitcherSessionPersistence = .stayOpen,
        preferSecondWindow: Bool = Defaults[.useClassicWindowOrdering]
    ) -> UUID? {
        guard let sessionId = claimSession(previewCoordinator: previewCoordinator, persistence: persistence) else { return nil }
        openingTask = Task { @MainActor [weak self] in
            await self?.initializeWindowSwitching(
                previewCoordinator: previewCoordinator,
                mode: mode,
                sessionId: sessionId,
                preferSecondWindow: preferSecondWindow
            )
        }
        return sessionId
    }

    /// Upgrades the active (or still-opening) session from `.holdToSwitch` to `.stayOpen`.
    @MainActor
    func latchToStayOpen(
        previewCoordinator: SharedPreviewWindowCoordinator,
        requestSearchFocus: Bool = false
    ) {
        sessionPersistence = .stayOpen
        if requestSearchFocus {
            shouldFocusSearchOnRender = true
        }
        previewCoordinator.setSessionPersistence(.stayOpen)
    }

    /// Whether `token` names the session that is currently opening or open.
    @MainActor
    func isCurrentSession(_ token: UUID, previewCoordinator: SharedPreviewWindowCoordinator) -> Bool {
        sessionPhase(previewCoordinator: previewCoordinator).token == token
    }

    @MainActor
    func sessionPhase(previewCoordinator: SharedPreviewWindowCoordinator) -> TrackpadSwipeSessionPhase {
        if previewCoordinator.isSwitcherPresented {
            return .open(currentSessionId)
        }
        if openingSessionId == currentSessionId || previewCoordinator.windowSwitcherCoordinator.isKeybindSessionActive {
            return .opening(currentSessionId)
        }
        return .closed
    }

    /// Marks a new session as opening before any window discovery, so a second opener, a release
    /// or a dismissal arriving in the meantime sees it.
    @MainActor
    private func claimSession(
        previewCoordinator: SharedPreviewWindowCoordinator,
        persistence: SwitcherSessionPersistence
    ) -> UUID? {
        guard sessionPhase(previewCoordinator: previewCoordinator) == .closed else { return nil }

        // Reset the immediate-select flag at start of initialization
        shouldSelectImmediately = false
        sessionPersistence = persistence
        shouldFocusSearchOnRender = false
        windowRefreshTask?.cancel()
        uiRenderingTask?.cancel()

        currentSessionId = UUID()
        openingSessionId = currentSessionId
        return currentSessionId
    }

    @MainActor
    private func initializeWindowSwitching(
        previewCoordinator: SharedPreviewWindowCoordinator,
        mode: SwitcherInvocationMode,
        sessionId: UUID,
        preferSecondWindow: Bool = Defaults[.useClassicWindowOrdering]
    ) async {
        defer {
            if openingSessionId == sessionId { openingSessionId = nil }
        }

        let targetScreen = getTargetScreenForSwitcher()
        let currentMouseLocation = ScreenCoordinates.getMousePosition()
        let filterBySpace = isCurrentSpaceMode(mode)
        let targetDisplayOnly = mode == .allWindows && Defaults[.showWindowsFromCurrentMonitorOnlyInSwitcher]

        var windows = buildSwitcherWindows(mode: mode)
        if windows.isEmpty {
            // Empty cache: discover in the background and open as soon as the first windows land.
            startBackgroundRefresh(
                previewCoordinator: previewCoordinator,
                mode: mode,
                targetScreen: targetScreen,
                sessionId: sessionId,
                priority: .userInitiated
            )
            let deadline = Date().addingTimeInterval(1.5)
            while windows.isEmpty, Date() < deadline {
                try? await Task.sleep(nanoseconds: 30_000_000)
                guard sessionId == currentSessionId else { return }
                windows = buildSwitcherWindows(mode: mode)
            }
        }
        // The session may have been released, cancelled or dismissed while discovery ran.
        guard sessionId == currentSessionId else { return }

        let coordinator = previewCoordinator.windowSwitcherCoordinator
        coordinator.listsWindowlessApps = !isActiveAppMode(mode) && Defaults[.showWindowlessAppsInSwitcher]
        coordinator.initializeForWindowSwitcher(
            with: windows,
            bestGuessMonitor: targetScreen,
            initialSpaceFilter: filterBySpace ? .currentSpace : .allSpaces,
            currentMonitorOnly: targetDisplayOnly,
            preferSecondWindow: preferSecondWindow
        )

        let emptyDecision = SwitcherEmptyDesktopDecision.resolve(
            visibleWindowCount: coordinator.filteredWindowIndices().count,
            totalWindowCount: windows.count,
            isCurrentSpaceFilterActive: filterBySpace,
            requestedPersistence: sessionPersistence
        )
        guard emptyDecision.shouldOpen else { return }

        if emptyDecision.effectivePersistence == .stayOpen {
            sessionPersistence = .stayOpen
            previewCoordinator.setSessionPersistence(.stayOpen)
            if emptyDecision.isEmptyDesktopPresentation {
                // On an empty Desktop there is no window to immediately switch to on release.
                shouldSelectImmediately = false
            }
        }
        coordinator.allowsEmptyPresentation = emptyDecision.isEmptyDesktopPresentation
        coordinator.activateKeybindSession()

        // If modifier was released during initialization, immediately select and exit
        if shouldSelectImmediately {
            let selectedWindow = coordinator.getCurrentWindow()
            coordinator.deactivateKeybindSession()
            previewCoordinator.hideWindow()
            shouldSelectImmediately = false
            if let selectedWindow {
                selectedWindow.bringToFront()
                selectedWindow.warpMouseToCenterIfNeeded()
                if selectedWindow.isWindowlessApp, Defaults[.openNewWindowForWindowlessApps] {
                    WindowUtil.activateAndOpenNewWindow(app: selectedWindow.app)
                }
            }
            return
        }

        uiRenderingTask?.cancel()
        uiRenderingTask = Task { @MainActor in
            if !Defaults[.instantWindowSwitcher] {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            await renderWindowSwitcherUI(
                previewCoordinator: previewCoordinator,
                mode: mode,
                currentMouseLocation: currentMouseLocation,
                targetScreen: targetScreen,
                sessionId: sessionId
            )
        }
    }

    @MainActor
    private func buildSwitcherWindows(mode: SwitcherInvocationMode) -> [WindowInfo] {
        var windows = WindowUtil.getAllWindowsOfAllApps()
        let windowsForWindowlessDetection = windows

        if mode == .allWindows, Defaults[.showWindowsFromCurrentMonitorOnlyInSwitcher] {
            windows = WindowUtil.filterWindowsByCurrentMonitor(windows)
        }

        let filterByApp = isActiveAppMode(mode)
        if filterByApp {
            windows = WindowUtil.getWindowsForFrontmostApp(from: windows)
        }

        if !Defaults[.includeHiddenWindowsInSwitcher] {
            windows = windows.filter { !$0.isHidden && !$0.isMinimized }
        }

        windows = WindowUtil.sortWindowsForSwitcher(windows)

        if !filterByApp {
            windows = WindowUtil.groupWindowsByApp(windows)
        }

        if !filterByApp, Defaults[.showWindowlessAppsInSwitcher] {
            windows.append(contentsOf: WindowUtil.getWindowlessRunningApps(existingWindows: windowsForWindowlessDetection))
        }

        return windows
    }

    private func isCurrentSpaceMode(_ mode: SwitcherInvocationMode) -> Bool {
        (mode == .currentSpaceOnly || mode == .activeAppCurrentSpace)
            || (mode == .allWindows && Defaults[.showWindowsFromCurrentSpaceOnlyInSwitcher])
    }

    private func isActiveAppMode(_ mode: SwitcherInvocationMode) -> Bool {
        (mode == .activeAppOnly || mode == .activeAppCurrentSpace)
            || (mode == .allWindows && Defaults[.limitSwitcherToFrontmostApp])
    }

    @MainActor
    private func scheduleWindowRefresh(
        previewCoordinator: SharedPreviewWindowCoordinator,
        mode: SwitcherInvocationMode,
        targetScreen: NSScreen,
        sessionId: UUID
    ) {
        let now = Date()
        if let lastUpdate = WindowSwitchingCoordinator.lastUpdateAllWindowsTime,
           now.timeIntervalSince(lastUpdate) < WindowSwitchingCoordinator.updateAllWindowsThrottleInterval
        {
            return
        }
        startBackgroundRefresh(
            previewCoordinator: previewCoordinator,
            mode: mode,
            targetScreen: targetScreen,
            sessionId: sessionId,
            priority: .low
        )
    }

    @MainActor
    private func startBackgroundRefresh(
        previewCoordinator: SharedPreviewWindowCoordinator,
        mode: SwitcherInvocationMode,
        targetScreen: NSScreen,
        sessionId: UUID,
        priority: TaskPriority
    ) {
        WindowSwitchingCoordinator.lastUpdateAllWindowsTime = Date()

        windowRefreshTask?.cancel()
        windowRefreshTask = Task.detached(priority: priority) { [weak self, weak previewCoordinator, mode, targetScreen, sessionId] in
            await WindowUtil.updateAllWindowsInCurrentSpace()
            guard !Task.isCancelled else { return }

            await MainActor.run { [weak self, weak previewCoordinator] in
                guard let self, let previewCoordinator else { return }
                guard sessionId == currentSessionId else { return }

                let coordinator = previewCoordinator.windowSwitcherCoordinator
                guard coordinator.isKeybindSessionActive else { return }

                let freshWindows = buildSwitcherWindows(mode: mode)
                guard !freshWindows.isEmpty else { return }

                applyRefreshedSwitcherWindows(
                    freshWindows,
                    coordinator: coordinator,
                    bestGuessMonitor: targetScreen
                )
            }
        }
    }

    @MainActor
    private func applyRefreshedSwitcherWindows(
        _ freshWindows: [WindowInfo],
        coordinator: PreviewStateCoordinator,
        bestGuessMonitor: NSScreen
    ) {
        let selectedWindow = coordinator.getCurrentWindow()
        let previousWindowCount = coordinator.windows.count

        // Replace the whole list: windowless entries can share window ID 0, so merging by ID is unsafe.
        coordinator.setWindows(freshWindows, bestGuessMonitor: bestGuessMonitor)

        if let selectedWindow,
           let newIndex = coordinator.windows.firstIndex(where: { isSameSwitcherWindow($0, selectedWindow) }),
           !coordinator.hasActiveFilter || coordinator.filteredWindowIndices().contains(newIndex)
        {
            coordinator.setIndex(to: newIndex)
        } else if coordinator.currIndex < 0, let firstVisible = coordinator.filteredWindowIndices().first {
            coordinator.setIndex(to: firstVisible, shouldScroll: false)
        }

        if coordinator.windows.count != previousWindowCount {
            coordinator.onFrameRefreshNeeded?()
        }
    }

    private func isSameSwitcherWindow(_ first: WindowInfo, _ second: WindowInfo) -> Bool {
        // Window ID alone is not enough here because placeholder/windowless entries use 0.
        first.id == second.id &&
            first.app.processIdentifier == second.app.processIdentifier
    }

    @MainActor
    private func renderWindowSwitcherUI(
        previewCoordinator: SharedPreviewWindowCoordinator,
        mode: SwitcherInvocationMode,
        currentMouseLocation: CGPoint,
        targetScreen: NSScreen,
        sessionId: UUID
    ) async {
        guard sessionId == currentSessionId else { return }
        let coordinator = previewCoordinator.windowSwitcherCoordinator
        guard coordinator.isKeybindSessionActive else { return }

        if previewCoordinator.isSwitcherPresented {
            return
        }
        let windows = coordinator.windows
        guard !windows.isEmpty || coordinator.allowsEmptyPresentation else { return }

        let screen: NSScreen? = switch Defaults[.windowSwitcherPlacementStrategy] {
        case .pinnedToScreen: targetScreen
        case .screenWithLastActiveWindow: nil
        case .screenWithMouse: NSScreen.screenFromQuartzPoint(currentMouseLocation)
        }
        previewCoordinator.showSwitcher(
            windows: windows,
            on: screen,
            initialIndex: coordinator.currIndex >= 0 ? coordinator.currIndex : nil,
            persistence: sessionPersistence,
            allowEmpty: coordinator.allowsEmptyPresentation,
            onWindowTap: { [weak self, weak previewCoordinator] in
                guard let self, let previewCoordinator else { return }
                cancelSwitching(previewCoordinator: previewCoordinator)
                Task { @MainActor in
                    previewCoordinator.hideWindow()
                }
            }
        )

        if sessionPersistence.shouldAutoFocusSearch(
            focusSearchOnOpen: Defaults[.focusSearchOnWindowSwitcherOpen],
            displayMode: SearchBarDisplayMode.current,
            searchFocusRequested: shouldFocusSearchOnRender
        ) {
            shouldFocusSearchOnRender = false
            previewCoordinator.focusSearchWindow()
        }

        // Refresh only once the switcher is actually on screen, so quick press-release
        // invocations that never render skip the discovery pass entirely.
        scheduleWindowRefresh(
            previewCoordinator: previewCoordinator,
            mode: mode,
            targetScreen: targetScreen,
            sessionId: sessionId
        )
    }

    private func getTargetScreenForSwitcher() -> NSScreen {
        if Defaults[.windowSwitcherPlacementStrategy] == .pinnedToScreen,
           let pinnedScreen = NSScreen.findScreen(byIdentifier: Defaults[.pinnedScreenIdentifier])
        {
            return pinnedScreen
        }
        let mouseLocation = ScreenCoordinates.getMousePosition()
        return NSScreen.screenFromQuartzPoint(mouseLocation)
    }

    @MainActor
    func selectCurrentWindow(previewCoordinator: SharedPreviewWindowCoordinator) -> WindowInfo? {
        let coordinator = previewCoordinator.windowSwitcherCoordinator
        guard coordinator.isKeybindSessionActive else { return nil }

        let selectedWindow = coordinator.getCurrentWindow()
        currentSessionId = UUID()
        openingSessionId = nil
        sessionPersistence = .holdToSwitch
        shouldFocusSearchOnRender = false
        coordinator.deactivateKeybindSession()
        uiRenderingTask?.cancel()
        windowRefreshTask?.cancel()
        return selectedWindow
    }

    @MainActor
    func isActive(previewCoordinator: SharedPreviewWindowCoordinator) -> Bool {
        sessionPhase(previewCoordinator: previewCoordinator) != .closed
    }

    @MainActor
    func cancelSwitching(previewCoordinator: SharedPreviewWindowCoordinator) {
        currentSessionId = UUID()
        openingSessionId = nil
        shouldSelectImmediately = false
        sessionPersistence = .holdToSwitch
        shouldFocusSearchOnRender = false
        previewCoordinator.windowSwitcherCoordinator.deactivateKeybindSession()
        uiRenderingTask?.cancel()
        windowRefreshTask?.cancel()
    }

    /// Signals that the modifier was released during initialization.
    /// If initialization is still in progress, it will complete but immediately select the window.
    /// If initialization already completed, this just cancels the UI rendering task.
    @MainActor
    func cancelPendingRender() {
        currentSessionId = UUID()
        shouldSelectImmediately = true
        uiRenderingTask?.cancel()
        windowRefreshTask?.cancel()
    }
}

class KeybindHelper {
    private let previewCoordinator: SharedPreviewWindowCoordinator
    private let windowSwitchingCoordinator = WindowSwitchingCoordinator()

    private var isSwitcherModifierKeyPressed: Bool = false
    private var isShiftKeyPressedGeneral: Bool = false
    private var hasProcessedModifierRelease: Bool = false
    private var preventSwitcherHideOnRelease: Bool = false
    private var heldKeyRepeatTask: Task<Void, Never>?
    private var windowStashedByShortcut: WindowInfo?

    /// Track the invocation mode for alternate keybinds
    private var currentInvocationMode: SwitcherInvocationMode = .allWindows

    /// Set on event tap thread when switcher keybind fires, so other keyDown handlers
    /// can detect the switcher is active without reading MainActor-only state.
    private var switcherSessionActive: Bool = false
    private var activeSessionKeybind: UserKeyBind = Defaults[.UserKeybind]

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var monitorTimer: Timer?
    private var unmanagedEventTapUserInfo: Unmanaged<KeybindHelperUserInfo>?
    private var trackpadSwipeTrigger: TrackpadSwipeTrigger?
    private var trackpadSettingsObservation: Task<Void, Never>?
    /// Session opened by a trackpad swipe whose fingers are still down, so lifting them selects.
    private var trackpadOwnedSessionToken: UUID?
    /// Session opened with nothing to hold (toggle shortcut, mouse button, script): letting go of
    /// any key never selects, whatever the "stay open" setting says.
    private var stickySessionToken: UUID?
    private var mouseTrigger: SwitcherMouseTrigger?
    private let postingMonitor = EventPostingMonitor()

    init(previewCoordinator: SharedPreviewWindowCoordinator) {
        self.previewCoordinator = previewCoordinator
        previewCoordinator.onOpenMissionControl = { [weak self] in
            MainActor.assumeIsolated {
                self?.openMissionControl()
            }
        }
        postingMonitor.onPostingAbilityChanged = {
            (NSApp.delegate as? AppDelegate)?.recoverObserversAndTaps()
        }
        setupEventTap()
        startMonitoring()
        reconcileTrackpadSwipeTrigger()
        reconcileMouseTrigger()
        trackpadSettingsObservation = Task { @MainActor [weak self] in
            let keys: [Defaults._AnyKey] = [
                .enableWindowSwitcher,
                .enableTrackpadSwitcherSwipe,
                .enableTrackpadSwipeDownToDismiss,
                .trackpadSwipeUpAgainForMissionControl,
                .switcherMouseTriggerButton,
            ]
            for await _ in Defaults.updates(keys, initial: false) {
                self?.reconcileTrackpadSwipeTrigger()
                self?.reconcileMouseTrigger()
            }
        }
    }

    deinit {
        trackpadSettingsObservation?.cancel()
        trackpadSwipeTrigger?.invalidate()
        mouseTrigger?.invalidate()
    }

    /// Keeps the mouse-button tap installed only while a trigger button is chosen and the
    /// switcher is on.
    private func reconcileMouseTrigger() {
        let button = Defaults[.switcherMouseTriggerButton]
        let isNeeded = Defaults[.enableWindowSwitcher] && button != .none

        if isNeeded, let trigger = mouseTrigger, trigger.isInstalled {
            trigger.button = button
        } else if isNeeded {
            mouseTrigger?.invalidate()
            let trigger = SwitcherMouseTrigger(
                button: button,
                passesThrough: { [weak self] buttonNumber in
                    self?.mouseTriggerPassesThrough(buttonNumber: buttonNumber) ?? true
                },
                onToggle: { [weak self] in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { self?.toggleSwitcher(from: .mouseButton) }
                    }
                }
            )
            mouseTrigger = trigger.isInstalled ? trigger : nil
        } else if let trigger = mouseTrigger {
            mouseTrigger = nil
            trigger.invalidate()
        }
    }

    /// Runs on the tap thread. A middle click on a window in the open switcher keeps its own
    /// action; a press over an app that ignores switcher shortcuts reaches that app.
    private func mouseTriggerPassesThrough(buttonNumber: Int64) -> Bool {
        let snapshot = previewCoordinator.tapSnapshot
        if snapshot.isVisible {
            guard buttonNumber == SwitcherMouseTriggerButton.middle.buttonNumber else { return false }
            let location = NSEvent.mouseLocation
            return snapshot.frame.contains(location) || (snapshot.searchFrame?.contains(location) ?? false)
        }
        return WindowUtil.shouldIgnoreKeybindForFrontmostApp()
    }

    /// Opens the switcher if it is closed, closes it without switching if it is open.
    @MainActor
    private func toggleSwitcher(from trigger: SwitcherToggleTrigger) {
        let state = SwitcherToggleState(
            isSwitcherEnabled: Defaults[.enableWindowSwitcher],
            isSwitcherOpen: windowSwitchingCoordinator.isActive(previewCoordinator: previewCoordinator)
        )
        switch SwitcherToggleRouter.route(trigger, state: state) {
        case .openSticky:
            openStickySession(mode: .allWindows)
        case .dismiss:
            dismissSwitcherWithoutSelecting()
        case .passThrough, .swallow:
            break
        }
    }

    /// Opens a session that stays open until a window is picked or the switcher is dismissed.
    @MainActor
    @discardableResult
    private func openStickySession(mode: SwitcherInvocationMode) -> Bool {
        guard Defaults[.enableWindowSwitcher],
              let token = windowSwitchingCoordinator.openSession(
                  previewCoordinator: previewCoordinator,
                  mode: mode,
                  persistence: .forToggleOrScriptTrigger()
              )
        else { return false }
        stickySessionToken = token
        trackpadOwnedSessionToken = nil
        windowStashedByShortcut = nil
        hasProcessedModifierRelease = true
        currentInvocationMode = mode
        return true
    }

    @MainActor
    private var isStickySessionActive: Bool {
        guard let stickySessionToken else { return false }
        return windowSwitchingCoordinator.isCurrentSession(stickySessionToken, previewCoordinator: previewCoordinator)
    }

    /// Whether letting go of the keyboard shortcut leaves the switcher open.
    @MainActor
    private var staysOpenOnRelease: Bool {
        Defaults[.preventSwitcherHide]
            || isStickySessionActive
            || windowSwitchingCoordinator.sessionPersistence == .stayOpen
    }

    /// Fallback type-to-search accepts only unmodified (or Shift/Caps Lock) keystrokes so holding
    /// `⌥` or `⌃` during hold-and-release cannot inject Option diacritics (`ß`, `ƒ`, `ç`) into search.
    static func allowsFallbackSearchTyping(flags: CGEventFlags) -> Bool {
        !flags.contains(.maskCommand)
            && !flags.contains(.maskAlternate)
            && !flags.contains(.maskControl)
    }

    /// `⌘↑` while the switcher is open dismisses SwitchMate and opens macOS Mission Control.
    /// Does not conflict with `⌃↑` (`passArrowsThroughToSystem`).
    static func isMissionControlShortcut(keyCode: Int64, flags: CGEventFlags) -> Bool {
        keyCode == Int64(kVK_UpArrow)
            && flags.contains(.maskCommand)
            && !flags.contains(.maskControl)
            && !flags.contains(.maskShift)
    }

    /// Hardware Mission Control key on Apple keyboards (F3 / Exposé keycode `160`).
    static let hardwareMissionControlKeyCode: Int64 = 160

    /// Keeps the touch tap installed only while a swipe feature that needs it is on.
    private func reconcileTrackpadSwipeTrigger() {
        let isNeeded = Defaults[.enableWindowSwitcher]
            && (Defaults[.enableTrackpadSwitcherSwipe]
                || Defaults[.enableTrackpadSwipeDownToDismiss]
                || Defaults[.trackpadSwipeUpAgainForMissionControl])

        if isNeeded, trackpadSwipeTrigger == nil {
            trackpadSwipeTrigger = TrackpadSwipeTrigger(
                sessionPhase: { [weak self] in
                    guard let self else { return .closed }
                    return MainActor.assumeIsolated {
                        self.windowSwitchingCoordinator.sessionPhase(previewCoordinator: self.previewCoordinator)
                    }
                },
                onSwipe: { [weak self] event, token, didCycle in
                    guard let self else { return nil }
                    return MainActor.assumeIsolated {
                        self.handleTrackpadSwipe(event, token: token, didCycleInContact: didCycle)
                    }
                }
            )
        } else if !isNeeded, let trigger = trackpadSwipeTrigger {
            trackpadSwipeTrigger = nil
            trigger.invalidate()
        }
    }

    func reset() {
        cleanup()
        resetState()
        setupEventTap()
        startMonitoring()
        trackpadSwipeTrigger?.reset()
        reconcileMouseTrigger()
    }

    func recover() {
        reset()
        switcherSessionActive = false
        hasProcessedModifierRelease = true
        Task { @MainActor in
            self.trackpadOwnedSessionToken = nil
            self.stickySessionToken = nil
            if self.windowSwitchingCoordinator.isActive(previewCoordinator: self.previewCoordinator) {
                self.windowSwitchingCoordinator.cancelSwitching(previewCoordinator: self.previewCoordinator)
                self.previewCoordinator.hideWindow()
            }
        }
    }

    private func cleanup() {
        monitorTimer?.invalidate()
        monitorTimer = nil
        heldKeyRepeatTask?.cancel()
        heldKeyRepeatTask = nil
        removeEventTap()
    }

    /// Cancels any running held-key repeat task to prevent main thread blocking
    func cancelHeldKeyRepeatTask() {
        heldKeyRepeatTask?.cancel()
        heldKeyRepeatTask = nil
    }

    private func resetState() {
        isSwitcherModifierKeyPressed = false
        isShiftKeyPressedGeneral = false
        preventSwitcherHideOnRelease = false
        currentInvocationMode = .allWindows
        cancelHeldKeyRepeatTask()
    }

    private func startMonitoring() {
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            self?.checkEventTapStatus()
        }
    }

    private func checkEventTapStatus() {
        guard let eventTap, CGEvent.tapIsEnabled(tap: eventTap) else {
            reset()
            return
        }
    }

    private static let eventCallback: CGEventTapCallBack = { proxy, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        return Unmanaged<KeybindHelperUserInfo>.fromOpaque(refcon).takeUnretainedValue().instance.handleEvent(proxy: proxy, type: type, event: event)
    }

    private func setupEventTap() {
        guard eventTap == nil, postingMonitor.canPostEvents else { return }

        let eventMask = (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.leftMouseDown.rawValue)

        let userInfo = KeybindHelperUserInfo(instance: self)
        let retainedUserInfo = Unmanaged.passRetained(userInfo)

        guard let newEventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: KeybindHelper.eventCallback,
            userInfo: retainedUserInfo.toOpaque()
        ) else {
            retainedUserInfo.release()
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                print("Retrying KeybindHelper event tap setup...")
                self?.setupEventTap()
            }
            return
        }

        unmanagedEventTapUserInfo = retainedUserInfo
        eventTap = newEventTap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newEventTap, 0)

        if let runLoopSource {
            EventTapThread.shared.add(runLoopSource)
            CGEvent.tapEnable(tap: newEventTap, enable: true)
        }
    }

    private func removeEventTap() {
        if let eventTap {
            let userInfo = unmanagedEventTapUserInfo
            EventTapThread.shared.remove(eventTap, source: runLoopSource) { userInfo?.release() }
        }
        unmanagedEventTapUserInfo = nil
        eventTap = nil
        runLoopSource = nil
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if let passthrough = reEnableIfNeeded(tap: eventTap, type: type, event: event) {
            return passthrough
        }

        switch type {
        case .flagsChanged:
            let keyBoardShortcutSaved = sessionKeybind()
            let (currentSwitcherModifierIsPressed, currentShiftState) = updateModifierStatesFromFlags(event: event, keyBoardShortcutSaved: keyBoardShortcutSaved)

            var effectiveSwitcherModifierIsPressed = currentSwitcherModifierIsPressed
            if switcherSessionActive {
                let saved = keyBoardShortcutSaved.modifierFlags
                let f = event.flags
                let requiredModifiersHeld =
                    ((saved & Int(CGEventFlags.maskAlternate.rawValue)) == 0 || f.contains(.maskAlternate)) &&
                    ((saved & Int(CGEventFlags.maskControl.rawValue)) == 0 || f.contains(.maskControl)) &&
                    ((saved & Int(CGEventFlags.maskCommand.rawValue)) == 0 || f.contains(.maskCommand))
                if requiredModifiersHeld {
                    effectiveSwitcherModifierIsPressed = true
                } else {
                    switcherSessionActive = false
                }
            }

            Task { @MainActor [weak self] in
                self?.handleModifierEvent(currentSwitcherModifierIsPressed: effectiveSwitcherModifierIsPressed, currentShiftState: currentShiftState)
            }

        case .keyDown:
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let backwardKeyCode = Defaults[.switcherBackwardKeyCode]
            if Self.eventFlagForKeyCode(backwardKeyCode) == nil,
               keyCode == Int64(backwardKeyCode),
               previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive
            {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    handleModifierEvent(
                        currentSwitcherModifierIsPressed: isSwitcherModifierKeyPressed,
                        currentShiftState: true
                    )
                }
                return nil
            }

            let (shouldConsume, actionTask) = determineActionForKeyDown(event: event)
            if let task = actionTask {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    heldKeyRepeatTask?.cancel()
                    heldKeyRepeatTask = Task { @MainActor in
                        await task()
                    }
                }
            }
            if shouldConsume { return nil }

        case .leftMouseDown:
            let isWindowSwitcherActive = previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive

            let snapshot = previewCoordinator.tapSnapshot
            if snapshot.isVisible, isWindowSwitcherActive {
                let clickLocation = NSEvent.mouseLocation
                let isInSearchWindow = snapshot.searchFrame?.contains(clickLocation) ?? false
                if snapshot.frame.contains(clickLocation) || isInSearchWindow {
                    let flags = event.flags
                    if flags.contains(.maskControl) {
                        var newFlags = flags
                        newFlags.remove(.maskControl)
                        event.flags = newFlags
                    }
                } else {
                    switcherSessionActive = false
                    Task { @MainActor in
                        self.trackpadOwnedSessionToken = nil
                        self.stickySessionToken = nil
                        self.windowSwitchingCoordinator.cancelSwitching(previewCoordinator: self.previewCoordinator)
                        self.preventSwitcherHideOnRelease = false
                        self.hasProcessedModifierRelease = true
                        self.previewCoordinator.hideWindow()
                    }
                }
            }

        case .keyUp:
            let backwardKeyCode = Defaults[.switcherBackwardKeyCode]
            if Self.eventFlagForKeyCode(backwardKeyCode) == nil,
               event.getIntegerValueField(.keyboardEventKeycode) == Int64(backwardKeyCode)
            {
                Task { @MainActor [weak self] in
                    self?.isShiftKeyPressedGeneral = false
                    self?.cancelHeldKeyRepeatTask()
                }
            }

        default:
            break
        }
        return Unmanaged.passUnretained(event)
    }

    private static func eventFlagForKeyCode(_ keyCode: UInt16) -> CGEventFlags? {
        switch Int(keyCode) {
        case kVK_Shift, kVK_RightShift: .maskShift
        case kVK_Control, kVK_RightControl: .maskControl
        case kVK_Option, kVK_RightOption: .maskAlternate
        case kVK_Command, kVK_RightCommand: .maskCommand
        default: nil
        }
    }

    private func alternateKeybinds() -> [(keybind: UserKeyBind, mode: SwitcherInvocationMode)] {
        let primaryModifierFlags = Defaults[.UserKeybind].modifierFlags
        return AlternateKeybind.all.compactMap { alternate in
            alternate.resolved(primaryModifierFlags: primaryModifierFlags).map { ($0, alternate.mode) }
        }
    }

    private func sessionKeybind() -> UserKeyBind {
        switcherSessionActive ? activeSessionKeybind : Defaults[.UserKeybind]
    }

    private func beginSwitcherSession(with keybind: UserKeyBind) {
        activeSessionKeybind = keybind
        switcherSessionActive = true
    }

    private func modifierFlagsMatch(_ saved: Int, flags: CGEventFlags) -> Bool {
        let wantsAlt = (saved & Int(CGEventFlags.maskAlternate.rawValue)) != 0
        let wantsCtrl = (saved & Int(CGEventFlags.maskControl.rawValue)) != 0
        let wantsCmd = (saved & Int(CGEventFlags.maskCommand.rawValue)) != 0

        return wantsAlt == flags.contains(.maskAlternate) &&
            wantsCtrl == flags.contains(.maskControl) &&
            wantsCmd == flags.contains(.maskCommand)
    }

    private func updateModifierStatesFromFlags(event: CGEvent, keyBoardShortcutSaved: UserKeyBind) -> (currentSwitcherModifierIsPressed: Bool, currentShiftState: Bool) {
        let saved = keyBoardShortcutSaved.modifierFlags
        let wantsAlt = (saved & Int(CGEventFlags.maskAlternate.rawValue)) != 0
        let wantsCtrl = (saved & Int(CGEventFlags.maskControl.rawValue)) != 0
        let wantsCmd = (saved & Int(CGEventFlags.maskCommand.rawValue)) != 0

        let flags = event.flags
        let hasAlt = flags.contains(.maskAlternate)
        let hasCtrl = flags.contains(.maskControl)
        let hasCmd = flags.contains(.maskCommand)

        let backwardFlag = Self.eventFlagForKeyCode(Defaults[.switcherBackwardKeyCode])
        let altMatch = backwardFlag == .maskAlternate || (wantsAlt == hasAlt)
        let ctrlMatch = backwardFlag == .maskControl || (wantsCtrl == hasCtrl)
        let cmdMatch = backwardFlag == .maskCommand || (wantsCmd == hasCmd)
        let currentSwitcherModifierIsPressed = altMatch && ctrlMatch && cmdMatch

        let currentShiftState: Bool = if let flag = backwardFlag {
            flags.contains(flag)
        } else {
            isShiftKeyPressedGeneral
        }

        return (currentSwitcherModifierIsPressed, currentShiftState)
    }

    @MainActor
    private func handleModifierEvent(currentSwitcherModifierIsPressed: Bool, currentShiftState: Bool) {
        let oldSwitcherModifierState = isSwitcherModifierKeyPressed
        let oldShiftState = isShiftKeyPressedGeneral

        isSwitcherModifierKeyPressed = currentSwitcherModifierIsPressed
        isShiftKeyPressedGeneral = currentShiftState

        if preventSwitcherHideOnRelease, !previewCoordinator.isVisible {
            preventSwitcherHideOnRelease = false
        }

        if !oldSwitcherModifierState && currentSwitcherModifierIsPressed {
            hasProcessedModifierRelease = false
        }

        let isWindowSwitcherActive = previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive
        let shouldSkipShiftOnlyBackward = Defaults[.requireShiftTabToGoBack] && isWindowSwitcherActive

        // Only allow Shift-only backward cycling when the window switcher is already active.
        if !oldShiftState, currentShiftState,
           previewCoordinator.isVisible,
           isWindowSwitcherActive,
           currentSwitcherModifierIsPressed || staysOpenOnRelease
        {
            if !shouldSkipShiftOnlyBackward {
                Task { @MainActor in
                    await self.windowSwitchingCoordinator.handleWindowSwitching(
                        previewCoordinator: self.previewCoordinator,
                        isModifierPressed: currentSwitcherModifierIsPressed,
                        isShiftPressed: true,
                        mode: self.currentInvocationMode
                    )
                }

                if isWindowSwitcherActive {
                    heldKeyRepeatTask?.cancel()
                    heldKeyRepeatTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 400_000_000)

                        while !Task.isCancelled,
                              self.isShiftKeyPressedGeneral,
                              self.previewCoordinator.isVisible,
                              self.previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive
                        {
                            await self.windowSwitchingCoordinator.handleWindowSwitching(
                                previewCoordinator: self.previewCoordinator,
                                isModifierPressed: self.isSwitcherModifierKeyPressed,
                                isShiftPressed: true,
                                mode: self.currentInvocationMode
                            )
                            try? await Task.sleep(nanoseconds: 80_000_000)
                        }
                    }
                }
            }
        }

        if oldShiftState, !currentShiftState {
            cancelHeldKeyRepeatTask()
        }

        if !staysOpenOnRelease, !preventSwitcherHideOnRelease, !(previewCoordinator.isSearchWindowFocused) {
            if oldSwitcherModifierState, !isSwitcherModifierKeyPressed, !hasProcessedModifierRelease {
                hasProcessedModifierRelease = true
                preventSwitcherHideOnRelease = false
                selectOnSwitcherRelease()
            }
        }
    }

    @MainActor
    private func selectOnSwitcherRelease() {
        windowSwitchingCoordinator.cancelPendingRender()
        let stashedWindow = windowStashedByShortcut
        windowStashedByShortcut = nil

        Task { @MainActor in
            if let stashedWindow,
               let selectedWindow = self.previewCoordinator.windowSwitcherCoordinator.getCurrentWindow(),
               selectedWindow.id == stashedWindow.id,
               selectedWindow.app.processIdentifier == stashedWindow.app.processIdentifier,
               selectedWindow.isMinimized || selectedWindow.isHidden
            {
                self.windowSwitchingCoordinator.cancelSwitching(previewCoordinator: self.previewCoordinator)
                self.previewCoordinator.hideWindow()
                return
            }

            if self.previewCoordinator.isVisible, self.previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive {
                self.previewCoordinator.selectAndBringToFrontCurrentWindow()
                self.windowSwitchingCoordinator.cancelSwitching(previewCoordinator: self.previewCoordinator)
            } else if let selectedWindow = self.windowSwitchingCoordinator.selectCurrentWindow(previewCoordinator: self.previewCoordinator) {
                self.previewCoordinator.hideWindow()
                selectedWindow.bringToFront()
                selectedWindow.warpMouseToCenterIfNeeded()
                if selectedWindow.isWindowlessApp, Defaults[.openNewWindowForWindowlessApps] {
                    WindowUtil.activateAndOpenNewWindow(app: selectedWindow.app)
                }
            }
        }
    }

    /// Opens the switcher for a script. Nothing is held down, so it stays until the user picks a
    /// window or closes it. Returns false if the switcher is disabled or already running.
    @MainActor
    @discardableResult
    func openSwitcherFromScript(mode: SwitcherInvocationMode = .allWindows) -> Bool {
        openStickySession(mode: mode)
    }

    /// Closes the switcher for a script without focusing any window. Returns false if it wasn't open.
    @MainActor
    @discardableResult
    func dismissSwitcherFromScript() -> Bool {
        guard windowSwitchingCoordinator.isActive(previewCoordinator: previewCoordinator) else { return false }
        dismissSwitcherWithoutSelecting()
        return true
    }

    /// Catches up with settings changed outside the app, by the `switchmate` CLI.
    @MainActor
    func reconcileAfterExternalSettingsChange() {
        reconcileTrackpadSwipeTrigger()
        reconcileMouseTrigger()
        if !Defaults[.enableWindowSwitcher] {
            dismissSwitcherFromScript()
        }
    }

    /// Applies one trackpad swipe event. `token` is the session the detector believes it is
    /// driving; `TrackpadSwipeRouter` holds the rules and ignores anything stale.
    @discardableResult
    @MainActor
    private func handleTrackpadSwipe(_ event: TrackpadSwipeEvent, token: UUID?, didCycleInContact: Bool = false) -> UUID? {
        let coordinator = windowSwitchingCoordinator
        let state = TrackpadSwipeRoutingState(
            isSwitcherEnabled: Defaults[.enableWindowSwitcher],
            isSwipeOpenEnabled: Defaults[.enableTrackpadSwitcherSwipe],
            isSwipeDismissEnabled: Defaults[.enableTrackpadSwipeDownToDismiss],
            isSwipeEscalateEnabled: Defaults[.trackpadSwipeUpAgainForMissionControl],
            ignoresFrontmostApp: event == .open && WindowUtil.shouldIgnoreKeybindForFrontmostApp(),
            currentSession: coordinator.sessionPhase(previewCoordinator: previewCoordinator).token,
            ownedSession: trackpadOwnedSessionToken,
            staysOpenOnRelease: Defaults[.trackpadSwipeStaysOpen] || coordinator.sessionPersistence == .stayOpen,
            isSearchFocused: previewCoordinator.isSearchWindowFocused,
            didCycleInContact: didCycleInContact
        )
        let route = TrackpadSwipeRouter.route(event, token: token, state: state)
        if route.clearsOwnership { trackpadOwnedSessionToken = nil }

        switch route.action {
        case .ignore:
            return nil
        case .openSwitcher:
            let persistence = SwitcherSessionPersistence.forTrackpadTrigger(
                trackpadSwipeStaysOpen: Defaults[.trackpadSwipeStaysOpen]
            )
            guard let sessionToken = coordinator.openSession(
                previewCoordinator: previewCoordinator,
                persistence: persistence,
                preferSecondWindow: Defaults[.useClassicWindowOrdering] && persistence != .stayOpen
            ) else { return nil }
            trackpadOwnedSessionToken = sessionToken
            stickySessionToken = persistence == .stayOpen ? sessionToken : nil
            windowStashedByShortcut = nil
            currentInvocationMode = .allWindows
            return sessionToken
        case let .step(backward):
            coordinator.step(backward: backward, previewCoordinator: previewCoordinator)
            return nil
        case .selectCurrentWindow:
            preventSwitcherHideOnRelease = false
            stickySessionToken = nil
            selectOnSwitcherRelease()
            return nil
        case .dismissWithoutSelecting:
            dismissSwitcherWithoutSelecting()
            return nil
        case .openMissionControl:
            openMissionControl()
            return nil
        case .cancelOwnedSession:
            coordinator.cancelSwitching(previewCoordinator: previewCoordinator)
            previewCoordinator.hideWindow()
            return nil
        }
    }

    /// Synchronously dismisses SwitchMate and hands off to macOS Mission Control.
    @MainActor
    private func openMissionControl() {
        MissionControlLauncher.open {
            self.dismissSwitcherWithoutSelecting()
        }
    }

    /// Closes the switcher and ends its session without focusing any window.
    @MainActor
    private func dismissSwitcherWithoutSelecting() {
        trackpadOwnedSessionToken = nil
        stickySessionToken = nil
        windowStashedByShortcut = nil
        cancelHeldKeyRepeatTask()
        switcherSessionActive = false
        // A modifier still held from the keyboard must not select a window when it is released.
        hasProcessedModifierRelease = true
        preventSwitcherHideOnRelease = false
        windowSwitchingCoordinator.cancelSwitching(previewCoordinator: previewCoordinator)
        previewCoordinator.hideWindow()
    }

    /// Latches the current session to `.stayOpen`, slides the search bar in if hidden, and focuses it.
    @MainActor
    private func latchSessionToStayOpenAndFocusSearch() {
        guard SearchBarDisplayMode.current.isEnabled else { return }
        let isAlreadyPresented = previewCoordinator.isSwitcherPresented
        windowSwitchingCoordinator.latchToStayOpen(
            previewCoordinator: previewCoordinator,
            requestSearchFocus: !isAlreadyPresented
        )
        preventSwitcherHideOnRelease = true
        if let token = windowSwitchingCoordinator.sessionPhase(previewCoordinator: previewCoordinator).token {
            stickySessionToken = token
        }
        if isAlreadyPresented {
            previewCoordinator.focusSearchWindow(animated: true)
        }
    }

    private func determineActionForKeyDown(event: CGEvent) -> (shouldConsume: Bool, actionTask: (() async -> Void)?) {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        let keyBoardShortcutSaved: UserKeyBind = Defaults[.UserKeybind]
        let alternateShortcuts = alternateKeybinds()
        let snapshot = previewCoordinator.tapSnapshot
        let previewIsCurrentlyVisible = snapshot.isVisible || switcherSessionActive

        let isDesiredModifierPressedNow = modifierFlagsMatch(keyBoardShortcutSaved.modifierFlags, flags: flags)
        let isExactSwitcherShortcutPressed = keyCode == keyBoardShortcutSaved.keyCode &&
            (isDesiredModifierPressedNow || keyBoardShortcutSaved.modifierFlags == 0)
        let pressedAlternateShortcut = alternateShortcuts.first {
            keyCode == $0.keybind.keyCode && modifierFlagsMatch($0.keybind.modifierFlags, flags: flags)
        }
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        let isRecordingShortcut = ShortcutRecordingState.isActive

        if !isRecordingShortcut, let toggle = Defaults[.switcherToggleKeybind], toggle.keyCode != 0,
           keyCode == Int64(toggle.keyCode), modifierFlagsMatch(toggle.modifierFlags, flags: flags)
        {
            let state = SwitcherToggleState(
                isSwitcherEnabled: Defaults[.enableWindowSwitcher],
                isSwitcherOpen: previewIsCurrentlyVisible,
                isRepeat: isRepeat,
                ignoresFrontmostApp: !previewIsCurrentlyVisible && WindowUtil.shouldIgnoreKeybindForFrontmostApp()
            )
            switch SwitcherToggleRouter.route(.toggleShortcut, state: state) {
            case .passThrough:
                break
            case .swallow:
                return (true, nil)
            case .openSticky, .dismiss:
                switcherSessionActive = false
                return (true, { @MainActor in self.toggleSwitcher(from: .toggleShortcut) })
            }
        }

        if !isRecordingShortcut, isExactSwitcherShortcutPressed {
            let state = SwitcherToggleState(
                isSwitcherEnabled: Defaults[.enableWindowSwitcher],
                isSwitcherOpen: previewIsCurrentlyVisible,
                isRepeat: isRepeat,
                staysOpenOnRelease: Defaults[.preventSwitcherHide],
                pressShortcutAgainToClose: Defaults[.pressShortcutAgainToCloseSwitcher]
            )
            switch SwitcherToggleRouter.route(.mainShortcut, state: state) {
            case .passThrough, .openSticky:
                break
            case .swallow:
                return (true, nil)
            case .dismiss:
                switcherSessionActive = false
                return (true, { @MainActor in self.dismissSwitcherWithoutSelecting() })
            }
        }

        if previewIsCurrentlyVisible,
           keyCode == kVK_Escape, !isExactSwitcherShortcutPressed, pressedAlternateShortcut == nil
        {
            switcherSessionActive = false
            return (true, { @MainActor in
                self.trackpadOwnedSessionToken = nil
                self.stickySessionToken = nil
                self.windowSwitchingCoordinator.cancelSwitching(previewCoordinator: self.previewCoordinator)
                self.previewCoordinator.hideWindow()
                self.preventSwitcherHideOnRelease = false
                self.hasProcessedModifierRelease = true
            })
        }

        if previewIsCurrentlyVisible,
           keyCode == Self.hardwareMissionControlKeyCode
        {
            switcherSessionActive = false
            return (false, { @MainActor in
                MissionControlState.recordLaunchTriggered()
                WindowManipulationObservers.didTriggerMissionControl()
                self.dismissSwitcherWithoutSelecting()
            })
        }

        if previewIsCurrentlyVisible,
           Self.isMissionControlShortcut(keyCode: keyCode, flags: flags)
        {
            switcherSessionActive = false
            return (true, { @MainActor in
                self.openMissionControl()
            })
        }

        if previewIsCurrentlyVisible {
            if isPreviewShortcutModifierHeld(flags), previewCoordinator.windowSwitcherCoordinator.currIndex >= 0 {
                if let action = getActionForCmdShortcut(keyCode: keyCode) {
                    preventSwitcherHideOnRelease = true
                    return (true, { @MainActor in
                        let keepsSwitcherOpen = self.previewCoordinator.performActionOnCurrentWindow(action: action)
                        self.windowStashedByShortcut = action == .minimize || action == .hide
                            ? self.previewCoordinator.windowSwitcherCoordinator.getCurrentWindow()
                            : nil
                        if !keepsSwitcherOpen || self.previewCoordinator.windowSwitcherCoordinator.windows.isEmpty {
                            self.switcherSessionActive = false
                            self.windowSwitchingCoordinator.cancelSwitching(previewCoordinator: self.previewCoordinator)
                            self.preventSwitcherHideOnRelease = false
                            self.hasProcessedModifierRelease = true
                        } else {
                            self.preventSwitcherHideOnRelease = false

                            if !self.staysOpenOnRelease, !self.isSwitcherModifierKeyPressed {
                                self.switcherSessionActive = false
                                self.windowSwitchingCoordinator.cancelSwitching(previewCoordinator: self.previewCoordinator)
                                self.hasProcessedModifierRelease = true
                                self.previewCoordinator.hideWindow()
                            }
                        }
                    })
                }
            }
        }

        if isExactSwitcherShortcutPressed {
            guard Defaults[.enableWindowSwitcher] else { return (false, nil) }
            if WindowUtil.shouldIgnoreKeybindForFrontmostApp() { return (false, nil) }
            beginSwitcherSession(with: keyBoardShortcutSaved)
            return (true, {
                await self.handleKeybindActivation(
                    mode: .allWindows,
                    isModifierPressed: true,
                    isShiftPressed: flags.contains(.maskShift)
                )
            })
        }

        if let pressedAlternateShortcut {
            guard Defaults[.enableWindowSwitcher] else { return (false, nil) }
            if WindowUtil.shouldIgnoreKeybindForFrontmostApp() { return (false, nil) }
            beginSwitcherSession(with: pressedAlternateShortcut.keybind)
            let mode = pressedAlternateShortcut.mode
            return (true, {
                await self.handleKeybindActivation(
                    mode: mode,
                    isModifierPressed: true,
                    isShiftPressed: flags.contains(.maskShift)
                )
            })
        }

        if previewIsCurrentlyVisible {
            if keyCode == kVK_Tab {
                let isShiftPressed = isShiftKeyPressedGeneral

                return (true, { @MainActor in
                    if self.previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive {
                        if !self.previewCoordinator.windowSwitcherCoordinator.hasActiveSearch {
                            let shouldGoBackward = isShiftPressed &&
                                (!Defaults[.requireShiftTabToGoBack] ||
                                    self.isSwitcherModifierKeyPressed ||
                                    self.staysOpenOnRelease)

                            await self.windowSwitchingCoordinator.handleWindowSwitching(
                                previewCoordinator: self.previewCoordinator,
                                isModifierPressed: self.isSwitcherModifierKeyPressed,
                                isShiftPressed: shouldGoBackward,
                                mode: self.currentInvocationMode
                            )
                        } else {
                            // While searching, Tab walks the results: matching windows, then apps to open.
                            let coordinator = self.previewCoordinator.windowSwitcherCoordinator
                            coordinator.hasMovedSinceOpen = false
                            coordinator.initialHoverLocation = nil
                            if isShiftPressed {
                                coordinator.cycleBackward()
                            } else {
                                coordinator.cycleForward()
                            }
                        }
                    } else {
                        self.previewCoordinator.navigateWithArrowKey(direction: .right)
                    }
                })
            }

            switch keyCode {
            case Int64(kVK_LeftArrow), Int64(kVK_RightArrow), Int64(kVK_UpArrow), Int64(kVK_DownArrow):
                if Defaults[.passArrowsThroughToSystem], flags.contains(.maskControl) {
                    return (false, nil)
                }
                let dir: ArrowDirection = switch keyCode {
                case Int64(kVK_LeftArrow):
                    .left
                case Int64(kVK_RightArrow):
                    .right
                case Int64(kVK_UpArrow):
                    .up
                default:
                    .down
                }
                return (true, { @MainActor in
                    self.previewCoordinator.navigateWithArrowKey(direction: dir)
                })
            case Int64(kVK_ANSI_H), Int64(kVK_ANSI_J), Int64(kVK_ANSI_K), Int64(kVK_ANSI_L):
                if Defaults[.enableVimMotions],
                   !snapshot.isSearchFocused,
                   allowsVimMotionNavigation(flags: flags, keyBoardShortcutSaved: sessionKeybind())
                {
                    let dir: ArrowDirection = switch keyCode {
                    case Int64(kVK_ANSI_H): .left
                    case Int64(kVK_ANSI_L): .right
                    case Int64(kVK_ANSI_K): .up
                    default: .down
                    }
                    return (true, { @MainActor in
                        self.previewCoordinator.navigateWithArrowKey(direction: dir)
                    })
                }
            case Int64(Defaults[.windowSwitcherSelectionKeyCode]), Int64(kVK_Return), Int64(kVK_ANSI_KeypadEnter):
                if previewCoordinator.windowSwitcherCoordinator.currIndex >= 0 {
                    return (true, makeEnterSelectionTask())
                }
            default:
                break
            }
        }

        if previewIsCurrentlyVisible,
           previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive || switcherSessionActive,
           SearchBarDisplayMode.current.isEnabled,
           keyCode == Int64(Defaults[.searchTriggerKey]),
           !snapshot.isSearchFocused
        {
            return (true, { @MainActor in
                self.latchSessionToStayOpenAndFocusSearch()
            })
        }
        if previewIsCurrentlyVisible,
           previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive,
           SearchBarDisplayMode.current.isEnabled,
           !snapshot.isSearchFocused
        {
            if keyCode == Int64(kVK_Delete), Self.allowsFallbackSearchTyping(flags: flags) {
                return (true, { @MainActor in
                    var query = self.previewCoordinator.windowSwitcherCoordinator.searchQuery
                    if !query.isEmpty {
                        query.removeLast()
                        self.previewCoordinator.windowSwitcherCoordinator.searchQuery = query
                        SharedPreviewWindowCoordinator.activeInstance?.updateSearchWindow(with: query)

                        if query.isEmpty {
                            self.preventSwitcherHideOnRelease = false
                        }
                    }
                })
            }

            if Self.allowsFallbackSearchTyping(flags: flags) {
                var length = 0
                var buffer = [UniChar](repeating: 0, count: 4)
                event.keyboardGetUnicodeString(maxStringLength: buffer.count, actualStringLength: &length, unicodeString: &buffer)
                let characters = String(utf16CodeUnits: buffer, count: length)
                let filteredChars = characters.filter { char in
                    char.isLetter || char.isNumber || char.isWhitespace ||
                        ".,!?-_()[]{}@#$%^&*+=|\\:;\"'<>/~`".contains(char)
                }
                if !filteredChars.isEmpty {
                    return (true, { @MainActor in
                        self.previewCoordinator.windowSwitcherCoordinator.searchQuery.append(contentsOf: filteredChars)
                        let newQuery = self.previewCoordinator.windowSwitcherCoordinator.searchQuery
                        if !newQuery.isEmpty {
                            self.windowSwitchingCoordinator.latchToStayOpen(previewCoordinator: self.previewCoordinator)
                            self.preventSwitcherHideOnRelease = true
                            if let token = self.windowSwitchingCoordinator.sessionPhase(previewCoordinator: self.previewCoordinator).token {
                                self.stickySessionToken = token
                            }
                        }
                        SharedPreviewWindowCoordinator.activeInstance?.updateSearchWindow(with: newQuery)
                    })
                }
            }
        }

        if previewIsCurrentlyVisible,
           previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive,
           !isSwitcherModifierKeyPressed,
           !flags.hasSuperfluousModifiers(ignoring: [Self.eventFlagForKeyCode(Defaults[.switcherBackwardKeyCode]) ?? .maskShift, .maskAlphaShift, .maskNumericPad])
        {
            let retriggerMode: SwitcherInvocationMode? = if keyCode == keyBoardShortcutSaved.keyCode, keyBoardShortcutSaved.modifierFlags != 0 {
                .allWindows
            } else if let alternate = alternateShortcuts.first(where: { keyCode == $0.keybind.keyCode && $0.keybind.modifierFlags != 0 }) {
                alternate.mode
            } else {
                nil
            }
            if let retriggerMode {
                if WindowUtil.shouldIgnoreKeybindForFrontmostApp() { return (false, nil) }
                return (true, { await self.handleKeybindActivation(mode: retriggerMode) })
            }
        }

        return (false, nil)
    }

    private func isPreviewShortcutModifierHeld(_ flags: CGEventFlags) -> Bool {
        if flags.contains(.maskCommand) { return true }
        guard switcherSessionActive || previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive else { return false }
        let switcherModifiers = CGEventFlags(rawValue: UInt64(activeSessionKeybind.modifierFlags))
            .intersection([.maskAlternate, .maskControl, .maskCommand])
        return !switcherModifiers.isEmpty && flags.contains(switcherModifiers)
    }

    private func allowsVimMotionNavigation(flags: CGEventFlags, keyBoardShortcutSaved: UserKeyBind) -> Bool {
        var allowedModifiers: CGEventFlags = [.maskShift, .maskAlphaShift, .maskNumericPad]
        let saved = keyBoardShortcutSaved.modifierFlags

        if (saved & Int(CGEventFlags.maskAlternate.rawValue)) != 0 {
            allowedModifiers.insert(.maskAlternate)
        }
        if (saved & Int(CGEventFlags.maskControl.rawValue)) != 0 {
            allowedModifiers.insert(.maskControl)
        }
        if (saved & Int(CGEventFlags.maskCommand.rawValue)) != 0 {
            allowedModifiers.insert(.maskCommand)
        }
        if let backwardFlag = Self.eventFlagForKeyCode(Defaults[.switcherBackwardKeyCode]) {
            allowedModifiers.insert(backwardFlag)
        }

        let activeModifiers = flags.intersection([.maskControl, .maskCommand, .maskAlternate, .maskShift])
        return activeModifiers.subtracting(allowedModifiers).isEmpty
    }

    private func makeEnterSelectionTask() -> (() async -> Void) {
        { @MainActor in
            self.preventSwitcherHideOnRelease = false
            self.stickySessionToken = nil

            if self.previewCoordinator.isVisible, self.previewCoordinator.windowSwitcherCoordinator.windowSwitcherActive {
                self.previewCoordinator.selectAndBringToFrontCurrentWindow()
                self.windowSwitchingCoordinator.cancelSwitching(previewCoordinator: self.previewCoordinator)
                return
            }

            if let selectedWindow = self.windowSwitchingCoordinator.selectCurrentWindow(previewCoordinator: self.previewCoordinator) {
                self.previewCoordinator.hideWindow()
                selectedWindow.bringToFront()
                selectedWindow.warpMouseToCenterIfNeeded()
                if selectedWindow.isWindowlessApp, Defaults[.openNewWindowForWindowlessApps] {
                    WindowUtil.activateAndOpenNewWindow(app: selectedWindow.app)
                }
            } else {
                self.previewCoordinator.selectAndBringToFrontCurrentWindow()
            }
        }
    }

    @MainActor
    private func handleKeybindActivation(
        mode: SwitcherInvocationMode = .allWindows,
        isModifierPressed: Bool? = nil,
        isShiftPressed: Bool? = nil
    ) {
        guard Defaults[.enableWindowSwitcher] else { return }
        // The keyboard takes over: lifting trackpad fingers no longer selects.
        let tookOverTrackpadSession = trackpadOwnedSessionToken != nil
        trackpadOwnedSessionToken = nil
        windowStashedByShortcut = nil
        hasProcessedModifierRelease = false
        currentInvocationMode = mode
        let modifierPressedForActivation = isModifierPressed ?? isSwitcherModifierKeyPressed
        let shiftPressedForActivation = isShiftPressed ?? isShiftKeyPressedGeneral
        if modifierPressedForActivation {
            isSwitcherModifierKeyPressed = true
        }
        isShiftKeyPressedGeneral = shiftPressedForActivation
        let persistence = SwitcherSessionPersistence.forKeyboardTrigger(
            preventSwitcherHide: Defaults[.preventSwitcherHide]
        )
        if tookOverTrackpadSession, persistence == .stayOpen {
            windowSwitchingCoordinator.latchToStayOpen(previewCoordinator: previewCoordinator)
        }
        Task { @MainActor in
            await windowSwitchingCoordinator.handleWindowSwitching(
                previewCoordinator: previewCoordinator,
                isModifierPressed: modifierPressedForActivation,
                isShiftPressed: shiftPressedForActivation,
                mode: mode,
                persistence: persistence
            )
        }
    }

    /// Returns the action for a Cmd+key shortcut if the keyCode matches any configured shortcut
    private func getActionForCmdShortcut(keyCode: Int64) -> WindowAction? {
        let shortcut1Key = Defaults[.cmdShortcut1Key]
        let shortcut2Key = Defaults[.cmdShortcut2Key]
        let shortcut3Key = Defaults[.cmdShortcut3Key]

        switch keyCode {
        case Int64(shortcut1Key):
            let action = Defaults[.cmdShortcut1Action]
            return action != .none ? action : nil
        case Int64(shortcut2Key):
            let action = Defaults[.cmdShortcut2Action]
            return action != .none ? action : nil
        case Int64(shortcut3Key):
            let action = Defaults[.cmdShortcut3Action]
            return action != .none ? action : nil
        default:
            return nil
        }
    }
}

/// Re-enables a disabled event tap and returns a passthrough result, or nil if the event type is not tap-disabled.
func reEnableIfNeeded(tap: CFMachPort?, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
    guard type == .tapDisabledByTimeout || type == .tapDisabledByUserInput else { return nil }
    if let tap {
        CGEvent.tapEnable(tap: tap, enable: true)
    }
    return Unmanaged.passUnretained(event)
}

extension CGEventFlags {
    func hasSuperfluousModifiers(ignoring: CGEventFlags = []) -> Bool {
        let significantModifiers: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
        let relevantToCheck = significantModifiers.subtracting(ignoring)
        return !intersection(relevantToCheck).isEmpty
    }
}
