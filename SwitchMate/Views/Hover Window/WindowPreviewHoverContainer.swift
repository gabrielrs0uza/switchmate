import AppKit
import Defaults
import ScreenCaptureKit
import SwiftUI

enum FlowItem: Hashable, Identifiable {
    case window(Int)
    /// An installed app offered by search. The path keeps cards apart when the results change.
    case launchableApp(Int, path: String)

    var id: String {
        switch self {
        case let .window(index):
            "window-\(index)"
        case let .launchableApp(index, path):
            "app-\(index)-\(path)"
        }
    }

    /// The selection index this card stands for.
    var selectionIndex: Int {
        switch self {
        case let .window(index), let .launchableApp(index, _):
            index
        }
    }
}

class MockPreviewWindow: WindowPropertiesProviding {
    var windowID: CGWindowID
    var frame: CGRect
    var title: String?
    var owningApplicationBundleIdentifier: String?
    var owningApplicationProcessID: pid_t?
    var isOnScreen: Bool
    var windowLayer: Int

    init(windowID: CGWindowID, frame: CGRect, title: String?, owningApplicationBundleIdentifier: String?, owningApplicationProcessID: pid_t?, isOnScreen: Bool, windowLayer: Int) {
        self.windowID = windowID
        self.frame = frame
        self.title = title
        self.owningApplicationBundleIdentifier = owningApplicationBundleIdentifier
        self.owningApplicationProcessID = owningApplicationProcessID
        self.isOnScreen = isOnScreen
        self.windowLayer = windowLayer
    }
}

/// Observes selection in isolation so index changes re-evaluate only the wrapped card, not the container body.
private struct SelectionReader<Content: View>: View {
    @ObservedObject var selection: SwitcherSelectionState
    @ViewBuilder let content: (Int) -> Content

    var body: some View {
        content(selection.currIndex)
    }
}

struct WindowPreviewHoverContainer: View {
    let onWindowTap: (() -> Void)?
    let bestGuessMonitor: NSScreen
    var mockPreviewActive: Bool
    let hasScreenRecordingPermission: Bool

    @ObservedObject var previewStateCoordinator: PreviewStateCoordinator

    @Default(.uniformCardRadius) var uniformCardRadius
    @Default(.switcherMaxRows) var switcherMaxRows
    @Default(.enableMouseHoverInSwitcher) var enableMouseHoverInSwitcher
    @Default(.mouseHoverAutoScrollSpeed) var mouseHoverAutoScrollSpeed
    @Default(.windowSwitcherLivePreviewScope) var windowSwitcherLivePreviewScope
    @Default(.enableLivePreview) var enableLivePreview
    @Default(.enableLivePreviewForWindowSwitcher) var enableLivePreviewForWindowSwitcher

    /// 0 disables compact mode; otherwise it applies once the window count reaches the threshold.
    @Default(.windowSwitcherCompactThreshold) var windowSwitcherCompactThreshold
    @Default(.disableImagePreview) var disableImagePreview
    @Default(.windowSwitcherLayout) var windowSwitcherLayout
    @Default(.previewWidth) var previewWidth
    @Default(.compactListWidth) var compactListWidth

    @State private var draggedWindowIndex: Int? = nil
    @State private var edgeScrollTimer: Timer?
    @State private var edgeScrollDirection: CGFloat = 0
    @State private var cachedScrollView: CardGridScrollView.ContainerView?
    @State private var edgeScrollHoverSize: CGSize = .zero
    @State private var scrolledFromStart = false
    @State private var dynamicFadeEnabled = false
    @State private var cachedAppearance: PreviewAppearanceSettings? = nil
    @State private var backgroundAppearance: BackgroundAppearance = .resolve()

    init(onWindowTap: (() -> Void)?,
         bestGuessMonitor: NSScreen,
         windowSwitcherCoordinator: PreviewStateCoordinator,
         mockPreviewActive: Bool,
         hasScreenRecordingPermission: Bool)
    {
        self.onWindowTap = onWindowTap
        self.bestGuessMonitor = bestGuessMonitor
        previewStateCoordinator = windowSwitcherCoordinator
        self.mockPreviewActive = mockPreviewActive
        self.hasScreenRecordingPermission = hasScreenRecordingPermission
    }

    /// The layout being drawn. The settings preview shows the chosen layout as is, since its mock windows always have images.
    private var resolvedLayout: WindowSwitcherLayout {
        if mockPreviewActive { return windowSwitcherLayout }
        return windowSwitcherLayout.resolved(
            disableImagePreview: disableImagePreview,
            hasScreenRecordingPermission: hasScreenRecordingPermission,
            compactThreshold: windowSwitcherCompactThreshold,
            windowCount: previewStateCoordinator.matchingWindowIndices().count
        )
    }

    private var shouldUseCompactMode: Bool {
        resolvedLayout == .compactList
    }

    private func handleHoverIndexChange(_ hoveredIndex: Int?, _ location: CGPoint?) {
        guard enableMouseHoverInSwitcher else { return }
        guard let hoveredIndex else {
            SwitcherHapticsManager.shared.cancelPendingHoverFeedback()
            return
        }
        guard hoveredIndex != previewStateCoordinator.currIndex else { return }

        if !previewStateCoordinator.hasMovedSinceOpen {
            let screenLocation = NSEvent.mouseLocation

            if previewStateCoordinator.initialHoverLocation == nil {
                previewStateCoordinator.initialHoverLocation = screenLocation
                return
            }

            if let initial = previewStateCoordinator.initialHoverLocation {
                let distance = hypot(screenLocation.x - initial.x, screenLocation.y - initial.y)
                if distance > 1 {
                    previewStateCoordinator.hasMovedSinceOpen = true
                } else {
                    return
                }
            }
        }

        previewStateCoordinator.setIndex(to: hoveredIndex, shouldScroll: false)
        requestHoverFeedback(for: hoveredIndex)
    }

    private func handleDragHoverIndexChange(_ hoveredIndex: Int?) {
        guard enableMouseHoverInSwitcher else { return }
        guard let hoveredIndex else {
            SwitcherHapticsManager.shared.cancelPendingHoverFeedback()
            return
        }
        guard hoveredIndex != previewStateCoordinator.currIndex else { return }

        if !previewStateCoordinator.hasMovedSinceOpen,
           let initial = previewStateCoordinator.initialHoverLocation
        {
            let screenLocation = NSEvent.mouseLocation
            let distance = hypot(screenLocation.x - initial.x, screenLocation.y - initial.y)
            guard distance > 1 else { return }
            previewStateCoordinator.hasMovedSinceOpen = true
        }

        previewStateCoordinator.setIndex(to: hoveredIndex, shouldScroll: false)
        requestHoverFeedback(for: hoveredIndex)
    }

    /// The selection is already applied; only the haptic waits for the pointer to settle.
    private func requestHoverFeedback(for index: Int) {
        guard !mockPreviewActive, let key = previewStateCoordinator.selectionKey(at: index) else { return }
        let coordinator = previewStateCoordinator
        SwitcherHapticsManager.shared.hoverDidSelect(key) {
            coordinator.windowSwitcherActive && coordinator.currentSelectionKey == key
        }
    }

    private var radii: CardRadius.Resolved {
        cachedAppearance?.radii ?? .current()
    }

    var body: some View {
        BaseHoverContainer(
            bestGuessMonitor: bestGuessMonitor,
            mockPreviewActive: mockPreviewActive,
            content: { windowGridContent() },
            backgroundAppearance: backgroundAppearance,
            cornerRadius: radii.container
        )
        .onAppear {
            // The settings mock is not a panel: it must not stop or extend real streams.
            if !mockPreviewActive, Defaults[.enableLivePreview], Defaults[.livePreviewStreamKeepAlive] != 0 {
                LiveCaptureManager.shared.panelOpened()
            }
            if #available(macOS 15.0, *) {
                dynamicFadeEnabled = true
            }
        }
        .onDisappear {
            if !mockPreviewActive, Defaults[.enableLivePreview], Defaults[.livePreviewStreamKeepAlive] != 0 {
                Task { await LiveCaptureManager.shared.panelClosed() }
            }
        }
        .onChange(of: previewStateCoordinator.windowSwitcherActive) { isActive in
            if !isActive {
                previewStateCoordinator.searchQuery = ""
                stopEdgeScroll()
            }
        }
        .task(id: previewStateCoordinator.windowSwitcherActive) {
            let keys = PreviewAppearanceSettings.observedKeys + BackgroundAppearance.observedKeys
            for await _ in Defaults.updates(keys, initial: true) {
                let updated = PreviewAppearanceSettings.resolve()
                if updated != cachedAppearance { cachedAppearance = updated }
                let updatedBg = BackgroundAppearance.resolve()
                if updatedBg != backgroundAppearance { backgroundAppearance = updatedBg }
            }
        }
    }

    @ViewBuilder
    private func windowGridContent() -> some View {
        let calculatedMaxDimension = previewStateCoordinator.dimensionState.overallMaxPreviewDimension
        let calculatedDimensionsMap = previewStateCoordinator.dimensionState.windowDimensionsMap
        let scrollAxis: Axis.Set = if shouldUseCompactMode {
            .vertical
        } else {
            Defaults[.windowSwitcherScrollDirection] == .horizontal ? .horizontal : .vertical
        }

        buildFlowStack(
            scrollAxis: scrollAxis,
            currentMaxDimensionForPreviews: calculatedMaxDimension,
            currentDimensionsMapForPreviews: calculatedDimensionsMap
        )
        .fadeOnEdges(axis: scrollAxis == .horizontal ? .horizontal : .vertical, fadeLength: 20, disableLeading: dynamicFadeEnabled && !scrolledFromStart)
        .measure($edgeScrollHoverSize)
        .onContinuousHover { phase in
            guard enableMouseHoverInSwitcher, previewStateCoordinator.windowSwitcherActive else { return }

            switch phase {
            case let .active(location):
                handleEdgeScrollHover(at: location)
            case .ended:
                stopEdgeScroll()
                if !mockPreviewActive {
                    SwitcherHapticsManager.shared.cancelPendingHoverFeedback()
                }
            }
        }
    }

    private func handleWindowDrop(at location: CGPoint, for index: Int) {
        guard index < previewStateCoordinator.windows.count else { return }
        let window = previewStateCoordinator.windows[index]
        guard !window.isWindowlessApp else { return }

        let currentScreen = NSScreen.screenFromQuartzPoint(location)
        let globalLocation = ScreenCoordinates.cgPointFromNSPoint(location, forScreen: currentScreen)
        window.moveToCurrentManagedSpace(mouseLocation: location)

        let finalPosition = CGPoint(
            x: globalLocation.x,
            y: globalLocation.y
        )

        if let positionValue = AXValue.from(point: finalPosition) {
            try? window.axElement.setAttribute(kAXPositionAttribute, positionValue)
            WindowUtil.updateCachedWindowState(
                window,
                screenIdentifier: .some(currentScreen.uniqueIdentifier())
            )
            window.bringToFront()
            onWindowTap?()
        }
    }

    @ViewBuilder
    private func buildFlowStack(
        scrollAxis: Axis.Set,
        currentMaxDimensionForPreviews: CGPoint,
        currentDimensionsMapForPreviews: [Int: WindowDimensions]
    ) -> some View {
        let cachedFilteredIndices = filteredWindowIndices()
        let appearance = cachedAppearance ?? PreviewAppearanceSettings.resolve()
        if shouldShowNoResultsView() {
            noResultsView()
                .globalPadding(20)
                .padding(2)
        } else if shouldShowEmptyDesktopView() {
            if #available(macOS 15.0, *) {
                emptyDesktopView()
                    .allowsWindowActivationEvents(true)
                    .globalPadding(20)
                    .padding(2)
            } else {
                emptyDesktopView()
                    .globalPadding(20)
                    .padding(2)
            }
        } else {
            let lines: [[FlowItem]] = shouldUseCompactMode
                ? createFlowItems(filteredIndices: cachedFilteredIndices).map { [$0] }
                : createChunkedItems(filteredIndices: cachedFilteredIndices)
            let layout = CardGridScrollView.Layout(
                lines: lines,
                isHorizontal: true,
                scrollsVertically: scrollAxis == .vertical,
                centerLines: appearance.allowDynamicImageSizing && resolvedLayout == .thumbnails,
                spacing: WindowPreviewHoverContainer.cardSpacing(for: resolvedLayout),
                inset: 20 * appearance.globalPaddingMultiplier,
                dimensions: currentDimensionsMapForPreviews,
                appearance: appearance,
                compact: shouldUseCompactMode
            )
            CardGridScrollView(
                layout: layout,
                contentKey: previewStateCoordinator.windows.map(\.viewSnapshot),
                coordinator: previewStateCoordinator,
                scrolledFromStart: $scrolledFromStart,
                isInteractive: !mockPreviewActive,
                makeCard: { item in
                    AnyView(buildFlowItem(
                        item: item,
                        currentDimensionsMapForPreviews: currentDimensionsMapForPreviews,
                        appearance: appearance
                    ))
                }
            )
            .padding(2)
        }
    }

    private func startEdgeScroll(direction: CGFloat) {
        edgeScrollDirection = direction
        guard edgeScrollTimer == nil else { return }

        if cachedScrollView == nil || cachedScrollView?.window == nil {
            if let window = NSApp.windows.first(where: { $0.isVisible && $0.title.isEmpty }) {
                cachedScrollView = findScrollView(in: window.contentView)
            }
        }

        edgeScrollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { _ in
            scrollAtEdge()
        }
    }

    private func scrollAtEdge() {
        cachedScrollView?.scrollBy(mouseHoverAutoScrollSpeed * edgeScrollDirection)
    }

    private func stopEdgeScroll() {
        edgeScrollTimer?.invalidate()
        edgeScrollTimer = nil
        edgeScrollDirection = 0
        cachedScrollView = nil
    }

    private func findScrollView(in view: NSView?) -> CardGridScrollView.ContainerView? {
        guard let view else { return nil }
        if let container = view as? CardGridScrollView.ContainerView {
            return container
        }
        for subview in view.subviews {
            if let found = findScrollView(in: subview) {
                return found
            }
        }
        return nil
    }

    private func handleEdgeScrollHover(at location: CGPoint) {
        let edgeSize: CGFloat = 50
        let toolbarExclusion: CGFloat = 46
        let appearance = cachedAppearance ?? PreviewAppearanceSettings.resolve()
        let topExclusion = appearance.controlPosition.showsOnTop ? toolbarExclusion : 0
        let bottomExclusion = appearance.controlPosition.showsOnBottom ? toolbarExclusion : 0
        let width = edgeScrollHoverSize.width
        let height = edgeScrollHoverSize.height

        guard width > 0, height > 0 else {
            stopEdgeScroll()
            return
        }

        guard location.y >= topExclusion, location.y <= height - bottomExclusion else {
            stopEdgeScroll()
            return
        }

        // Cards always flow in rows, so the pointer scrolls along the configured scroll axis.
        let scrollsHorizontally = !shouldUseCompactMode && Defaults[.windowSwitcherScrollDirection] == .horizontal
        if scrollsHorizontally {
            if location.x <= edgeSize {
                startEdgeScroll(direction: -1)
            } else if location.x >= width - edgeSize {
                startEdgeScroll(direction: 1)
            } else {
                stopEdgeScroll()
            }
        } else {
            if location.y <= topExclusion + edgeSize {
                startEdgeScroll(direction: -1)
            } else if location.y >= height - bottomExclusion - edgeSize {
                startEdgeScroll(direction: 1)
            } else {
                stopEdgeScroll()
            }
        }
    }

    private func handleWindowAction(_ action: WindowAction, at index: Int) {
        guard index < previewStateCoordinator.windows.count else { return }
        let window = previewStateCoordinator.windows[index]

        let result = action.perform(on: window)

        switch result {
        case .dismissed:
            onWindowTap?()
        case let .windowUpdated(updatedWindow):
            previewStateCoordinator.updateWindow(at: index, with: updatedWindow)
        case .windowRemoved:
            previewStateCoordinator.handleCardAction(.close, at: index)
        case .appWindowsRemoved:
            previewStateCoordinator.handleCardAction(.quit, at: index)
        case .noChange:
            break
        }
    }

    private func getDimensions(for index: Int, dimensionsMap: [Int: WindowDimensions]) -> WindowDimensions? {
        dimensionsMap[index]
    }

    private func filteredWindowIndices() -> [Int] {
        previewStateCoordinator.filteredWindowIndices()
    }

    private func flowItem(for index: Int) -> FlowItem {
        if let app = previewStateCoordinator.launchableApp(at: index) {
            return .launchableApp(index, path: app.id)
        }
        return .window(index)
    }

    private func createFlowItems(filteredIndices: [Int]) -> [FlowItem] {
        filteredIndices.map(flowItem(for:))
    }

    private func createChunkedItems(filteredIndices: [Int]) -> [[FlowItem]] {
        let itemsToProcess = filteredIndices.map(flowItem(for:))

        var (maxColumns, maxRows) = WindowPreviewHoverContainer.calculateEffectiveMaxColumnsAndRows(
            bestGuessMonitor: bestGuessMonitor,
            overallMaxDimensions: WindowPreviewHoverContainer.gridCellDimensions(
                for: resolvedLayout,
                previewDimensions: previewStateCoordinator.dimensionState.overallMaxPreviewDimension
            ),
            switcherMaxRows: switcherMaxRows,
            totalItems: itemsToProcess.count
        )

        guard maxColumns > 0, maxRows > 0 else {
            return itemsToProcess.isEmpty ? [[]] : [itemsToProcess]
        }

        if mockPreviewActive {
            maxRows = 1
        }

        let chunks = WindowPreviewHoverContainer.chunkArray(
            items: itemsToProcess,
            maxColumns: maxColumns,
            maxRows: maxRows,
            fillToLimit: Defaults[.windowSwitcherScrollDirection] == .vertical
        )

        return chunks.isEmpty ? [[]] : chunks
    }

    @ViewBuilder
    private func buildFlowItem(
        item: FlowItem,
        currentDimensionsMapForPreviews: [Int: WindowDimensions],
        appearance: PreviewAppearanceSettings
    ) -> some View {
        switch item {
        case let .window(index):
            SelectionReader(selection: previewStateCoordinator.selection) { currIndex in
                windowFlowItem(
                    index: index,
                    currIndex: currIndex,
                    currentDimensionsMapForPreviews: currentDimensionsMapForPreviews,
                    appearance: appearance
                )
            }
            .id("window-\(index)")
        case let .launchableApp(index, _):
            SelectionReader(selection: previewStateCoordinator.selection) { currIndex in
                launchableAppFlowItem(index: index, currIndex: currIndex, appearance: appearance)
            }
            .id(item.id)
        }
    }

    @ViewBuilder
    private func launchableAppFlowItem(index: Int, currIndex: Int, appearance: PreviewAppearanceSettings) -> some View {
        if let app = previewStateCoordinator.launchableApp(at: index) {
            LaunchableAppPreview(
                app: app,
                icon: previewStateCoordinator.installedAppIndex.icon(for: app),
                index: index,
                style: launchableAppStyle(appearance: appearance),
                uniformCardRadius: uniformCardRadius,
                isSelected: index == currIndex,
                mockPreviewActive: mockPreviewActive,
                onLaunch: {
                    previewStateCoordinator.installedAppIndex.launch(app)
                    onWindowTap?()
                },
                onHoverIndexChange: handleHoverIndexChange,
                appearance: appearance,
                backgroundAppearance: backgroundAppearance
            )
            .equatable()
        } else {
            EmptyView()
        }
    }

    /// Launch results take the shape of the layout's window cards: a full-height card next to
    /// thumbnails, a row in the list, an icon card among app icons.
    private func launchableAppStyle(appearance: PreviewAppearanceSettings) -> LaunchableAppPreview.Style {
        switch resolvedLayout {
        case .appIcons:
            return .appIcon
        case .compactList:
            return .listRow(width: appearance.compactListWidth)
        case .thumbnails:
            let maxDims = previewStateCoordinator.dimensionState.overallMaxPreviewDimension
            let fallbackWidth = max(appearance.previewWidth, 1)
            let fallbackHeight = max(Defaults[.previewHeight], 1)
            let resolvedMaxWidth = maxDims.x > 1 ? maxDims.x : fallbackWidth
            let resolvedMaxHeight = maxDims.y > 1 ? maxDims.y : fallbackHeight
            let width = appearance.allowDynamicImageSizing
                ? min(resolvedMaxWidth, max(resolvedMaxHeight, Self.dynamicSwitcherMinimumCardWidth))
                : resolvedMaxWidth
            let size = CGSize(width: width, height: resolvedMaxHeight)
            return .thumbnail(WindowDimensions(size: size, maxDimensions: CGSize(width: max(resolvedMaxWidth, width), height: resolvedMaxHeight)))
        }
    }

    @ViewBuilder
    private func windowFlowItem(
        index: Int,
        currIndex: Int,
        currentDimensionsMapForPreviews: [Int: WindowDimensions],
        appearance: PreviewAppearanceSettings
    ) -> some View {
        let windows = previewStateCoordinator.windows
        if index < windows.count {
            let windowInfo = windows[index]

            let useLivePreview: Bool = {
                if mockPreviewActive { return false }
                guard enableLivePreview, enableLivePreviewForWindowSwitcher else { return false }

                // Can't use live preview for minimized/hidden windows
                guard !windowInfo.isMinimized, !windowInfo.isHidden else { return false }

                switch windowSwitcherLivePreviewScope {
                case .allWindows:
                    return true
                case .selectedWindowOnly:
                    return index == currIndex
                case .selectedAppWindows:
                    guard currIndex >= 0, currIndex < windows.count else { return false }
                    let selectedBundleID = windows[currIndex].app.bundleIdentifier
                    return windowInfo.app.bundleIdentifier == selectedBundleID
                }
            }()

            // Use compact mode if: container threshold triggered OR per-window fallback (no image and no live preview)
            let useCompactForThisWindow = shouldUseCompactMode || (windowInfo.image == nil && !useLivePreview)

            let isSelected = index == currIndex

            if resolvedLayout == .appIcons {
                WindowAppIconPreview(
                    windowInfo: windowInfo,
                    index: index,
                    handleWindowAction: { action in
                        handleWindowAction(action, at: index)
                    },
                    isSelected: isSelected,
                    mockPreviewActive: mockPreviewActive,
                    onTap: onWindowTap,
                    onHoverIndexChange: handleHoverIndexChange,
                    appearance: appearance,
                    backgroundAppearance: backgroundAppearance,
                    focusedWindowID: previewStateCoordinator.focusedWindowID,
                    spaceBadge: previewStateCoordinator.spaceBadge(for: windowInfo)
                )
                .equatable()
            } else if windowInfo.isWindowlessApp, !shouldUseCompactMode {
                WindowlessAppPreview(
                    windowInfo: windowInfo,
                    index: index,
                    uniformCardRadius: uniformCardRadius,
                    isSelected: isSelected,
                    dimensions: getDimensions(for: index, dimensionsMap: currentDimensionsMapForPreviews),
                    onTap: onWindowTap,
                    onHoverIndexChange: handleHoverIndexChange,
                    handleWindowAction: { action in
                        handleWindowAction(action, at: index)
                    },
                    appearance: appearance,
                    backgroundAppearance: backgroundAppearance
                )
                .equatable()
            } else if useCompactForThisWindow {
                WindowPreviewCompact(
                    windowInfo: windowInfo,
                    index: index,
                    handleWindowAction: { action in
                        handleWindowAction(action, at: index)
                    },
                    isSelected: isSelected,
                    mockPreviewActive: mockPreviewActive,
                    onTap: onWindowTap,
                    onHoverIndexChange: handleHoverIndexChange,
                    appearance: appearance,
                    backgroundAppearance: backgroundAppearance,
                    focusedWindowID: previewStateCoordinator.focusedWindowID,
                    spaceBadge: previewStateCoordinator.spaceBadge(for: windowInfo),
                    listWidth: shouldUseCompactMode ? appearance.compactListWidth : nil
                )
                .equatable()
            } else {
                WindowPreview(
                    windowInfo: windowInfo,
                    onTap: onWindowTap,
                    index: index,
                    uniformCardRadius: uniformCardRadius,
                    handleWindowAction: { action in
                        handleWindowAction(action, at: index)
                    },
                    isSelected: isSelected,
                    dimensions: getDimensions(for: index, dimensionsMap: currentDimensionsMapForPreviews),
                    mockPreviewActive: mockPreviewActive,
                    onHoverIndexChange: handleHoverIndexChange,
                    onDragHoverIndexChange: handleDragHoverIndexChange,
                    useLivePreview: useLivePreview,
                    appearance: appearance,
                    backgroundAppearance: backgroundAppearance,
                    focusedWindowID: previewStateCoordinator.focusedWindowID,
                    spaceBadge: previewStateCoordinator.spaceBadge(for: windowInfo)
                )
                .equatable()
                .gesture(
                    DragGesture(minimumDistance: 3, coordinateSpace: .global)
                        .onChanged { _ in
                            if draggedWindowIndex == nil {
                                draggedWindowIndex = index
                                DragPreviewCoordinator.shared.startDragging(
                                    windowInfo: windowInfo,
                                    at: NSEvent.mouseLocation
                                )
                            }
                            if draggedWindowIndex == index {
                                DragPreviewCoordinator.shared.updatePreviewPosition(to: NSEvent.mouseLocation)
                            }
                        }
                        .onEnded { _ in
                            if draggedWindowIndex == index {
                                handleWindowDrop(at: NSEvent.mouseLocation, for: index)
                                DragPreviewCoordinator.shared.endDragging()
                                draggedWindowIndex = nil
                            }
                        }
                )
            }
        } else {
            EmptyView()
        }
    }

    private func shouldShowNoResultsView() -> Bool {
        let query = previewStateCoordinator.searchQuery
        return previewStateCoordinator.windowSwitcherActive &&
            !query.isEmpty &&
            filteredWindowIndices().isEmpty
    }

    private func shouldShowEmptyDesktopView() -> Bool {
        previewStateCoordinator.windowSwitcherActive &&
            previewStateCoordinator.searchQuery.isEmpty &&
            filteredWindowIndices().isEmpty
    }

    private func emptyDesktopView() -> some View {
        let hasOtherSpaces = previewStateCoordinator.hasWindowsOnOtherSpaces
        let launchesApps = previewStateCoordinator.isAppLaunchingEnabled()
        let title = previewStateCoordinator.spaceFilter == .currentSpace
            ? String(localized: "No Windows on This Desktop", comment: "Empty state title when the current Desktop has no windows")
            : String(localized: "No Open Windows", comment: "Empty state title when there are no open windows")
        let subtitle: String = if hasOtherSpaces, launchesApps {
            String(localized: "Search above to launch an app, or view windows from other Desktops.", comment: "Empty Desktop state subtitle")
        } else if hasOtherSpaces {
            String(localized: "Windows are open on other Desktops.", comment: "Empty Desktop state subtitle")
        } else if launchesApps {
            String(localized: "Search above to launch an app, or open Mission Control (⌘↑).", comment: "Empty Desktop state subtitle")
        } else {
            String(localized: "Open Mission Control (⌘↑) to manage Desktops.", comment: "Empty Desktop state subtitle")
        }

        return VStack(spacing: 12) {
            Image(systemName: "rectangle.on.rectangle")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                Text(verbatim: title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(verbatim: subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if hasOtherSpaces {
                Button {
                    previewStateCoordinator.setSpaceFilter(.allSpaces)
                } label: {
                    Label(
                        String(localized: "Show All Desktops", comment: "Button in empty Desktop card to expand switcher to all Desktops"),
                        systemImage: "square.stack.3d.up"
                    )
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(0.12))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                    )
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .frame(
            minWidth: max(shouldUseCompactMode ? compactListWidth : previewWidth, 280),
            maxWidth: max(shouldUseCompactMode ? compactListWidth : previewWidth, 340),
            minHeight: 132
        )
    }

    private func noResultsView() -> some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)

            VStack(spacing: 4) {
                Text("No Results")
                    .font(.headline)
                    .foregroundColor(.primary)

                Text(previewStateCoordinator.isAppLaunchingEnabled()
                    ? String(localized: "No windows or apps match your search")
                    : String(localized: "No windows match your search"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .frame(
            minWidth: shouldUseCompactMode ? compactListWidth : previewWidth,
            maxWidth: shouldUseCompactMode ? compactListWidth : previewWidth,
            minHeight: 120
        )
    }
}
