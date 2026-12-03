import AppKit
import Defaults
import LaunchAtLogin
import SwiftUI

struct GeneralSettingsView: View {
    @ObservedObject var updaterState: UpdaterState
    @StateObject private var permissionsChecker = PermissionsChecker()

    @Default(.showMenuBarIcon) var showMenuBarIcon
    @Default(.showAnimations) var showAnimations
    @Default(.showSettingsDescriptions) var showSettingsDescriptions
    @Default(.enableWindowSwitcher) var enableWindowSwitcher

    @Default(.windowProcessingDebounceInterval) var windowProcessingDebounceInterval
    @Default(.raisedWindowLevel) var raisedWindowLevel
    @Default(.disableMinWindowSizeFilter) var disableMinWindowSizeFilter
    @Default(.openNewWindowForWindowlessApps) var openNewWindowForWindowlessApps
    @Default(.windowImageCaptureQuality) var windowImageCaptureQuality
    @Default(.screenCaptureCacheLifespan) var screenCaptureCacheLifespan
    @Default(.windowPreviewImageScale) var windowPreviewImageScale
    @Default(.livePreviewStreamKeepAlive) var livePreviewStreamKeepAlive

    @FocusState private var isKeepAliveFieldFocused: Bool
    @State private var lastKeepAliveDuration: Int = 5
    @State private var keepAliveDurationText = "5"

    init(updaterState: UpdaterState) {
        self.updaterState = updaterState
    }

    var body: some View {
        SettingsFormView {
            permissionsSection
            startupSection
            updatesSection
            backupSection
            aboutSection

            SettingsAdvancedGroup(tab: .general) {
                advancedAppSection
                advancedPerformanceSection
                advancedCaptureSection
                advancedLiveVideoSection
                advancedResetSection
            }
        }
        .onAppear {
            if livePreviewStreamKeepAlive > 0 {
                lastKeepAliveDuration = livePreviewStreamKeepAlive
                keepAliveDurationText = "\(livePreviewStreamKeepAlive)"
            }
        }
    }

    // MARK: - Permissions

    private var permissionsSection: some View {
        SettingsSection("Permissions", footer: "Changes to permissions can need an app restart to take effect.") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12, alignment: .top)], spacing: 12) {
                PermissionTile(
                    title: "Accessibility",
                    detail: "Needed for the switcher shortcut and for focusing windows.",
                    systemImage: "accessibility",
                    color: .blue,
                    isGranted: permissionsChecker.accessibilityPermission,
                    grant: { SystemPreferencesHelper.openAccessibilityPreferences() }
                )
                .settingsSearchTarget("support.accessibility")

                PermissionTile(
                    title: "Screen Recording",
                    detail: "Needed for the Thumbnails layout. App Icons and Compact List work without it.",
                    systemImage: "record.circle",
                    color: .red,
                    isGranted: permissionsChecker.screenRecordingPermission,
                    grant: { SystemPreferencesHelper.openScreenRecordingPreferences() }
                )
                .settingsSearchTarget("support.screenRecording")
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Startup

    private var startupSection: some View {
        SettingsSection("Startup") {
            LaunchAtLogin.Toggle(String(localized: "Launch SwitchMate at login"))
                .settingsSearchTarget("general.launchAtLogin")

            Toggle(isOn: $showMenuBarIcon) { Text("Show menu bar icon") }
                .settingsSearchTarget("general.menuBarIcon")
                .onChange(of: showMenuBarIcon) { isOn in
                    let appDelegate = NSApplication.shared.delegate as! AppDelegate
                    if isOn {
                        appDelegate.setupMenuBar()
                    } else {
                        appDelegate.removeMenuBar()
                    }
                }

            Toggle(isOn: Binding(get: { !showAnimations }, set: { showAnimations = !$0 })) {
                Text("Reduce motion")
            }
            .settingsSearchTarget("general.reduceMotion")
        }
    }

    // MARK: - Updates

    private var updatesSection: some View {
        SettingsSection("Updates") {
            LabeledContent {
                HStack(spacing: 10) {
                    updateStatusBadge
                    Button("Check Now") {
                        updaterState.checkForUpdates()
                    }
                    .buttonStyle(.settings)
                    .disabled(!updaterState.canCheckForUpdates)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SwitchMate \(updaterState.currentVersion)")
                    Text(lastCheckDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .settingsSearchTarget("support.checkForUpdates")

            Toggle(isOn: Binding(
                get: { updaterState.isAutomaticChecksEnabled },
                set: { _ in updaterState.toggleAutomaticChecks() }
            )) {
                Text("Check for updates automatically")
            }
            .settingsSearchTarget("support.automaticUpdates")
        }
    }

    private var lastCheckDescription: String {
        if let lastCheck = updaterState.lastUpdateCheckDate {
            let formatted = lastCheck.formatted(date: .abbreviated, time: .shortened)
            return String(localized: "Last checked: \(formatted)")
        }
        return String(localized: "No recent checks")
    }

    @ViewBuilder
    private var updateStatusBadge: some View {
        switch updaterState.updateStatus {
        case .noUpdates:
            Label("Up to Date", systemImage: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.green)
        case .checking:
            ProgressView()
                .controlSize(.small)
        case let .available(version, _, _):
            Label("v\(version) available", systemImage: "arrow.down.circle.fill")
                .font(.callout)
                .foregroundStyle(.blue)
        case let .error(message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.red)
                .lineLimit(1)
        }
    }

    // MARK: - Backup

    private var backupSection: some View {
        SettingsSection("Backup", footer: "Settings are saved as a JSON file you can keep in iCloud Drive or a dotfiles repository. Importing replaces your current settings and restarts SwitchMate.") {
            LabeledContent("Settings file") {
                HStack(spacing: 8) {
                    Button("Export Settings…") { SettingsBackupManager.exportSettings() }
                        .buttonStyle(.settings)
                        .settingsSearchTarget("general.exportSettings")
                    Button("Import Settings…") { SettingsBackupManager.importSettings() }
                        .buttonStyle(.settings)
                        .settingsSearchTarget("general.importSettings")
                }
            }
        }
    }

    // MARK: - About

    private var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    }

    private var aboutSection: some View {
        SettingsSection("About") {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 52, height: 52)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "SwitchMate")
                        .font(.title3.weight(.semibold))
                    Text("Version \(updaterState.currentVersion) (\(buildNumber))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text("Free and open source under the GNU GPL v3.0.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
            }
            .padding(.vertical, 4)

            HStack(spacing: 8) {
                AboutLinkButton(title: "GitHub", systemImage: "chevron.left.forwardslash.chevron.right", destination: Links.repository)
                    .settingsSearchTarget("support.sourceCode")
                AboutLinkButton(title: "Releases", systemImage: "shippingbox", destination: Links.releases)
                    .settingsSearchTarget("support.releases")
                AboutLinkButton(title: "Report an Issue", systemImage: "ladybug", destination: Links.issues)
                    .settingsSearchTarget("support.reportIssue")
                AboutLinkButton(title: "License (GPL-3.0)", systemImage: "doc.text", destination: Links.license)
                    .settingsSearchTarget("support.license")
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Advanced

    private var advancedAppSection: some View {
        SettingsSection("Advanced · App") {
            Toggle(isOn: $showSettingsDescriptions) { Text("Show setting descriptions") }
                .settingsSearchTarget("general.showSettingDescriptions")
                .settingsAnnotation("Explain what each setting does underneath its row.")

            DebugLoggingRow()
                .settingsSearchTarget("support.debugLogging")

            Toggle(isOn: $enableWindowSwitcher) { Text("Window switcher on") }
                .settingsSearchTarget("windowSwitcher.enable")
                .settingsAnnotation("Turning the switcher off disables its shortcut and swipes. SwitchMate restarts to apply the change.")
                .onChange(of: enableWindowSwitcher) { _ in askUserToRestartApplication() }
        }
    }

    private var advancedPerformanceSection: some View {
        SettingsSection("Advanced · Performance") {
            SettingsSliderRow(
                title: "Wait before refreshing the window list",
                value: $windowProcessingDebounceInterval,
                range: 0 ... 3,
                unit: " s",
                step: 0.1,
                decimals: 1,
                onEditingChanged: { isEditing in
                    if !isEditing {
                        askUserToRestartApplication()
                    }
                }
            )
            .settingsSearchTarget("advanced.debounce")

            Toggle(isOn: $raisedWindowLevel) { Text("Show switcher above other floating windows") }
                .settingsSearchTarget("advanced.raisedLevel")
                .onChange(of: raisedWindowLevel) { _ in askUserToRestartApplication() }

            Toggle(isOn: $disableMinWindowSizeFilter) { Text("Show small windows (under 100px)") }
                .settingsSearchTarget("advanced.smallWindows")
                .settingsAnnotation("Includes small windows like Finder's copy progress dialog in the switcher.")

            Toggle(isOn: $openNewWindowForWindowlessApps) {
                Text(String(localized: "Open a new window when selecting windowless apps", comment: "Setting to auto-open new window for apps with no windows"))
            }
            .settingsSearchTarget("advanced.openNewWindow")
            .settingsAnnotation("Sends ⌘N to open a new window when you pick an app with no windows. When off, the app is reopened the way clicking its Dock icon does, which brings back its main window.")
        }
    }

    private var advancedCaptureSection: some View {
        SettingsSection("Advanced · Thumbnail Capture") {
            Picker("Capture quality", selection: $windowImageCaptureQuality) {
                ForEach(WindowImageCaptureQuality.allCases, id: \.self) { quality in
                    Text(quality.localizedName).tag(quality)
                }
            }
            .settingsSearchTarget("advanced.captureQuality")

            SettingsSliderRow(
                title: "Keep captured images for",
                value: $screenCaptureCacheLifespan,
                range: 0 ... 60,
                unit: " s",
                step: 10
            )
            .settingsSearchTarget("advanced.cacheLifespan")

            SettingsSliderRow(
                title: "Thumbnail sharpness",
                value: $windowPreviewImageScale,
                range: 1 ... 4,
                step: 1,
                valueText: { Self.sharpnessLabel(for: Int($0)) }
            )
            .settingsSearchTarget("advanced.imageScale")
            .settingsAnnotation("Sharpest captures at full resolution; lighter settings use less memory.")
        }
    }

    private static func sharpnessLabel(for scale: Int) -> String {
        switch scale {
        case 1: String(localized: "Sharpest", comment: "Thumbnail resolution scale 1")
        case 2: String(localized: "Sharp", comment: "Thumbnail resolution scale 2")
        case 3: String(localized: "Light", comment: "Thumbnail resolution scale 3")
        default: String(localized: "Lightest", comment: "Thumbnail resolution scale 4")
        }
    }

    private var advancedLiveVideoSection: some View {
        SettingsSection("Advanced · Live Video Tuning") {
            Picker("Stream keep-alive", selection: keepAliveModeBinding) {
                Text("Immediately close").tag(0)
                Text("Close after a delay").tag(1)
                Text("Keep Open").tag(-1)
            }
            .onChange(of: livePreviewStreamKeepAlive) { newValue in
                if newValue > 0 {
                    lastKeepAliveDuration = newValue
                    keepAliveDurationText = "\(newValue)"
                }
                if newValue == 0 {
                    Task { await LiveCaptureManager.shared.stopAllStreams() }
                }
            }
            .settingsAnnotation("How long to keep live video streams active after closing the switcher. Longer means faster reopening but uses more resources.")
            .settingsSearchTarget("advanced.streamKeepAlive")

            if livePreviewStreamKeepAlive > 0 {
                LabeledContent("Close after") {
                    HStack(spacing: 6) {
                        TextField("", text: $keepAliveDurationText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 48)
                            .multilineTextAlignment(.trailing)
                            .focused($isKeepAliveFieldFocused)
                            .onSubmit { commitKeepAliveDurationText() }
                            .onChange(of: keepAliveDurationText) { _ in updateKeepAliveDurationFromText() }
                            .onChange(of: isKeepAliveFieldFocused) { focused in
                                if !focused { commitKeepAliveDurationText() }
                            }
                        Text("seconds")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var advancedResetSection: some View {
        SettingsSection("Advanced · Reset and Quit") {
            LabeledContent("Reset all settings to defaults") {
                Button("Reset…", role: .destructive) { showResetConfirmation() }
                    .buttonStyle(.settings)
            }
            .settingsAnnotation("Every setting goes back to its default. This can't be undone.")

            LabeledContent("Quit SwitchMate") {
                Button("Quit") { (NSApplication.shared.delegate as! AppDelegate).quitApp() }
                    .buttonStyle(.settings)
            }
        }
    }

    // MARK: - Helpers

    private func showResetConfirmation() {
        MessageUtil.showAlert(title: String(localized: "Reset to Defaults"), message: String(localized: "Are you sure you want to reset all settings to their default values?"), actions: [.ok, .cancel]) { action in
            if action == .ok {
                Defaults.removeAll()
                Defaults[.launched] = true
                askUserToRestartApplication()
            }
        }
    }

    private var keepAliveModeBinding: Binding<Int> {
        Binding(
            get: { livePreviewStreamKeepAlive > 0 ? 1 : livePreviewStreamKeepAlive },
            set: { mode in setKeepAliveMode(mode == 1 ? lastKeepAliveDuration : mode) }
        )
    }

    private func setKeepAliveMode(_ value: Int) {
        livePreviewStreamKeepAlive = value
        isKeepAliveFieldFocused = false
        if value > 0 {
            lastKeepAliveDuration = value
            keepAliveDurationText = "\(value)"
        }
    }

    private func updateKeepAliveDurationFromText() {
        guard let duration = positiveKeepAliveDuration() else { return }
        lastKeepAliveDuration = duration
        if livePreviewStreamKeepAlive > 0 {
            livePreviewStreamKeepAlive = duration
        }
    }

    private func commitKeepAliveDurationText() {
        guard let duration = positiveKeepAliveDuration() else {
            keepAliveDurationText = "\(lastKeepAliveDuration)"
            return
        }
        lastKeepAliveDuration = duration
        keepAliveDurationText = "\(duration)"
        if livePreviewStreamKeepAlive > 0 {
            livePreviewStreamKeepAlive = duration
        }
    }

    private func positiveKeepAliveDuration() -> Int? {
        let text = keepAliveDurationText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let duration = Int(text) else { return nil }
        return max(1, duration)
    }
}

/// A compact link chip for the About card.
private struct AboutLinkButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let destination: URL

    var body: some View {
        Link(destination: destination) {
            Label(title, systemImage: systemImage)
                .font(.callout)
        }
        .buttonStyle(.settings)
        .help(destination.absoluteString)
    }
}

private struct DebugLoggingRow: View {
    @Default(.debugMode) var debugMode

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $debugMode) {
                Text("Debug logging")
            }
            .settingsAnnotation("Capture performance metrics for troubleshooting.")

            if debugMode {
                HStack(spacing: 12) {
                    Button("Export Logs") {
                        if let url = DebugLogger.exportLogs() {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                    }
                    .buttonStyle(.settings)

                    Button("Clear Logs") {
                        DebugLogger.clearLogs()
                    }
                    .buttonStyle(.settings)
                }
            }
        }
    }
}
