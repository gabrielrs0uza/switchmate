import Defaults
import SwiftUI

enum ArrowDirection {
    case left, right, up, down
}

/// The window switcher panel: owns the on-screen presentation, its search field and the
/// keyboard-driven selection actions.
final class SharedPreviewWindowCoordinator: NSPanel {
    weak static var activeInstance: SharedPreviewWindowCoordinator?

    let windowSwitcherCoordinator = PreviewStateCoordinator()
    private var searchWindow: SearchWindow?
    private var onWindowTap: (() -> Void)?
    /// Wired by `KeybindHelper` so the top-bar Mission Control button uses the exact same clean
    /// dismiss-and-launch sequence as `⌘↑` and trackpad escalation.
    var onOpenMissionControl: (() -> Void)?
    private var panelAnchor: (screen: NSScreen, origin: (CGSize) -> CGPoint)?
    private(set) var currentSessionPersistence: SwitcherSessionPersistence = .holdToSwitch

    private(set) var hasScreenRecordingPermission: Bool = PermissionsChecker.hasScreenRecordingPermission()

    struct TapSnapshot {
        var isVisible = false
        var frame: CGRect = .zero
        var searchFrame: CGRect?
        var isSearchFocused = false
    }

    private let tapSnapshotLock = NSLock()
    private var currentTapSnapshot = TapSnapshot()

    /// Window state for event tap callbacks, which run off the main thread.
    var tapSnapshot: TapSnapshot {
        tapSnapshotLock.lock()
        defer { tapSnapshotLock.unlock() }
        return currentTapSnapshot
    }

    @objc private func publishTapSnapshot() {
        let snapshot = TapSnapshot(
            isVisible: isVisible,
            frame: frame,
            searchFrame: searchWindowFrame,
            isSearchFocused: isSearchWindowFocused
        )
        let topLeft = ScreenCoordinates.cgPointFromNSPoint(CGPoint(x: frame.minX, y: frame.maxY), forScreen: screen)
        BackgroundScrollSuppressor.shared.setPanelFrame(isVisible ? CGRect(origin: topLeft, size: frame.size) : nil)
        tapSnapshotLock.lock()
        currentTapSnapshot = snapshot
        tapSnapshotLock.unlock()
    }

    init() {
        let styleMask: NSWindow.StyleMask = [.nonactivatingPanel, .fullSizeContentView, .borderless]
        super.init(contentRect: .zero, styleMask: styleMask, backing: .buffered, defer: false)
        SharedPreviewWindowCoordinator.activeInstance = self
        setupWindow()
        setupSearchWindow()
        setupFrameRefreshObserver()
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didExposeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(publishTapSnapshot), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(panelDidResize), name: NSWindow.didResizeNotification, object: self)
    }

    deinit {
        if SharedPreviewWindowCoordinator.activeInstance === self {
            SharedPreviewWindowCoordinator.activeInstance = nil
        }
    }

    private func setupWindow() {
        level = Defaults[.raisedWindowLevel] ? .statusBar : .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = false
        collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
    }

    private func setupSearchWindow() {
        if searchWindow == nil {
            searchWindow = SearchWindow(
                previewCoordinator: windowSwitcherCoordinator,
                onOpenMissionControl: { [weak self] in
                    self?.triggerMissionControlFromTopBar()
                }
            )
        }
    }

    private func triggerMissionControlFromTopBar() {
        if let onOpenMissionControl {
            onOpenMissionControl()
        } else {
            MissionControlLauncher.open {
                self.hideWindow()
            }
        }
    }

    private func topBarConfiguration(
        isSearchRevealed: Bool = false,
        isSearchFocused: Bool? = nil,
        hasQuery: Bool? = nil
    ) -> SwitcherTopBarConfiguration {
        SwitcherTopBarConfiguration.resolve(
            persistence: currentSessionPersistence,
            searchDisplayMode: SearchBarDisplayMode.current,
            isSearchRevealed: isSearchRevealed,
            isSearchFocused: isSearchFocused ?? (searchWindow?.isFocused ?? false),
            hasQuery: hasQuery ?? windowSwitcherCoordinator.hasActiveSearch,
            showsSpaceFilter: windowSwitcherCoordinator.scopedHasMultipleSpaces,
            showMissionControlButton: Defaults[.showMissionControlButton]
        )
    }

    private func setupFrameRefreshObserver() {
        windowSwitcherCoordinator.onFrameRefreshNeeded = { [weak self] in
            self?.refreshPanelFrameToFitContent()
        }
    }

    // MARK: - Search

    func setSessionPersistence(_ persistence: SwitcherSessionPersistence) {
        currentSessionPersistence = persistence
    }

    func updateSearchWindow(with text: String) {
        let mode = SearchBarDisplayMode.current
        guard mode.isEnabled else { return }
        if searchWindow == nil { setupSearchWindow() }
        guard let searchWindow else { return }
        if !text.isEmpty, isSwitcherPresented {
            let config = topBarConfiguration(
                isSearchRevealed: true,
                isSearchFocused: searchWindow.isFocused,
                hasQuery: true
            )
            searchWindow.configureTopBar(config)
            if !searchWindow.isVisible {
                searchWindow.showSearch(relativeTo: self, animated: true)
                publishTapSnapshot()
            } else {
                searchWindow.showSearch(relativeTo: self, animated: false)
                publishTapSnapshot()
            }
        }
        if !searchWindow.isFocused {
            searchWindow.updateSearchText(text)
        }
    }

    func focusSearchWindow(animated: Bool = false) {
        let mode = SearchBarDisplayMode.current
        guard mode.isEnabled else { return }
        if searchWindow == nil { setupSearchWindow() }
        guard let searchWindow else { return }
        let config = topBarConfiguration(
            isSearchRevealed: true,
            isSearchFocused: true,
            hasQuery: windowSwitcherCoordinator.hasActiveSearch
        )
        searchWindow.configureTopBar(config)
        searchWindow.showSearch(relativeTo: self, animated: animated)
        searchWindow.focusSearchField()
        publishTapSnapshot()
    }

    var isSearchWindowFocused: Bool {
        searchWindow?.isFocused ?? false
    }

    var searchWindowFrame: NSRect? {
        guard let searchWindow, searchWindow.isVisible else { return nil }
        return searchWindow.frame
    }

    // MARK: - Presentation

    /// Whether the switcher is on screen for the user.
    var isSwitcherPresented: Bool {
        isVisible && windowSwitcherCoordinator.windowSwitcherActive
    }

    /// Presents the switcher with the given windows, centered on `screen`.
    @MainActor
    func showSwitcher(
        windows: [WindowInfo],
        on screen: NSScreen?,
        initialIndex: Int?,
        persistence: SwitcherSessionPersistence = .holdToSwitch,
        allowEmpty: Bool = false,
        onWindowTap: (() -> Void)?
    ) {
        let renderStartTime = CFAbsoluteTimeGetCurrent()
        DebugLogger.log("PreviewRender", details: "showSwitcher called: \(windows.count) windows")

        guard (!windows.isEmpty || allowEmpty),
              let screen = screen ?? NSScreen.main ?? NSScreen.screens.first
        else { return }

        currentSessionPersistence = persistence
        windowSwitcherCoordinator.allowsEmptyPresentation = allowEmpty
        windowSwitcherCoordinator.setWindows(windows, bestGuessMonitor: screen)

        if let initialIndex {
            windowSwitcherCoordinator.setIndex(to: initialIndex, shouldScroll: false)
        } else {
            windowSwitcherCoordinator.currIndex = -1
        }

        self.onWindowTap = onWindowTap
        updateContentViewSizeAndPosition(screen: screen, renderStartTime: renderStartTime)
    }

    /// Hides the switcher without focusing any window. Safe to call when nothing is shown.
    func hideWindow() {
        guard isVisible else { return }

        DragPreviewCoordinator.shared.endDragging()
        searchWindow?.hideSearch()

        if let currentContent = contentView {
            currentContent.removeFromSuperview()
        }
        contentView = nil
        onWindowTap = nil
        panelAnchor = nil
        currentSessionPersistence = .holdToSwitch

        if let currentScreen = NSScreen.main ?? NSScreen.screens.first {
            windowSwitcherCoordinator.setWindows([], bestGuessMonitor: currentScreen)
        }
        windowSwitcherCoordinator.setShowing(false)
        // A hidden switcher has no session left to cycle or select from.
        windowSwitcherCoordinator.deactivateKeybindSession()

        // Every way of closing the switcher ends here, so this is the single dismiss feedback.
        SwitcherHapticsManager.shared.switcherWillDismiss()
        orderOut(nil)
        publishTapSnapshot()
    }

    /// Refreshes the panel frame to match SwiftUI content's intrinsic size after window count changes.
    @MainActor
    private func refreshPanelFrameToFitContent() {
        guard let hostingView = contentView else { return }

        hostingView.layoutSubtreeIfNeeded()

        guard let panelAnchor else { return }
        let visibleFrame = panelAnchor.screen.visibleFrame
        let fittingSize = hostingView.fittingSize
        let newSize = CGSize(width: min(fittingSize.width, visibleFrame.width), height: min(fittingSize.height, visibleFrame.height))
        guard let newOrigin = anchoredOrigin(for: newSize) else { return }
        let targetFrame = CGRect(origin: newOrigin, size: newSize)
        guard targetFrame != frame else { return }

        let searchFrame = searchWindow.flatMap { $0.isVisible ? $0.targetFrame(relativeTo: targetFrame, on: self.screen ?? panelAnchor.screen) : nil }
        animateWithUserPreference {
            self.animator().setFrame(targetFrame, display: true)
            if let searchFrame { self.searchWindow?.animator().setFrame(searchFrame, display: true) }
        }
    }

    private func anchoredOrigin(for size: CGSize) -> CGPoint? {
        guard let panelAnchor else { return nil }
        let screenFrame = panelAnchor.screen.frame
        var origin = panelAnchor.origin(size)
        origin.x = max(screenFrame.minX, min(origin.x, screenFrame.maxX - size.width))
        origin.y = max(screenFrame.minY, min(origin.y, screenFrame.maxY - size.height))
        return origin
    }

    @objc private func panelDidResize() {
        guard let origin = anchoredOrigin(for: frame.size),
              abs(origin.x - frame.minX) > 0.5 || abs(origin.y - frame.minY) > 0.5
        else { return }
        setFrameOrigin(origin)
        if let searchWindow, searchWindow.isVisible {
            searchWindow.showSearch(relativeTo: self)
        }
    }

    @MainActor
    private func updateContentViewSizeAndPosition(screen: NSScreen, renderStartTime: CFAbsoluteTime) {
        func elapsedMilliseconds() -> String {
            String(format: "%.1f", (CFAbsoluteTimeGetCurrent() - renderStartTime) * 1000)
        }
        DebugLogger.log("PreviewRender", details: "updateContentView start (+\(elapsedMilliseconds())ms)")

        windowSwitcherCoordinator.setShowing(true)

        let hoverView = WindowPreviewHoverContainer(
            onWindowTap: onWindowTap,
            bestGuessMonitor: screen,
            windowSwitcherCoordinator: windowSwitcherCoordinator,
            mockPreviewActive: false,
            hasScreenRecordingPermission: hasScreenRecordingPermission
        )
        let newHostingView = NSHostingView(rootView: hoverView)

        if let oldContentView = contentView {
            oldContentView.removeFromSuperview()
        }
        contentView = newHostingView

        let expectedContentSize = windowSwitcherCoordinator.expectedContentSize
        let targetSize: CGSize
        if windowSwitcherCoordinator.expectedContentSizeIsExact, expectedContentSize != .zero {
            targetSize = expectedContentSize
            DebugLogger.log("PreviewRender", details: "using predicted size, fittingSize skipped: \(targetSize) (+\(elapsedMilliseconds())ms)")
        } else {
            let fittingSize = newHostingView.fittingSize
            DebugLogger.log("PreviewRender", details: "fittingSize done: \(fittingSize) (+\(elapsedMilliseconds())ms)")

            targetSize = expectedContentSize == .zero
                ? fittingSize
                : CGSize(
                    width: max(fittingSize.width, expectedContentSize.width),
                    height: max(fittingSize.height, expectedContentSize.height)
                )
        }
        let panelSize = CGSize(
            width: min(targetSize.width, screen.visibleFrame.width),
            height: min(targetSize.height, screen.visibleFrame.height)
        )

        let origin: (CGSize) -> CGPoint = { [unowned self] in centerWindowOnScreen(size: $0, screen: screen) }
        let finalFrame = CGRect(origin: origin(panelSize), size: panelSize)

        panelAnchor = nil
        applyWindowFrame(finalFrame)
        panelAnchor = (screen, origin)

        DebugLogger.log("PreviewRender", details: "window frame applied, render complete (+\(elapsedMilliseconds())ms)")

        // Now that the main panel has a valid frame, position the top bar (search, Desktop filter,
        // and/or Mission Control button) when any top-bar element is active for this session.
        let initialConfig = topBarConfiguration()
        if initialConfig.hasVisibleContent {
            DispatchQueue.main.async { [weak self] in
                guard let self, isSwitcherPresented else { return }
                let activeConfig = topBarConfiguration()
                guard activeConfig.hasVisibleContent else {
                    searchWindow?.hideSearch()
                    publishTapSnapshot()
                    return
                }
                if searchWindow == nil { setupSearchWindow() }
                searchWindow?.configureTopBar(activeConfig)
                searchWindow?.showSearch(relativeTo: self)
                publishTapSnapshot()
            }
        } else {
            searchWindow?.hideSearch()
            publishTapSnapshot()
        }
    }

    private func centerWindowOnScreen(size: CGSize, screen: NSScreen) -> CGPoint {
        let switcherOffsetConfigured = Defaults[.enableShiftWindowSwitcherPlacement]

        let horizontalOffset = switcherOffsetConfigured ? screen.frame.width * (Defaults[.windowSwitcherHorizontalOffsetPercent] / 100.0) : 0
        let verticalOffset = switcherOffsetConfigured ? screen.frame.height * (Defaults[.windowSwitcherVerticalOffsetPercent] / 100.0) : 0

        let xPosition = screen.frame.midX - (size.width / 2) + horizontalOffset
        let yPosition: CGFloat = if switcherOffsetConfigured, Defaults[.windowSwitcherAnchorToTop] {
            // Anchor from top: start at top of screen and apply offset downward (negative offset moves down)
            screen.frame.maxY - size.height + verticalOffset
        } else {
            // Center vertically with offset
            screen.frame.midY - (size.height / 2) + verticalOffset
        }

        return CGPoint(x: xPosition, y: yPosition)
    }

    @MainActor
    private func applyWindowFrame(_ frame: CGRect) {
        setFrame(frame, display: true)
        alphaValue = 1.0
        makeKeyAndOrderFront(nil)
        publishTapSnapshot()
        // The one place the switcher becomes visible, so this is the single open feedback.
        SwitcherHapticsManager.shared.switcherDidPresent()
    }

    // MARK: - Selection

    @MainActor
    func selectAndBringToFrontCurrentWindow() {
        let coordinator = windowSwitcherCoordinator
        let currentIndex = coordinator.currIndex

        if let app = coordinator.getCurrentLaunchableApp() {
            hideWindow()
            coordinator.installedAppIndex.launch(app)
            return
        }

        guard currentIndex >= 0, currentIndex < coordinator.windows.count else {
            hideWindow()
            return
        }

        let selectedWindow = coordinator.windows[currentIndex]
        selectedWindow.bringToFront()
        selectedWindow.warpMouseToCenterIfNeeded()

        if selectedWindow.isWindowlessApp, Defaults[.openNewWindowForWindowlessApps] {
            WindowUtil.activateAndOpenNewWindow(app: selectedWindow.app)
        }

        hideWindow()
    }

    @MainActor
    func navigateWithArrowKey(direction: ArrowDirection) {
        let coordinator = windowSwitcherCoordinator
        guard coordinator.totalItemCount > 0 else { return }

        coordinator.hasMovedSinceOpen = false
        coordinator.initialHoverLocation = nil

        coordinator.performSelectionStep {
            let visibleCount = coordinator.matchingWindowIndices().count
            let layout = WindowSwitcherLayout.current(
                hasScreenRecordingPermission: hasScreenRecordingPermission,
                windowCount: visibleCount
            )
            let isListViewMode = layout == .compactList

            // Handle list view navigation (up/down only, with filtering support)
            if isListViewMode {
                let filteredIndices = coordinator.filteredWindowIndices()
                let indicesToUse = coordinator.hasActiveFilter ? filteredIndices : Array(coordinator.windows.indices)
                guard !indicesToUse.isEmpty else { return }

                let currentPos = indicesToUse.firstIndex(of: coordinator.currIndex) ?? 0
                let newPos: Int = switch direction {
                case .up, .left:
                    currentPos > 0 ? currentPos - 1 : indicesToUse.count - 1
                case .down, .right:
                    (currentPos + 1) % indicesToUse.count
                }
                coordinator.setIndex(to: indicesToUse[newPos])
                return
            }

            // Handle filtered navigation when search or Space filter is active
            if coordinator.hasActiveFilter {
                coordinator.navigateFiltered(direction: direction)
                return
            }

            if coordinator.currIndex < 0 {
                coordinator.setIndex(to: 0)
                return
            }

            let newIndex = WindowPreviewHoverContainer.navigateWindowSwitcher(
                from: coordinator.currIndex,
                direction: direction,
                totalItems: coordinator.windows.count
            )
            coordinator.setIndex(to: newIndex)
        }
    }

    @MainActor
    @discardableResult
    func performActionOnCurrentWindow(action: WindowAction) -> Bool {
        let coordinator = windowSwitcherCoordinator
        // Window shortcuts have nothing to act on for an app that isn't open yet.
        if coordinator.getCurrentLaunchableApp() != nil { return true }
        guard coordinator.currIndex >= 0, coordinator.currIndex < coordinator.windows.count else {
            return false
        }

        let window = coordinator.windows[coordinator.currIndex]
        let originalIndex = coordinator.currIndex

        let result = action.perform(on: window)

        switch result {
        case .dismissed:
            hideWindow()
            return false
        case let .windowUpdated(updatedWindow):
            coordinator.updateWindow(at: originalIndex, with: updatedWindow)
        case .windowRemoved:
            coordinator.handleCardAction(.close, at: originalIndex)
        case .appWindowsRemoved:
            coordinator.handleCardAction(.quit, at: originalIndex)
        case .noChange:
            break
        }
        return true
    }
}
