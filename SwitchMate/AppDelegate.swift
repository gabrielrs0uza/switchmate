import ApplicationServices
import Cocoa
import Defaults
import Sparkle
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    private var appClosureObserver: WindowManipulationObservers?
    private var windowSeeder: WindowSeeder?
    private var previewCoordinator: SharedPreviewWindowCoordinator?
    private(set) var keybindHelper: KeybindHelper?
    private var statusBarItem: NSStatusItem?
    private(set) var statusMenuController: StatusBarMenuController?
    private var pausedStateObservation: Task<Void, Never>?
    private var updaterController: SPUStandardUpdaterController
    @ObservedObject var updaterState: UpdaterState

    var updater: SPUUpdater {
        updaterController.updater
    }

    #if DEBUG
        private var debugHarness: DebugTestHarness?
    #endif
    private var cinematicOverlay: CinematicOverlay?
    private var onboardingWindow: NSWindow?
    private var settingsManager: SettingsManager?

    override init() {
        let state = UpdaterState()
        updaterState = state

        let anUpdaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: state, userDriverDelegate: nil)
        updaterController = anUpdaterController

        state.updater = anUpdaterController.updater

        super.init()

        settingsManager = SettingsManager(updaterState: state)
    }

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        InteractionModeMigration.migrateIfNeeded()
        BackgroundScrollSuppressor.shared.start()
        LayoutSizeProfiles.start()
        applyAppearanceMode(Defaults[.appAppearanceMode])

        reconcileImagePreviewWithPermission()

        // Warm the app list off the main thread so the first search in the switcher finds apps at once.
        if SearchBarDisplayMode.current.isEnabled, Defaults[.launchAppsFromSearch] {
            InstalledAppIndex.shared.refreshIfNeeded()
        }

        // Set global AX timeout to prevent hangs from unresponsive apps
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.0)

        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self,
                selector: #selector(handleSystemWake),
                name: name,
                object: nil
            )
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        if Defaults[.showMenuBarIcon] {
            setupMenuBar()
        } else {
            removeMenuBar()
        }

        observeCLINotifications()

        if !Defaults[.launched] {
            handleFirstTimeLaunch()
        } else {
            let currentPreviewCoordinator = SharedPreviewWindowCoordinator()
            previewCoordinator = currentPreviewCoordinator

            appClosureObserver = WindowManipulationObservers(previewCoordinator: currentPreviewCoordinator)

            if Defaults[.enableWindowSwitcher] {
                keybindHelper = KeybindHelper(previewCoordinator: currentPreviewCoordinator)
            }

            NSScreen.migrateScreenIdentifier(.pinnedScreenIdentifier)

            if updater.automaticallyChecksForUpdates {
                print("AppDelegate: Automatic updates enabled, checking in background.")
                updater.checkForUpdatesInBackground()
            }
        }

        Task(priority: .high) { [weak self] in
            guard self != nil else { return }

            await WindowUtil.updateAllWindowsInCurrentSpace()
        }

        // Cold-start: seed all windows (including minimized and other Spaces) and start live AX tracker
        let seeder = WindowSeeder()
        seeder.run()
        windowSeeder = seeder

        if Defaults[.reopenSettingsAfterRestart] {
            Defaults[.reopenSettingsAfterRestart] = false
            openSettingsWindow(nil)
        }

        #if DEBUG
            debugHarness = DebugTestHarness(hooks: .init(
                simulateWake: { [weak self] in self?.handleSystemWake() },
                resetKeybind: { [weak self] in self?.keybindHelper?.reset() },
                switcherSessionActive: { [weak self] in self?.previewCoordinator?.windowSwitcherCoordinator.isKeybindSessionActive ?? false },
                previewVisible: { [weak self] in self?.previewCoordinator?.isVisible ?? false },
                previewWindowCount: { [weak self] in self?.previewCoordinator?.windowSwitcherCoordinator.windows.count ?? 0 }
            ))
        #endif
    }

    // Clear the onboarding skip's disableImagePreview only when permission was newly granted since last launch, so skip-then-grant users get previews back without overriding a deliberate "Always use compact mode" choice.
    private func reconcileImagePreviewWithPermission() {
        let hasPermission = WindowUtil.hasScreenRecordingPermission()
        let hadPermission = Defaults[.lastKnownScreenRecordingPermission]
        Defaults[.lastKnownScreenRecordingPermission] = hasPermission

        if hasPermission, !hadPermission, Defaults[.disableImagePreview] {
            Defaults[.disableImagePreview] = false
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if reopenEventIsFromSystemContextDaemon() {
            DebugLogger.log("Reopen", details: "Ignoring reopen event from system context daemon")
            return false
        }
        openSettingsWindow(nil)
        return false
    }

    private func reopenEventIsFromSystemContextDaemon() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              let pid = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value,
              pid > 0
        else { return false }
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
        return String(cString: buffer).hasSuffix("/intelligencecontextd")
    }

    func applicationWillTerminate(_ notification: Notification) {
        wakeRecoveryTask?.cancel()
        WindowUtil.saveWindowOrderFromCache()
        URLCache.shared.removeAllCachedResponses()
    }

    // MARK: - CLI bridge

    /// Listens for the `switchmate` CLI, which runs in a separate headless process.
    private func observeCLINotifications() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            self,
            selector: #selector(handleCLISettingsDidChange),
            name: SwitchMateCLI.settingsDidChangeNotification,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
        center.addObserver(
            self,
            selector: #selector(handleCLICommand(_:)),
            name: SwitchMateCLI.commandNotification,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    /// Applies settings written by the CLI to the parts of the app that don't read them on demand.
    @objc private func handleCLISettingsDidChange() {
        MainActor.assumeIsolated {
            UserDefaults.standard.synchronize()
            applyAppearanceMode(Defaults[.appAppearanceMode])

            if Defaults[.showMenuBarIcon] {
                setupMenuBar()
            } else {
                removeMenuBar()
            }

            reconcileSwitcherServices()
            statusMenuController?.refresh()
        }
    }

    /// Brings the shortcut and trackpad listeners in line with settings changed outside Settings
    /// (the CLI, Quick Setup, the menu bar menu): pausing takes effect at once, resuming too.
    @MainActor
    private func reconcileSwitcherServices() {
        // The switcher may have been turned on after a launch that skipped its setup.
        if Defaults[.enableWindowSwitcher], keybindHelper == nil, let previewCoordinator {
            keybindHelper = KeybindHelper(previewCoordinator: previewCoordinator)
        }
        keybindHelper?.reconcileAfterExternalSettingsChange()
    }

    @objc private func handleCLICommand(_ notification: Notification) {
        MainActor.assumeIsolated {
            switch notification.object as? String {
            case "show":
                _ = SwitchMateCommands.showSwitcher()
            case "hide":
                SwitchMateCommands.hideSwitcher()
            case "permissions":
                SwitchMateCLI.postPermissionsReply()
            default:
                break
            }
        }
    }

    func setupMenuBar() {
        guard statusBarItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusBarItem = item
        guard let button = item.button else {
            print("Failed to create status bar button")
            return
        }

        if let icon = NSImage(named: .logo) {
            let iconSize = NSStatusBar.system.thickness * 0.9
            let resizedIcon = icon.resizedToFit(in: NSSize(width: iconSize, height: iconSize))
            resizedIcon.isTemplate = true
            button.image = resizedIcon
        } else {
            print("Failed to load icon")
        }

        let controller = StatusBarMenuController(
            registry: SwitchMateCLIRegistry(defaults: .standard),
            statusButton: button,
            actions: .init(
                showSwitcher: { _ = SwitchMateCommands.showSwitcher() },
                openSettings: { [weak self] in self?.openSettingsWindow(nil) },
                checkForUpdates: { [weak self] in self?.updater.checkForUpdates() },
                restart: { [weak self] in self?.restartApp() },
                quit: { [weak self] in self?.quitApp() },
                settingsDidChange: { [weak self] in self?.reconcileSwitcherServices() }
            )
        )
        statusMenuController = controller
        item.menu = controller.menu

        // Keeps the dimmed "paused" icon current when Settings or the CLI pause or resume.
        pausedStateObservation = Task { @MainActor [weak controller] in
            for await _ in Defaults.updates(.enableWindowSwitcher, initial: false) {
                controller?.refresh()
            }
        }
    }

    func removeMenuBar() {
        pausedStateObservation?.cancel()
        pausedStateObservation = nil
        statusMenuController = nil
        guard let statusBarItem else { return }
        NSStatusBar.system.removeStatusItem(statusBarItem)
        self.statusBarItem = nil
    }

    private var wakeRecoveryTask: Task<Void, Never>?
    private var screenParametersDebounce: DispatchWorkItem?

    @objc private func handleScreenParametersChanged() {
        screenParametersDebounce?.cancel()
        let workItem = DispatchWorkItem { [weak self] in self?.handleSystemWake() }
        screenParametersDebounce = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: workItem)
    }

    @objc private func handleSystemWake() {
        wakeRecoveryTask?.cancel()

        wakeRecoveryTask = Task {
            var delay: UInt64 = 1_000_000_000 // 1s
            var totalWaited: UInt64 = 0
            let maxWait: UInt64 = 15_000_000_000 // 15s

            while !Task.isCancelled, totalWaited < maxWait {
                try? await Task.sleep(nanoseconds: delay)
                guard !Task.isCancelled else { return }
                totalWaited += delay

                if isAccessibilityReady() {
                    DebugLogger.log("Wake recovery", details: "AX canary passed after \(totalWaited / 1_000_000)ms")
                    break
                }

                DebugLogger.log("Wake recovery", details: "AX canary failed after \(totalWaited / 1_000_000)ms, backing off")
                delay = min(delay * 2, maxWait - totalWaited)
            }

            guard !Task.isCancelled else { return }

            await MainActor.run { [weak self] in
                self?.recoverObserversAndTaps()
            }
        }
    }

    func recoverObserversAndTaps() {
        keybindHelper?.recover()
        appClosureObserver?.reset()
    }

    @objc func openSettingsWindow(_ sender: Any?) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        settingsManager?.showSettings()
    }

    func closeSettingsWindow() {
        settingsManager?.close()
    }

    func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    func restartApp() {
        Process.launchedProcess(launchPath: "/usr/bin/open", arguments: ["-n", Bundle.main.bundlePath])
        quitApp()
    }

    private func handleFirstTimeLaunch() {
        let currentMouseLocation = CGEvent(source: nil)?.location ?? .zero
        let screen = NSScreen.screenFromQuartzPoint(currentMouseLocation)

        if !animationsEnabled {
            showOnboardingWindow(on: screen)
            return
        }

        let overlay = CinematicOverlay(screen: screen) { [weak self] in
            self?.cinematicOverlay = nil
            self?.showOnboardingWindow(on: screen)
        }
        cinematicOverlay = overlay
        overlay.orderFront(nil)
        overlay.fadeIn()
    }

    private func showOnboardingWindow(on screen: NSScreen) {
        let newWindow = SwiftUIWindow(
            styleMask: [.titled, .closable, .fullSizeContentView],
            content: {
                FirstTimeView()
            }
        )
        newWindow.isReleasedWhenClosed = false

        let customToolbar = NSToolbar()
        customToolbar.showsBaselineSeparator = false
        newWindow.titlebarAppearsTransparent = true
        newWindow.titleVisibility = .hidden
        newWindow.toolbarStyle = .unified
        newWindow.styleMask.insert(.titled)
        newWindow.toolbar = customToolbar
        newWindow.isOpaque = false

        newWindow.standardWindowButton(.closeButton)?.isHidden = false
        newWindow.standardWindowButton(.miniaturizeButton)?.isHidden = true
        newWindow.standardWindowButton(.zoomButton)?.isHidden = true

        newWindow.level = .floating

        let screenFrame = screen.visibleFrame
        let windowOrigin = NSPoint(
            x: screenFrame.midX - newWindow.frame.width / 2,
            y: screenFrame.midY - newWindow.frame.height / 2
        )

        newWindow.setFrameOrigin(windowOrigin)
        newWindow.isMovableByWindowBackground = true
        onboardingWindow = newWindow

        newWindow.alphaValue = 0
        newWindow.show()
        newWindow.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            newWindow.animator().alphaValue = 1
        }
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window == onboardingWindow {
            onboardingWindow = nil
        }
    }
}
