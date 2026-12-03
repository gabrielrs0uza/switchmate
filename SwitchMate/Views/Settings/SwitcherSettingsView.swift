import AppKit
import Defaults
import SwiftUI

struct SwitcherSettingsView: View {
    @Default(.enableWindowSwitcher) var enableWindowSwitcher
    @Default(.windowSwitcherLayout) var windowSwitcherLayout
    @Default(.disableImagePreview) var disableImagePreview
    @Default(.windowSwitcherCompactThreshold) var windowSwitcherCompactThreshold

    @Default(.showWindowsFromCurrentMonitorOnlyInSwitcher) var currentMonitorOnly
    @Default(.showWindowsFromCurrentSpaceOnlyInSwitcher) var currentSpaceOnly
    @Default(.spaceBadgeDisplayMode) var spaceBadgeDisplayMode
    @Default(.showSpaceNumber) var showSpaceNumber
    @Default(.limitSwitcherToFrontmostApp) var limitSwitcherToFrontmostApp
    @Default(.includeHiddenWindowsInSwitcher) var includeHiddenWindowsInSwitcher
    @Default(.showWindowlessAppsInSwitcher) var showWindowlessAppsInSwitcher
    @Default(.collapseNativeTabsIntoSingleWindow) var collapseNativeTabsIntoSingleWindow
    @Default(.sortMinimizedToEnd) var sortMinimizedToEnd

    @Default(.useClassicWindowOrdering) var useClassicWindowOrdering
    @Default(.instantWindowSwitcher) var instantWindowSwitcher
    @Default(.mouseFollowsFocusMode) var mouseFollowsFocusMode

    @Default(.enableWindowSwitcherSearch) var enableWindowSwitcherSearch
    @Default(.searchBarDisplayMode) var searchBarDisplayMode
    @Default(.showMissionControlButton) var showMissionControlButton
    @Default(.launchAppsFromSearch) var launchAppsFromSearch
    @Default(.focusSearchOnWindowSwitcherOpen) var focusSearchOnWindowSwitcherOpen
    @Default(.searchFuzziness) var searchFuzziness

    @Default(.windowSwitcherSortOrder) var windowSwitcherSortOrder
    @Default(.groupedAppsInSwitcher) var groupedAppsInSwitcher

    @Default(.windowSwitcherPlacementStrategy) var placementStrategy
    @Default(.pinnedScreenIdentifier) var pinnedScreenIdentifier
    @Default(.enableShiftWindowSwitcherPlacement) var enableShiftWindowSwitcherPlacement
    @Default(.windowSwitcherAnchorToTop) var windowSwitcherAnchorToTop
    @Default(.windowSwitcherVerticalOffsetPercent) var windowSwitcherVerticalOffsetPercent
    @Default(.windowSwitcherHorizontalOffsetPercent) var windowSwitcherHorizontalOffsetPercent

    @Default(.appNameFilters) var appNameFilters
    @Default(.windowTitleFilters) var windowTitleFilters
    @Default(.customAppDirectories) var customAppDirectories

    @StateObject private var permissionsChecker = PermissionsChecker()

    @State private var showingGroupedAppsSheet = false
    @State private var showingHiddenAppsSheet = false
    @State private var showingAddFilterSheet = false
    @State private var showingDirectoryPicker = false
    @State private var newFilter = SettingsFilterEntry(text: "")

    var body: some View {
        SettingsFormView {
            if !enableWindowSwitcher {
                Section {
                    SettingsCallout(
                        message: Text("The window switcher is turned off. Its shortcut and swipes do nothing until you turn it back on."),
                        actionTitle: "Turn On",
                        action: { enableWindowSwitcher = true }
                    )
                }
            }

            interactionStyleSection
            layoutSection
            searchSection
            scopeSection
            placementSection

            SettingsAdvancedGroup(tab: .switcher) {
                advancedWindowsSection
                advancedOrderSection
                advancedSearchSection
                advancedBehaviorSection
                advancedPlacementSection
                advancedLayoutSection
                advancedFilterSections
            }
        }
        .onChange(of: enableWindowSwitcher) { _ in askUserToRestartApplication() }
        .sheet(isPresented: $showingGroupedAppsSheet) {
            AppPickerSheet(
                selectedApps: $groupedAppsInSwitcher,
                title: "Group Windows by App",
                description: "Selected apps will show only their most recent window in the switcher.",
                selectionMode: AppPickerSheet.SelectionMode.include
            )
        }
        .sheet(isPresented: $showingHiddenAppsSheet) {
            AppPickerSheet(
                selectedApps: $appNameFilters,
                title: "Hidden Apps",
                description: "Uncheck apps to hide them from the window switcher.",
                selectionMode: .exclude
            )
        }
    }

    // MARK: - Interaction style

    private var interactionStyleSection: some View {
        SettingsSection(
            "Interaction Style",
            footer: "Applies a ready-made setup across Keyboard, Trackpad, and Search. Fine-tune any trigger individually in its tab."
        ) {
            InteractionStyleChips()
                .settingsSearchTarget("switcher.interactionStyle")
        }
    }

    // MARK: - Layout

    private var layoutSection: some View {
        SettingsSection("Layout", footer: "App Icons and Compact List work without Screen Recording permission.") {
            LayoutCardPicker(
                layout: $windowSwitcherLayout,
                hasScreenRecordingPermission: permissionsChecker.screenRecordingPermission,
                thumbnailsForcedOff: disableImagePreview,
                onGrantScreenRecording: { SystemPreferencesHelper.openScreenRecordingPreferences() },
                onShowThumbnails: { disableImagePreview = false }
            )
            .settingsSearchTarget("appearance.switcherLayout")
        }
    }

    // MARK: - Show windows from

    private var scopeSection: some View {
        SettingsSection("Show Windows From") {
            LabeledContent(String(localized: "Displays", comment: "Switcher scope row")) {
                SettingsSegmentedChips(selection: $currentMonitorOnly, options: [
                    SettingsChipOption(false, String(localized: "All displays"), symbol: "display.2"),
                    SettingsChipOption(true, String(localized: "Display with pointer"), symbol: "cursorarrow.rays",
                                       help: String(localized: "Only windows on the same display as the mouse pointer")),
                ])
            }
            .settingsSearchTarget("windowSwitcher.currentMonitorOnly")

            LabeledContent(String(localized: "Spaces", comment: "Switcher scope row")) {
                SettingsSegmentedChips(selection: $currentSpaceOnly, options: [
                    SettingsChipOption(false, String(localized: "All Spaces"), symbol: "square.stack.3d.up"),
                    SettingsChipOption(true, String(localized: "Current Space"), symbol: "square.dashed",
                                       help: String(localized: "Only windows on the desktop (Space) you're on")),
                ])
            }
            .settingsSearchTarget("windowSwitcher.currentSpaceOnly")

            LabeledContent(String(localized: "Desktop badges", comment: "Switcher scope row")) {
                SettingsSegmentedChips(selection: effectiveSpaceBadgeMode, options: [
                    SettingsChipOption(.off, SpaceBadgeDisplayMode.off.localizedName),
                    SettingsChipOption(.otherDesktops, SpaceBadgeDisplayMode.otherDesktops.localizedName),
                    SettingsChipOption(.allDesktops, SpaceBadgeDisplayMode.allDesktops.localizedName),
                ])
            }
            .settingsSearchTarget("appearance.spaceNumber")
            .settingsAnnotation(verbatim: resolvedSpaceBadgeMode.localizedDescription)

            LabeledContent(String(localized: "Apps", comment: "Switcher scope row")) {
                SettingsSegmentedChips(selection: $limitSwitcherToFrontmostApp, options: [
                    SettingsChipOption(false, String(localized: "All apps"), symbol: "square.grid.2x2"),
                    SettingsChipOption(true, String(localized: "Active app only"), symbol: "app",
                                       help: String(localized: "Only windows of the app in front")),
                ])
            }
            .settingsSearchTarget("windowSwitcher.limitToFrontmost")

            Toggle(isOn: $includeHiddenWindowsInSwitcher) { Text("Include hidden and minimized windows") }
                .settingsSearchTarget("windowSwitcher.includeHidden")

            HiddenAppsSummary(identifiers: appNameFilters) {
                showingHiddenAppsSheet = true
            }
            .settingsSearchTarget("filters.appFilters")

            Toggle(isOn: $useClassicWindowOrdering) { Text("Start on the second window") }
                .settingsSearchTarget("windowSwitcher.startOnSecond")
                .settingsAnnotation("Highlight the second window instead of the first when opening, so a quick press goes back to the previous window.")
        }
    }

    private var resolvedSpaceBadgeMode: SpaceBadgeDisplayMode {
        _ = spaceBadgeDisplayMode
        _ = showSpaceNumber
        return SpaceBadgeDisplayMode.current()
    }

    private var effectiveSpaceBadgeMode: Binding<SpaceBadgeDisplayMode> {
        Binding(
            get: { resolvedSpaceBadgeMode },
            set: { newMode in
                spaceBadgeDisplayMode = newMode
                showSpaceNumber = newMode != .off
            }
        )
    }

    // MARK: - Search & app launcher

    private var resolvedSearchBarMode: SearchBarDisplayMode {
        SearchBarDisplayMode.resolved(isEnabled: enableWindowSwitcherSearch, mode: searchBarDisplayMode)
    }

    private var effectiveSearchBarMode: Binding<SearchBarDisplayMode> {
        Binding(
            get: { resolvedSearchBarMode },
            set: { newMode in
                searchBarDisplayMode = newMode
                enableWindowSwitcherSearch = newMode.isEnabled
            }
        )
    }

    private var isSearchEnabled: Bool {
        resolvedSearchBarMode.isEnabled
    }

    private var searchSection: some View {
        SettingsSection("Search & App Launcher") {
            LabeledContent(String(localized: "Search bar", comment: "Switcher search bar visibility row")) {
                SettingsSegmentedChips(selection: effectiveSearchBarMode, options: [
                    SettingsChipOption(.whenStayingOpen, SearchBarDisplayMode.whenStayingOpen.localizedName),
                    SettingsChipOption(.always, SearchBarDisplayMode.always.localizedName),
                    SettingsChipOption(.off, SearchBarDisplayMode.off.localizedName),
                ])
            }
            .settingsSearchTarget("windowSwitcher.enableSearch")
            .settingsAnnotation(verbatim: resolvedSearchBarMode.localizedDescription)

            Toggle(isOn: $launchAppsFromSearch) { Text("Launch apps from search") }
                .settingsSearchTarget("windowSwitcher.launchApps")
                .settingsAnnotation("Typing also finds installed apps that aren't open. Pick one and press Return to launch it.")
                .disabled(!isSearchEnabled)

            Toggle(isOn: $focusSearchOnWindowSwitcherOpen) { Text("Focus search when staying open") }
                .settingsSearchTarget("windowSwitcher.focusSearch")
                .settingsAnnotation("Places the cursor in the search bar automatically when SwitchMate stays open. Never affects hold-and-release.")
                .disabled(!isSearchEnabled)

            Toggle(isOn: $showMissionControlButton) { Text("Show Mission Control button") }
                .settingsSearchTarget("windowSwitcher.showMissionControlButton")
                .settingsAnnotation("Adds a quick Mission Control button beside the top bar (also available anytime via ⌘↑).")
        }
    }

    // MARK: - Show on

    private var placementSection: some View {
        SettingsSection("Show On") {
            LabeledContent(String(localized: "Screen", comment: "Switcher placement row")) {
                SettingsSegmentedChips(selection: $placementStrategy, options: [
                    SettingsChipOption(.screenWithMouse, String(localized: "Screen with pointer"), symbol: "cursorarrow"),
                    SettingsChipOption(.screenWithLastActiveWindow, String(localized: "Active window's screen"), symbol: "macwindow"),
                    SettingsChipOption(.pinnedToScreen, String(localized: "Pinned"), symbol: "pin"),
                ])
            }
            .settingsSearchTarget("windowSwitcher.placement")
            .onChange(of: placementStrategy) { newStrategy in
                if newStrategy == .pinnedToScreen, pinnedScreenIdentifier.isEmpty {
                    pinnedScreenIdentifier = NSScreen.main?.uniqueIdentifier() ?? ""
                }
            }

            if placementStrategy == .pinnedToScreen {
                Picker("Pin to", selection: $pinnedScreenIdentifier) {
                    ForEach(NSScreen.screens, id: \.self) { screen in
                        Text(screen.displayName).tag(screen.uniqueIdentifier())
                    }
                    if !pinnedScreenIdentifier.isEmpty,
                       NSScreen.findScreen(byIdentifier: pinnedScreenIdentifier) == nil
                    {
                        Text("Disconnected Display").tag(pinnedScreenIdentifier)
                    }
                }
                .onAppear { NSScreen.migrateScreenIdentifier(.pinnedScreenIdentifier) }

                if !pinnedScreenIdentifier.isEmpty,
                   NSScreen.findScreen(byIdentifier: pinnedScreenIdentifier) == nil
                {
                    SettingsCallout(message: Text("This display is currently disconnected."))
                }
            }
        }
    }

    // MARK: - Advanced

    private var advancedWindowsSection: some View {
        SettingsSection("Advanced · Windows") {
            Toggle(isOn: $showWindowlessAppsInSwitcher) { Text("Show running apps with no open windows") }
                .settingsSearchTarget("windowSwitcher.showWindowless")
                .settingsAnnotation("Regular apps without any windows will appear as icon-only entries at the end.")

            Toggle(isOn: $collapseNativeTabsIntoSingleWindow) { Text("Collapse native tabs into a single window") }
                .settingsSearchTarget("windowSwitcher.collapseNativeTabs")
                .settingsAnnotation("Show one entry for apps that use native macOS window tabs (e.g. Ghostty, Finder, Terminal) instead of one entry per tab.")

            Toggle(isOn: $sortMinimizedToEnd) { Text("Sort minimized/hidden windows to end") }
                .settingsAnnotation("Minimized and hidden windows appear after all visible windows in the switcher.")
                .settingsSearchTarget("general.sortMinimized")
        }
    }

    private var advancedOrderSection: some View {
        SettingsSection("Advanced · Order") {
            Picker("Window sort order", selection: $windowSwitcherSortOrder) {
                ForEach(WindowPreviewSortOrder.allCases) { order in
                    Text(order.localizedName).tag(order)
                }
            }
            .settingsSearchTarget("windowSwitcher.sortOrder")

            LabeledContent("Group windows by app") {
                HStack(spacing: 8) {
                    if !groupedAppsInSwitcher.isEmpty {
                        Text("\(groupedAppsInSwitcher.count) app\(groupedAppsInSwitcher.count == 1 ? "" : "s")")
                            .foregroundStyle(.secondary)
                    }
                    Button("Select…") {
                        showingGroupedAppsSheet = true
                    }
                    .buttonStyle(.settings)
                }
            }
            .settingsAnnotation("Selected apps show only their most recent window. All windows shown in active-app-only mode.")
            .settingsSearchTarget("windowSwitcher.groupByApp")
        }
    }

    private var advancedSearchSection: some View {
        SettingsSection("Advanced · Search") {
            SettingsSliderRow(
                title: "Search Fuzziness",
                value: Binding(get: { Double(searchFuzziness) }, set: { searchFuzziness = Int($0) }),
                range: 1 ... 5
            )
            .settingsAnnotation("Level 1 is exact match, level 5 is most lenient fuzzy matching. Applies to window titles and app names.")
            .disabled(!isSearchEnabled)
        }
    }

    private var advancedBehaviorSection: some View {
        SettingsSection("Advanced · Behavior") {
            Toggle(isOn: $instantWindowSwitcher) { Text("Show the switcher instantly") }
                .settingsSearchTarget("windowSwitcher.instant")
                .settingsAnnotation("May feel snappier but can cause flickering if you quickly release the key.")

            Picker(String(localized: "Mouse follows focus", comment: "Mouse follows focus setting label"), selection: $mouseFollowsFocusMode) {
                ForEach(MouseFollowsFocusMode.allCases, id: \.self) {
                    Text($0.localizedName).tag($0)
                }
            }
            .settingsSearchTarget("windowSwitcher.mouseFollowsFocus")
            .settingsAnnotation("Move the cursor to the center of the selected window.")
        }
    }

    private var advancedPlacementSection: some View {
        SettingsSection("Advanced · Placement") {
            Toggle(isOn: $enableShiftWindowSwitcherPlacement) { Text("Offset position") }
                .settingsSearchTarget("windowSwitcher.offsetPosition")

            if enableShiftWindowSwitcherPlacement {
                Toggle(isOn: $windowSwitcherAnchorToTop) { Text("Anchor to top") }
                    .settingsAnnotation("Top edge stays fixed regardless of switcher size.")

                SettingsSliderRow(
                    title: "Vertical offset",
                    value: $windowSwitcherVerticalOffsetPercent,
                    range: -80 ... 80,
                    defaultValue: 0,
                    unit: "%"
                )

                SettingsSliderRow(
                    title: "Horizontal offset",
                    value: $windowSwitcherHorizontalOffsetPercent,
                    range: -80 ... 80,
                    defaultValue: 0,
                    unit: "%"
                )
            }
        }
    }

    private var advancedLayoutSection: some View {
        SettingsSection("Advanced · Layout") {
            Toggle(isOn: Binding(
                get: { !permissionsChecker.screenRecordingPermission || disableImagePreview },
                set: { disableImagePreview = $0 }
            )) {
                Text("Always use compact list")
            }
            .settingsSearchTarget("appearance.compactMode")
            .settingsAnnotation("Thumbnails always fall back to the compact list, even with Screen Recording granted.")
            .disabled(!permissionsChecker.screenRecordingPermission)

            SettingsSliderRow(
                title: "Switch to list at",
                value: Binding(get: { Double(windowSwitcherCompactThreshold) }, set: { windowSwitcherCompactThreshold = Int($0) }),
                range: 0 ... 10,
                valueText: { $0 == 0 ? String(localized: "Disabled") : String(localized: "\(Int($0))+ windows") }
            )
            .settingsSearchTarget("appearance.compactThresholdSwitcher")
            .settingsAnnotation("With Thumbnails, switch to the compact list when the switcher shows this many windows or more. 0 turns it off.")
            .disabled(windowSwitcherLayout != .thumbnails)
        }
    }

    @ViewBuilder
    private var advancedFilterSections: some View {
        SettingsListSection(
            title: "Advanced · Window Title Filters",
            footer: "Exclude windows from capture by filtering specific text in their titles (case-insensitive).",
            items: windowTitleFilters,
            itemIcon: "textformat",
            emptyText: "No window title filters added",
            addTitle: "Add Filter",
            onAdd: { showingAddFilterSheet = true },
            onRemove: { filter in windowTitleFilters.removeAll { $0 == filter } },
            onRemoveAll: { windowTitleFilters.removeAll() }
        )
        .settingsSearchTarget("filters.windowTitle")
        .sheet(isPresented: $showingAddFilterSheet) {
            AddFilterSheet(
                isPresented: $showingAddFilterSheet,
                filterToAdd: $newFilter,
                onAdd: { filter in
                    if !filter.text.isEmpty, !windowTitleFilters.contains(where: { $0.caseInsensitiveCompare(filter.text) == .orderedSame }) {
                        windowTitleFilters.append(filter.text)
                    }
                }
            )
        }

        SettingsListSection(
            title: "Advanced · Custom Application Directories",
            footer: "Add additional directories to scan for applications. This is useful if you keep apps outside standard locations.",
            items: customAppDirectories,
            itemIcon: "folder",
            emptyText: "No custom directories added",
            addTitle: "Add Directory",
            onAdd: { showingDirectoryPicker = true },
            onRemove: { directory in customAppDirectories.removeAll { $0 == directory } },
            onRemoveAll: { customAppDirectories.removeAll() }
        )
        .settingsSearchTarget("filters.appDirectories")
        .fileImporter(
            isPresented: $showingDirectoryPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let path = urls.first?.path, !customAppDirectories.contains(path) {
                customAppDirectories.append(path)
            }
        }
    }
}
