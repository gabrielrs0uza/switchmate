import ApplicationServices
import Defaults
import SwiftUI

/// Isolated so index changes only invalidate views that read it, not the entire preview container.
final class SwitcherSelectionState: ObservableObject {
    @Published var currIndex: Int = -1
}

/// Pure UI state container for the window switcher panel
class PreviewStateCoordinator: ObservableObject {
    let selection = SwitcherSelectionState()
    var currIndex: Int {
        get { selection.currIndex }
        set { selection.currIndex = newValue }
    }

    @Published var windowSwitcherActive: Bool = false {
        didSet {
            invalidateFilterCache()
            reconcileLaunchableApps(previousWindowCount: windows.count)
        }
    }

    // MARK: - Keybind Session Tracking

    /// Tracks whether the window switcher was activated via keybind (not just visible)
    private(set) var isKeybindSessionActive: Bool = false

    @MainActor
    func activateKeybindSession() {
        isKeybindSessionActive = true
    }

    @MainActor
    func deactivateKeybindSession() {
        isKeybindSessionActive = false
        searchQuery = ""
        spaceFilter = .allSpaces
        allowsEmptyPresentation = false
    }

    // MARK: - UI State

    var hasMovedSinceOpen: Bool = false
    var initialHoverLocation: CGPoint?
    @Published var windows: [WindowInfo] = [] {
        didSet {
            invalidateFilterCache()
            reconcileLaunchableApps(previousWindowCount: oldValue.count)
        }
    }

    // MARK: - Launchable apps

    /// Installed apps that match the search and have no matching window, listed after the
    /// matching windows. Their selection indices follow the windows: `windows.count + i`.
    @Published private(set) var launchableApps: [IndexedApp] = []

    /// Most apps a search offers to launch.
    static let launchableAppLimit = 6

    var installedAppIndex: InstalledAppIndex = .shared
    /// Both the search bar and app launching must be on. Injectable so tests don't read real preferences.
    var isAppLaunchingEnabled: () -> Bool = {
        SearchBarDisplayMode.current.isEnabled && Defaults[.launchAppsFromSearch]
    }

    /// Windows plus launchable apps: every index the selection may take.
    var totalItemCount: Int { windows.count + launchableApps.count }

    func launchableApp(at index: Int) -> IndexedApp? {
        let appIndex = index - windows.count
        guard index >= 0, appIndex >= 0, appIndex < launchableApps.count else { return nil }
        return launchableApps[appIndex]
    }

    /// The selected installed app, when the selection is on a launch result rather than a window.
    func getCurrentLaunchableApp() -> IndexedApp? {
        launchableApp(at: currIndex)
    }

    var trimmedSearchQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Recomputes the launch results and keeps a selected app selected when indices shift.
    private func reconcileLaunchableApps(previousWindowCount: Int) {
        let selectedAppIndex = currIndex - previousWindowCount
        let selectedApp = selectedAppIndex >= 0 && selectedAppIndex < launchableApps.count ? launchableApps[selectedAppIndex] : nil

        let updated = computeLaunchableApps()
        if updated != launchableApps {
            launchableApps = updated
        }

        if let selectedApp {
            if let newPosition = updated.firstIndex(of: selectedApp) {
                currIndex = windows.count + newPosition
            } else if currIndex >= totalItemCount {
                currIndex = totalItemCount - 1
            }
        }
    }

    private func computeLaunchableApps() -> [IndexedApp] {
        let query = trimmedSearchQuery
        guard windowSwitcherActive, !query.isEmpty, isAppLaunchingEnabled() else { return [] }
        let openBundleIDs = Set(matchingWindowIndices().compactMap { windows[$0].app.bundleIdentifier })
        return installedAppIndex.search(query: query, excludingBundleIDs: openBundleIDs, limit: Self.launchableAppLimit)
    }

    /// Scans the Applications folders in the background if needed and refreshes the results once done.
    @MainActor
    func prepareInstalledAppIndex() {
        guard isAppLaunchingEnabled() else { return }
        installedAppIndex.refreshIfNeeded { [weak self] in
            guard let self, windowSwitcherActive, !trimmedSearchQuery.isEmpty else { return }
            let hadNoResults = filteredWindowIndices().isEmpty
            reconcileLaunchableApps(previousWindowCount: windows.count)
            if hadNoResults || currIndex < 0 { currIndex = filteredWindowIndices().first ?? -1 }
            onFrameRefreshNeeded?()
        }
    }

    @Published private(set) var focusedWindowID: CGWindowID?
    @Published private(set) var desktopNumbers: [Int: Int] = [:]
    @Published private(set) var spaceTopology: SpaceTopologySnapshot = .empty
    @Published private(set) var liveWindowSpaces: [CGWindowID: [Int]] = [:]
    @Published private(set) var spaceFilter: SwitcherSpaceFilter = .allSpaces
    @Published private(set) var currentMonitorOnlyScope: Bool = false
    @Published private(set) var targetDisplayIdentifiers: Set<String> = []
    @Published var allowsEmptyPresentation: Bool = false

    /// Injectable providers so tests can exercise multi-monitor/Space logic without touching SkyLight.
    var spaceTopologyProvider: () -> SpaceTopologySnapshot = { WindowSpaces.topology() }
    var liveWindowSpacesProvider: ([CGWindowID], SpaceTopologySnapshot) -> [CGWindowID: [Int]] = { windowIDs, topology in
        WindowSpaces.spacesByWindowID(for: windowIDs, topology: topology)
    }

    var spaceBadgeModeProvider: () -> SpaceBadgeDisplayMode = { SpaceBadgeDisplayMode.current() }

    var shouldScrollToIndex: Bool = true

    @Published var searchQuery: String = "" {
        didSet {
            invalidateFilterCache()
            reconcileLaunchableApps(previousWindowCount: windows.count)
            if windowSwitcherActive {
                Task { @MainActor in
                    updateIndexForSearch()
                    onFrameRefreshNeeded?()
                }
            }
        }
    }

    private var cachedMatchingIndices: [Int]?
    private func invalidateFilterCache() {
        cachedMatchingIndices = nil
    }

    /// True iff the active display scope (target monitor when `Displays == Display with pointer`,
    /// or any managed display when `Displays == All displays`) actually has more than 1 Space.
    var scopedHasMultipleSpaces: Bool {
        spaceTopology.hasMultipleSpaces(
            currentMonitorOnly: currentMonitorOnlyScope,
            targetDisplayIdentifiers: targetDisplayIdentifiers
        )
    }

    var hasActiveSpaceFilter: Bool {
        spaceFilter == .currentSpace
    }

    var hasActiveFilter: Bool {
        hasActiveSearch || hasActiveSpaceFilter
    }

    /// True when `Current Space` filter is hiding at least one window located on another Space.
    var hasWindowsOnOtherSpaces: Bool {
        guard spaceFilter == .currentSpace else { return false }
        return windows.contains { !windowMatchesCurrentSpace($0) }
    }

    @MainActor
    func setFocusedWindowID(_ windowID: CGWindowID?) {
        focusedWindowID = windowID
    }

    @MainActor
    func refreshFocusedWindowID(from newWindows: [WindowInfo]? = nil) {
        focusedWindowID = Self.currentFocusedWindowID(in: newWindows ?? windows)
    }

    @MainActor
    func refreshSpaceTopology(
        for windowList: [WindowInfo]? = nil,
        targetScreen: NSScreen? = nil,
        currentMonitorOnly: Bool? = nil,
        explicitDisplayIdentifiers: Set<String>? = nil
    ) {
        if let currentMonitorOnly {
            currentMonitorOnlyScope = currentMonitorOnly
        }
        if let explicitDisplayIdentifiers {
            targetDisplayIdentifiers = explicitDisplayIdentifiers
        } else if let screen = targetScreen ?? lastKnownBestGuessMonitor {
            targetDisplayIdentifiers = WindowSpaces.displayIdentifiers(for: screen)
        }

        let topology = spaceTopologyProvider()
        if topology != spaceTopology {
            spaceTopology = topology
        }

        let targetWindows = windowList ?? windows
        let liveSpaces = liveWindowSpacesProvider(targetWindows.map(\.id), topology)
        if liveSpaces != liveWindowSpaces {
            liveWindowSpaces = liveSpaces
        }

        var numbers: [Int: Int] = [:]
        if scopedHasMultipleSpaces, spaceBadgeModeProvider() != .off {
            for display in topology.displays where display.hasMultipleSpaces {
                for space in display.spaces {
                    if case let .desktop(number) = space.kind {
                        numbers[space.id] = number
                    }
                }
            }
        }
        if numbers != desktopNumbers {
            desktopNumbers = numbers
        }
        invalidateFilterCache()
    }

    func windowMatchesCurrentSpace(_ window: WindowInfo) -> Bool {
        let liveIDs = liveWindowSpaces[window.id] ?? []
        return spaceTopology.isWindowOnActiveSpace(
            spaceIDs: liveIDs,
            fallbackSpaceID: window.spaceID,
            isMinimized: window.isMinimized,
            isHidden: window.isHidden,
            isWindowlessApp: window.isWindowlessApp
        )
    }

    func spaceBadge(for window: WindowInfo) -> SpaceBadge? {
        guard scopedHasMultipleSpaces else { return nil }
        let mode = spaceBadgeModeProvider()
        guard mode != .off else { return nil }
        let liveIDs = liveWindowSpaces[window.id] ?? window.spaceID.map { [$0] } ?? []
        return spaceTopology.badge(
            forWindowSpaceIDs: liveIDs,
            mode: mode,
            isWindowlessApp: window.isWindowlessApp
        )
    }

    func desktopNumber(for window: WindowInfo) -> Int? {
        if case let .desktop(number, _) = spaceBadge(for: window) {
            return number
        }
        return nil
    }

    @MainActor
    func setSpaceFilter(_ filter: SwitcherSpaceFilter) {
        guard spaceFilter != filter else { return }
        spaceFilter = filter
        invalidateFilterCache()
        reconcileLaunchableApps(previousWindowCount: windows.count)

        let visible = filteredWindowIndices()
        if !visible.contains(currIndex) {
            shouldScrollToIndex = true
            currIndex = visible.first ?? -1
        }

        if let monitor = lastKnownBestGuessMonitor {
            recomputeAndPublishDimensions(bestGuessMonitor: monitor)
        }
        onFrameRefreshNeeded?()
    }

    private static func currentFocusedWindowID(in windows: [WindowInfo]) -> CGWindowID? {
        guard let activeApp = windows.first(where: { $0.app.isActive })?.app else { return nil }
        let candidateIDs = Set(windows.filter { $0.app.processIdentifier == activeApp.processIdentifier }.map(\.id))
        guard !candidateIDs.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        for entry in list {
            guard (entry[kCGWindowLayer as String] as? Int) == 0,
                  let id = entry[kCGWindowNumber as String] as? CGWindowID,
                  candidateIDs.contains(id)
            else { continue }
            return id
        }
        return nil
    }

    var hasActiveSearch: Bool {
        !searchQuery.isEmpty
    }

    struct DimensionState: Equatable {
        var overallMaxPreviewDimension: CGPoint = .zero
        var windowDimensionsMap: [Int: WindowPreviewHoverContainer.WindowDimensions] = [:]
        var effectiveGridColumns: Int = 1
        var effectiveGridRows: Int = 1

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.overallMaxPreviewDimension == rhs.overallMaxPreviewDimension
                && lhs.effectiveGridColumns == rhs.effectiveGridColumns
                && lhs.effectiveGridRows == rhs.effectiveGridRows
                && lhs.windowDimensionsMap.count == rhs.windowDimensionsMap.count
        }
    }

    @Published var dimensionState = DimensionState()
    var expectedContentSize: CGSize = .zero

    var onFrameRefreshNeeded: (() -> Void)?
    private var lastKnownBestGuessMonitor: NSScreen?

    /// Marks the switcher panel as presenting or hidden.
    @MainActor
    func setShowing(_ isShowing: Bool) {
        let wasShowing = windowSwitcherActive
        windowSwitcherActive = isShowing

        if !wasShowing, isShowing {
            hasMovedSinceOpen = false
            initialHoverLocation = nil
            prepareInstalledAppIndex()
        }
    }

    @MainActor
    func setIndex(to: Int, shouldScroll: Bool = true) {
        shouldScrollToIndex = shouldScroll
        if to >= 0, to < totalItemCount {
            currIndex = to
        } else {
            currIndex = -1
        }
    }

    @MainActor
    func setWindows(
        _ newWindows: [WindowInfo],
        bestGuessMonitor: NSScreen,
        currentMonitorOnly: Bool? = nil,
        explicitDisplayIdentifiers: Set<String>? = nil
    ) {
        lastKnownBestGuessMonitor = bestGuessMonitor
        windows = newWindows
        refreshFocusedWindowID(from: newWindows)
        refreshSpaceTopology(
            for: newWindows,
            targetScreen: bestGuessMonitor,
            currentMonitorOnly: currentMonitorOnly,
            explicitDisplayIdentifiers: explicitDisplayIdentifiers
        )
        reconcileLaunchableApps(previousWindowCount: newWindows.count)

        if hasActiveFilter {
            let visible = filteredWindowIndices()
            if currIndex >= 0, !visible.contains(currIndex) {
                currIndex = visible.first ?? -1
            }
        } else if currIndex >= totalItemCount {
            currIndex = totalItemCount - 1
        }

        recomputeAndPublishDimensions(bestGuessMonitor: bestGuessMonitor)
    }

    @MainActor
    func updateWindow(at index: Int, with newInfo: WindowInfo) {
        guard index >= 0, index < windows.count else { return }
        windows[index] = newInfo
    }

    @MainActor
    func applyCacheChanges(removed: [WindowInfo], added: [WindowInfo], updated: [WindowInfo]) {
        guard !windows.isEmpty else { return }

        if !updated.isEmpty {
            var merged = windows
            var changed = false
            var needsDimensionRefresh = false
            let dynamicSizing = Defaults[.allowDynamicImageSizing]
            for fresh in updated {
                guard let index = merged.firstIndex(where: { $0.id == fresh.id && $0.app.processIdentifier == fresh.app.processIdentifier }),
                      merged[index].viewSnapshot != fresh.viewSnapshot || merged[index] != fresh
                else { continue }
                let oldImage = merged[index].image
                let newImage = fresh.image
                if oldImage == nil, newImage != nil {
                    needsDimensionRefresh = true
                } else if dynamicSizing, let oldImage, let newImage, oldImage.height > 0, newImage.height > 0 {
                    let oldAspect = Double(oldImage.width) / Double(oldImage.height)
                    let newAspect = Double(newImage.width) / Double(newImage.height)
                    if abs(oldAspect - newAspect) / max(oldAspect, 0.01) > 0.02 {
                        needsDimensionRefresh = true
                    }
                }
                merged[index] = fresh
                changed = true
            }
            if changed {
                windows = merged
                if needsDimensionRefresh, let monitor = lastKnownBestGuessMonitor {
                    recomputeAndPublishDimensions(bestGuessMonitor: monitor)
                    onFrameRefreshNeeded?()
                }
            }
        }

        for window in removed {
            removeWindow(byAx: window.axElement)
        }

        if !added.isEmpty {
            addWindows(added)
        }
    }

    @MainActor
    func removeWindow(at indexToRemove: Int) {
        guard indexToRemove >= 0, indexToRemove < windows.count else { return }

        let oldCurrIndex = currIndex
        windows.remove(at: indexToRemove)

        if totalItemCount == 0, !allowsEmptyPresentation {
            currIndex = -1
            SharedPreviewWindowCoordinator.activeInstance?.hideWindow()
            return
        }

        if hasActiveFilter {
            let visible = filteredWindowIndices()
            if visible.isEmpty {
                currIndex = -1
            } else if oldCurrIndex == indexToRemove {
                currIndex = visible.first(where: { $0 >= indexToRemove }) ?? visible.last ?? -1
            } else if oldCurrIndex > indexToRemove {
                let shifted = oldCurrIndex - 1
                currIndex = visible.contains(shifted) ? shifted : (visible.first ?? -1)
            } else if !visible.contains(currIndex) {
                currIndex = visible.first ?? -1
            }
        } else {
            if oldCurrIndex == indexToRemove {
                currIndex = min(indexToRemove, totalItemCount - 1)
            } else if oldCurrIndex > indexToRemove, oldCurrIndex - 1 < windows.count {
                currIndex = oldCurrIndex - 1
            }

            if currIndex >= totalItemCount {
                currIndex = totalItemCount - 1
            }
        }

        // Recompute dimensions and request frame refresh
        if let monitor = lastKnownBestGuessMonitor {
            recomputeAndPublishDimensions(bestGuessMonitor: monitor)
            onFrameRefreshNeeded?()
        }
    }

    @MainActor
    func removeWindow(byAx ax: AXUIElement) {
        guard let indexToRemove = windows.firstIndex(where: { $0.axElement == ax }) else {
            return // Window not found
        }
        removeWindow(at: indexToRemove)
    }

    /// Whether the open switcher lists running apps with no windows. Set each time the switcher opens.
    var listsWindowlessApps = false

    /// How long an app gets to quit after its last window closes before its windowless card is trusted.
    static let windowlessTerminationRecheckDelay: TimeInterval = 0.35

    /// Updates the list after the card at `index` had its window closed or its app quit.
    @MainActor
    func handleCardAction(_ trigger: SwitcherCardTransition.Trigger, at index: Int) {
        guard windows.indices.contains(index) else { return }
        let window = windows[index]
        let app = window.app
        let pid = app.processIdentifier

        let transition = SwitcherCardTransition.after(
            trigger,
            appHasOtherWindows: trigger == .close && listsWindowlessApps && appHasOtherWindows(than: window, closedIndex: index),
            listsWindowlessApps: listsWindowlessApps,
            appIsWindowlessCandidate: WindowUtil.isWindowlessCandidate(app),
            appIsTerminated: app.isTerminated
        )
        apply(transition, at: index)

        if transition == .becomeWindowless {
            // Single-window apps (Calculator, System Settings) quit a moment after their last window closes.
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.windowlessTerminationRecheckDelay) { [weak self] in
                guard app.isTerminated else { return }
                self?.removeCards(forPid: pid)
            }
        }
    }

    @MainActor
    func apply(_ transition: SwitcherCardTransition, at index: Int) {
        guard windows.indices.contains(index) else { return }
        switch transition {
        case .removeWindow:
            removeWindow(at: index)
        case .becomeWindowless:
            windows[index] = WindowInfo.windowlessEntry(for: windows[index].app)
            if let monitor = lastKnownBestGuessMonitor {
                recomputeAndPublishDimensions(bestGuessMonitor: monitor)
                onFrameRefreshNeeded?()
            }
        case .removeApp:
            removeCards(forPid: windows[index].app.processIdentifier)
        }
    }

    @MainActor
    func removeCards(forPid pid: pid_t) {
        for i in stride(from: windows.count - 1, through: 0, by: -1) where i < windows.count {
            if windows[i].app.processIdentifier == pid {
                removeWindow(at: i)
            }
        }
    }

    @MainActor
    private func appHasOtherWindows(than closed: WindowInfo, closedIndex: Int) -> Bool {
        let pid = closed.app.processIdentifier
        let isOtherWindow = { (other: WindowInfo) in
            other.app.processIdentifier == pid && !other.isWindowlessApp && other.id != closed.id
        }
        if windows.indices.contains(where: { $0 != closedIndex && isOtherWindow(windows[$0]) }) {
            return true
        }
        // Windows the switcher filtered out (other Spaces or displays) still keep the app from being windowless,
        // using the same hidden/minimized rule the switcher applies when it lists windowless apps.
        let includeHidden = Defaults[.includeHiddenWindowsInSwitcher]
        return WindowUtil.readCachedWindows(for: pid).contains {
            isOtherWindow($0) && (includeHidden || (!$0.isHidden && !$0.isMinimized))
        }
    }

    @MainActor
    func addWindows(_ newWindowsToAdd: [WindowInfo]) {
        guard !newWindowsToAdd.isEmpty else { return }
        // The switcher lists every app, so cache discoveries from any process belong here.
        guard isKeybindSessionActive || windowSwitcherActive else { return }

        var windowsWereAdded = false
        for newWin in newWindowsToAdd {
            if let placeholderIndex = windows.firstIndex(where: {
                $0.isWindowlessApp && $0.app.processIdentifier == newWin.app.processIdentifier
            }) {
                windows[placeholderIndex] = newWin
                windowsWereAdded = true
                continue
            }
            if !windows.contains(where: { $0.id == newWin.id && $0.app.processIdentifier == newWin.app.processIdentifier }) {
                windows.append(newWin)
                windowsWereAdded = true
            }
        }

        // Recompute dimensions if any windows were added
        if windowsWereAdded, let monitor = lastKnownBestGuessMonitor {
            recomputeAndPublishDimensions(bestGuessMonitor: monitor)
            onFrameRefreshNeeded?()
        }
    }

    @MainActor
    func recomputeAndPublishDimensions(bestGuessMonitor: NSScreen) {
        let visibleIndices = spaceFilter == .currentSpace
            ? windows.indices.filter { windowMatchesCurrentSpace(windows[$0]) }
            : Array(windows.indices)
        let visibleWindows = visibleIndices.map { windows[$0] }

        let newOverallMaxDimension = WindowPreviewHoverContainer.calculateOverallMaxDimensions(windows: visibleWindows)
        // Screen Recording is not known here; a missing permission only ever turns thumbnails into the compact list.
        let layout = Defaults[.windowSwitcherLayout].resolved(
            disableImagePreview: Defaults[.disableImagePreview],
            hasScreenRecordingPermission: true,
            compactThreshold: Defaults[.windowSwitcherCompactThreshold],
            windowCount: visibleWindows.count
        )

        let (cols, rows) = WindowPreviewHoverContainer.calculateEffectiveMaxColumnsAndRows(
            bestGuessMonitor: bestGuessMonitor,
            overallMaxDimensions: WindowPreviewHoverContainer.gridCellDimensions(for: layout, previewDimensions: newOverallMaxDimension),
            switcherMaxRows: Defaults[.switcherMaxRows],
            totalItems: visibleWindows.count
        )

        let newDimensionsMap = WindowPreviewHoverContainer.precomputeWindowDimensions(
            windows: windows,
            overallMaxDimensions: newOverallMaxDimension
        )

        dimensionState = DimensionState(
            overallMaxPreviewDimension: newOverallMaxDimension,
            windowDimensionsMap: newDimensionsMap,
            effectiveGridColumns: cols,
            effectiveGridRows: rows
        )

        if Defaults[.allowDynamicImageSizing], layout == .thumbnails, !visibleIndices.isEmpty {
            expectedContentSize = computeSwitcherContentSize(
                visibleIndices: visibleIndices,
                dimensionsMap: newDimensionsMap,
                maxColumns: cols,
                maxRows: rows,
                fillToLimit: Defaults[.windowSwitcherScrollDirection] == .vertical,
                minimumItemWidth: min(newOverallMaxDimension.x, WindowPreviewHoverContainer.dynamicSwitcherMinimumCardWidth)
            )
        } else {
            expectedContentSizeIsExact = false
            expectedContentSize = .zero
        }
    }

    /// True when `expectedContentSize` faithfully predicts the laid-out size, letting the panel skip the synchronous fittingSize pass.
    private(set) var expectedContentSizeIsExact: Bool = false

    @MainActor
    private func computeSwitcherContentSize(
        visibleIndices: [Int],
        dimensionsMap: [Int: WindowPreviewHoverContainer.WindowDimensions],
        maxColumns: Int,
        maxRows: Int,
        fillToLimit: Bool,
        minimumItemWidth: CGFloat
    ) -> CGSize {
        expectedContentSizeIsExact = false

        guard !visibleIndices.isEmpty, maxColumns > 0, maxRows > 0,
              visibleIndices.allSatisfy({ !windows[$0].isWindowlessApp && windows[$0].image != nil }),
              visibleIndices.allSatisfy({ dimensionsMap[$0] != nil }),
              let chromeHeight = measureSwitcherCardChromeHeight(visibleIndices: visibleIndices, dimensionsMap: dimensionsMap)
        else {
            return Self.computeExpectedContentSize(
                visibleIndices: visibleIndices,
                dimensionsMap: dimensionsMap,
                maxColumns: maxColumns,
                maxRows: maxRows,
                fillToLimit: fillToLimit,
                minimumItemWidth: minimumItemWidth
            )
        }

        let itemSpacing = HoverContainerPadding.itemSpacing
        let padding = HoverContainerPadding.totalPerSide()
        let chunks = WindowPreviewHoverContainer.chunkArray(
            items: visibleIndices,
            maxColumns: maxColumns,
            maxRows: maxRows,
            fillToLimit: fillToLimit
        )

        var maxRowWidth: CGFloat = 0
        var totalHeight: CGFloat = 0
        for row in chunks {
            var rowWidth: CGFloat = 0
            var rowImageHeight: CGFloat = 0
            for index in row {
                guard let dims = dimensionsMap[index] else { continue }
                rowWidth += max(dims.size.width, minimumItemWidth)
                rowImageHeight = max(rowImageHeight, dims.size.height)
            }
            rowWidth += CGFloat(max(0, row.count - 1)) * itemSpacing
            maxRowWidth = max(maxRowWidth, rowWidth)
            totalHeight += rowImageHeight + chromeHeight
        }
        totalHeight += CGFloat(max(0, chunks.count - 1)) * itemSpacing

        expectedContentSizeIsExact = true
        return CGSize(width: maxRowWidth + padding * 2, height: totalHeight + padding * 2)
    }

    /// Measures one skeleton card in the selected state (the tallest case) to learn how much vertical chrome cards add around their image.
    @MainActor
    private func measureSwitcherCardChromeHeight(
        visibleIndices: [Int],
        dimensionsMap: [Int: WindowPreviewHoverContainer.WindowDimensions]
    ) -> CGFloat? {
        guard let firstIndex = visibleIndices.first else { return nil }
        let sampleIndex = visibleIndices.first(where: { i in
            let title = windows[i].windowName
            return title?.isEmpty == false && title != windows[i].app.localizedName
        }) ?? firstIndex
        guard let dims = dimensionsMap[sampleIndex] else { return nil }

        let sample = WindowPreview(
            windowInfo: windows[sampleIndex],
            onTap: nil,
            index: sampleIndex,
            uniformCardRadius: Defaults[.uniformCardRadius],
            handleWindowAction: { _ in },
            isSelected: true,
            dimensions: dims,
            mockPreviewActive: false,
            onHoverIndexChange: nil,
            onDragHoverIndexChange: nil,
            useLivePreview: false,
            skeletonMode: true,
            appearance: PreviewAppearanceSettings.resolve(),
            backgroundAppearance: BackgroundAppearance.resolve(),
            focusedWindowID: nil
        )
        let measured = NSHostingView(rootView: sample).fittingSize
        guard measured.height > 0 else { return nil }
        return max(0, measured.height - dims.size.height)
    }

    /// Estimate used when cards can't be measured exactly: rows of cards, widest row wins.
    private static func computeExpectedContentSize(
        visibleIndices: [Int],
        dimensionsMap: [Int: WindowPreviewHoverContainer.WindowDimensions],
        maxColumns: Int,
        maxRows: Int,
        fillToLimit: Bool = false,
        minimumItemWidth: CGFloat = 0
    ) -> CGSize {
        guard !visibleIndices.isEmpty else { return .zero }

        let itemSpacing = HoverContainerPadding.itemSpacing
        let padding = HoverContainerPadding.totalPerSide()

        let chunks = WindowPreviewHoverContainer.chunkArray(
            items: visibleIndices,
            maxColumns: maxColumns,
            maxRows: maxRows,
            fillToLimit: fillToLimit
        )

        var maxItemHeight: CGFloat = 0
        for index in visibleIndices {
            if let dim = dimensionsMap[index] {
                maxItemHeight = max(maxItemHeight, dim.size.height)
            }
        }

        var maxRowWidth: CGFloat = 0
        for row in chunks {
            var rowWidth: CGFloat = 0
            for windowIndex in row {
                let dims = dimensionsMap[windowIndex]
                let itemWidth = dims?.size.width ?? dims?.maxDimensions.width ?? 0
                rowWidth += max(itemWidth, minimumItemWidth)
            }
            rowWidth += CGFloat(max(0, row.count - 1)) * itemSpacing
            maxRowWidth = max(maxRowWidth, rowWidth)
        }

        return CGSize(width: maxRowWidth + padding * 2, height: maxItemHeight + padding * 2)
    }

    @MainActor
    private func updateIndexForSearch() {
        shouldScrollToIndex = true
        let filtered = filteredWindowIndices()
        if !hasActiveSearch {
            if !filtered.contains(currIndex) {
                currIndex = filtered.first ?? -1
            }
        } else {
            currIndex = filtered.first ?? -1
        }
    }

    /// Every selectable index for the current search and Space filter: the matching windows, then
    /// the launchable apps. Without a search or Space filter, all windows.
    func filteredWindowIndices() -> [Int] {
        let matches = matchingWindowIndices()
        guard !launchableApps.isEmpty else { return matches }
        return matches + Array(windows.count ..< totalItemCount)
    }

    /// Returns the indices of windows that match the active Space filter and search query.
    func matchingWindowIndices() -> [Int] {
        if let cached = cachedMatchingIndices { return cached }

        let baseIndices: [Int] = if spaceFilter == .currentSpace {
            windows.indices.filter { windowMatchesCurrentSpace(windows[$0]) }
        } else {
            Array(windows.indices)
        }

        let result: [Int]
        if !windowSwitcherActive || searchQuery.isEmpty {
            result = baseIndices
        } else {
            let query = searchQuery.lowercased()
            let fuzziness = Defaults[.searchFuzziness]
            result = baseIndices.filter { idx in
                let win = windows[idx]
                let appName = win.app.localizedName?.lowercased() ?? ""
                let windowTitle = (win.windowName ?? "").lowercased()
                return StringMatchingUtil.fuzzyMatch(query: query, target: appName, fuzziness: fuzziness) ||
                    StringMatchingUtil.fuzzyMatch(query: query, target: windowTitle, fuzziness: fuzziness)
            }
        }
        cachedMatchingIndices = result
        return result
    }

    // MARK: - Selection Identity

    func selectionKey(at index: Int) -> SwitcherSelectionKey? {
        if let app = launchableApp(at: index) {
            return SwitcherSelectionKey(windowID: 0, processIdentifier: 0, launchableAppPath: app.url.path)
        }
        guard index >= 0, index < windows.count else { return nil }
        let window = windows[index]
        return SwitcherSelectionKey(windowID: window.id, processIdentifier: window.app.processIdentifier)
    }

    var currentSelectionKey: SwitcherSelectionKey? {
        selectionKey(at: currIndex)
    }

    /// Runs one intentional selection change and reports it for feedback. Refreshes, merges and
    /// search results change the index without going through here, so they stay silent.
    @MainActor
    func performSelectionStep(_ step: () -> Void) {
        let previous = currentSelectionKey
        step()
        SwitcherHapticsManager.shared.selectionDidStep(from: previous, to: currentSelectionKey)
    }

    // MARK: - Keyboard Navigation

    /// Cycle to the next window in the grid
    @MainActor
    func cycleForward() {
        performSelectionStep { stepForward() }
    }

    /// Cycle to the previous window in the grid
    @MainActor
    func cycleBackward() {
        performSelectionStep { stepBackward() }
    }

    @MainActor
    private func stepForward() {
        guard totalItemCount > 0 else { return }

        if hasActiveFilter {
            cycleFilteredForward()
            return
        }

        shouldScrollToIndex = true
        if currIndex < 0 {
            currIndex = 0
            return
        }

        currIndex = WindowPreviewHoverContainer.navigateWindowSwitcher(
            from: currIndex,
            direction: .right,
            totalItems: windows.count
        )
    }

    @MainActor
    private func stepBackward() {
        guard totalItemCount > 0 else { return }

        if hasActiveFilter {
            cycleFilteredBackward()
            return
        }

        shouldScrollToIndex = true
        if currIndex < 0 {
            currIndex = windows.count - 1
            return
        }

        currIndex = WindowPreviewHoverContainer.navigateWindowSwitcher(
            from: currIndex,
            direction: .left,
            totalItems: windows.count
        )
    }

    @MainActor
    private func cycleFilteredForward() {
        let filtered = filteredWindowIndices()
        guard !filtered.isEmpty else { return }

        shouldScrollToIndex = true
        if currIndex < 0 {
            currIndex = filtered.first ?? 0
            return
        }

        if let currentPos = filtered.firstIndex(of: currIndex) {
            let nextPos = (currentPos + 1) % filtered.count
            currIndex = filtered[nextPos]
        } else {
            currIndex = filtered.first ?? 0
        }
    }

    @MainActor
    private func cycleFilteredBackward() {
        let filtered = filteredWindowIndices()
        guard !filtered.isEmpty else { return }

        shouldScrollToIndex = true
        if currIndex < 0 {
            currIndex = filtered.last ?? 0
            return
        }

        if let currentPos = filtered.firstIndex(of: currIndex) {
            let prevPos = (currentPos - 1 + filtered.count) % filtered.count
            currIndex = filtered[prevPos]
        } else {
            currIndex = filtered.last ?? 0
        }
    }

    /// Navigate within filtered results using arrow direction
    @MainActor
    func navigateFiltered(direction: ArrowDirection) {
        let filtered = filteredWindowIndices()
        guard !filtered.isEmpty else { return }

        shouldScrollToIndex = true
        guard let currentFilteredPos = filtered.firstIndex(of: currIndex) else {
            currIndex = filtered.first ?? 0
            return
        }

        let newFilteredPos = WindowPreviewHoverContainer.navigateWindowSwitcher(
            from: currentFilteredPos,
            direction: direction,
            totalItems: filtered.count
        )

        currIndex = filtered[newFilteredPos]
    }

    // MARK: - Window Switcher Initialization

    /// Picks the initial highlighted window index when the switcher opens.
    ///
    /// "Start on the second window" (`preferSecondWindow`) only skips index 0 when index 0 is
    /// actually a visible window of the frontmost app (e.g. classic `⌥ + Tab` on the same monitor).
    /// When the switcher opens on another monitor or filtered view whose first card is *not* the
    /// currently focused app — or during a Stay-Open trackpad swipe where sliding starts cleanly
    /// from the leftmost card — selection begins at index 0.
    static func initialSelectionIndex(
        visibleIndices: [Int],
        firstWindowPID: pid_t?,
        firstWindowIsActiveCandidate: Bool,
        preferSecondWindow: Bool,
        frontmostAppPID: pid_t?
    ) -> Int {
        guard let first = visibleIndices.first else { return -1 }
        guard preferSecondWindow,
              visibleIndices.count >= 2,
              firstWindowIsActiveCandidate,
              let firstWindowPID,
              let frontmostAppPID,
              firstWindowPID == frontmostAppPID
        else {
            return first
        }
        return visibleIndices[1]
    }

    /// Initialize for a new switcher session
    @MainActor
    func initializeForWindowSwitcher(
        with newWindows: [WindowInfo],
        bestGuessMonitor: NSScreen,
        initialSpaceFilter: SwitcherSpaceFilter = .allSpaces,
        currentMonitorOnly: Bool = false,
        explicitDisplayIdentifiers: Set<String>? = nil,
        preferSecondWindow: Bool = Defaults[.useClassicWindowOrdering],
        frontmostAppPID: pid_t? = NSWorkspace.shared.frontmostApplication?.processIdentifier
    ) {
        spaceFilter = initialSpaceFilter
        searchQuery = ""
        hasMovedSinceOpen = false
        initialHoverLocation = NSEvent.mouseLocation
        setWindows(
            newWindows,
            bestGuessMonitor: bestGuessMonitor,
            currentMonitorOnly: currentMonitorOnly,
            explicitDisplayIdentifiers: explicitDisplayIdentifiers
        )

        let visible = filteredWindowIndices()
        let firstWindow = visible.first.flatMap { index in
            index >= 0 && index < windows.count ? windows[index] : nil
        }
        currIndex = Self.initialSelectionIndex(
            visibleIndices: visible,
            firstWindowPID: firstWindow?.app.processIdentifier,
            firstWindowIsActiveCandidate: firstWindow.map { !$0.isMinimized && !$0.isHidden && !$0.isWindowlessApp } ?? false,
            preferSecondWindow: preferSecondWindow,
            frontmostAppPID: frontmostAppPID
        )
    }

    /// Get the currently selected window
    func getCurrentWindow() -> WindowInfo? {
        guard currIndex >= 0, currIndex < windows.count else { return nil }
        return windows[currIndex]
    }
}
