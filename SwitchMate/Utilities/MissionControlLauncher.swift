import AppKit
import Darwin
import Foundation

/// Opens macOS Mission Control reliably on SIP-enabled systems without requiring synthetic
/// keyboard shortcuts or macOS trackpad gestures to be enabled.
///
/// Uses Apple's private `CoreDockSendNotification("com.apple.expose.awake", 0)` (the exact
/// call made by `/System/Applications/Mission Control.app`) resolved once via `dlsym`, with
/// an automatic public `NSWorkspace.shared.openApplication` fallback to `com.apple.exposelauncher`.
enum MissionControlLauncher {
    enum LaunchResult: Equatable {
        case coreDock
        case workspaceFallback
        case unavailable
    }

    static let notificationName = "com.apple.expose.awake" as CFString
    static let bundleIdentifier = "com.apple.exposelauncher"
    static let fallbackApplicationURL = URL(fileURLWithPath: "/System/Applications/Mission Control.app")

    /// Short lead time between ordering SwitchMate's panels out and invoking Mission Control so
    /// WindowServer composites SwitchMate away before Mission Control captures its zoom snapshot.
    static let dismissLeadDelay: TimeInterval = 0.02

    private typealias CoreDockSendNotificationFunction = @convention(c) (CFString, Int32) -> Void

    private static let hiServicesPath =
        "/System/Library/Frameworks/ApplicationServices.framework/Versions/A/Frameworks/HIServices.framework/HIServices"

    private static let resolvedCoreDockSendNotification: CoreDockSendNotificationFunction? = {
        if let handle = dlopen(hiServicesPath, RTLD_LAZY),
           let symbol = dlsym(handle, "CoreDockSendNotification")
        {
            return unsafeBitCast(symbol, to: CoreDockSendNotificationFunction.self)
        }
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CoreDockSendNotification") {
            return unsafeBitCast(symbol, to: CoreDockSendNotificationFunction.self)
        }
        return nil
    }()

    /// Dismisses SwitchMate synchronously on the main actor, waits briefly for WindowServer to
    /// composite the panels out, and then triggers Mission Control.
    @MainActor
    static func open(
        dismissSwitcher: @MainActor () -> Void,
        leadDelay: TimeInterval = dismissLeadDelay,
        schedule: (@escaping @MainActor () -> Void) -> Void = { action in
            DispatchQueue.main.asyncAfter(deadline: .now() + dismissLeadDelay) {
                MainActor.assumeIsolated { action() }
            }
        },
        trigger: @escaping @MainActor () -> LaunchResult = {
            MissionControlState.recordLaunchTriggered()
            WindowManipulationObservers.didTriggerMissionControl()
            return triggerSystemMissionControl()
        }
    ) {
        dismissSwitcher()
        if leadDelay <= 0 {
            _ = trigger()
            return
        }
        schedule {
            _ = trigger()
        }
    }

    /// Triggers Mission Control immediately via `CoreDockSendNotification`, falling back to
    /// launching `com.apple.exposelauncher` through `NSWorkspace`.
    @discardableResult
    static func triggerSystemMissionControl(
        sendCoreDockNotification: ((CFString) -> Bool)? = nil,
        openWorkspaceApplication: ((URL) -> Bool)? = nil
    ) -> LaunchResult {
        let coreDockSender = sendCoreDockNotification ?? defaultCoreDockSender
        if coreDockSender(notificationName) {
            return .coreDock
        }

        let workspaceOpener = openWorkspaceApplication ?? defaultWorkspaceOpener
        if let appURL = resolvedMissionControlApplicationURL(), workspaceOpener(appURL) {
            return .workspaceFallback
        }

        return .unavailable
    }

    static func resolvedMissionControlApplicationURL(
        lookupBundleURL: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) },
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> URL? {
        if let bundleURL = lookupBundleURL(bundleIdentifier) {
            return bundleURL
        }
        if fileExists(fallbackApplicationURL.path) {
            return fallbackApplicationURL
        }
        return nil
    }

    private static func defaultCoreDockSender(_ notification: CFString) -> Bool {
        guard let fn = resolvedCoreDockSendNotification else { return false }
        fn(notification, 0)
        return true
    }

    private static func defaultWorkspaceOpener(_ appURL: URL) -> Bool {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.createsNewApplicationInstance = false
        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { _, error in
            if let error {
                DebugLogger.log("MissionControlLauncher", details: "Fallback open failed: \(error.localizedDescription)")
            }
        }
        return true
    }
}

/// Snapshot of a Core Graphics window entry used to classify Mission Control / Exposé overlays.
struct MissionControlWindowDescriptor: Equatable {
    let ownerName: String
    let ownerPID: pid_t?
    let windowName: String?
    let layer: Int
    let bounds: CGRect
    let alpha: Double

    init(
        ownerName: String,
        ownerPID: pid_t? = nil,
        windowName: String? = nil,
        layer: Int,
        bounds: CGRect,
        alpha: Double = 1.0
    ) {
        self.ownerName = ownerName
        self.ownerPID = ownerPID
        self.windowName = windowName
        self.layer = layer
        self.bounds = bounds
        self.alpha = alpha
    }

    init?(cgWindowInfo: [String: Any]) {
        guard let ownerName = cgWindowInfo[kCGWindowOwnerName as String] as? String,
              let layer = (cgWindowInfo[kCGWindowLayer as String] as? NSNumber)?.intValue,
              let boundsDict = cgWindowInfo[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: boundsDict)
        else {
            return nil
        }

        let ownerPID = (cgWindowInfo[kCGWindowOwnerPID as String] as? NSNumber).map { pid_t($0.int32Value) }
        let windowName = cgWindowInfo[kCGWindowName as String] as? String
        let alpha = (cgWindowInfo[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0

        self.init(
            ownerName: ownerName,
            ownerPID: ownerPID,
            windowName: windowName,
            layer: layer,
            bounds: bounds,
            alpha: alpha
        )
    }
}

/// Fast, SIP-safe detector for active macOS Mission Control / Exposé sessions.
///
/// Inspects on-screen WindowServer entries owned by `WindowManager` (macOS 15–27+) or `Dock`
/// (macOS 13–14) while excluding normal desktop fixtures such as the Dock bar (`layer == 20`),
/// desktop wallpaper (`layer < 0`), and small edge handles (`layer == 0` / `layer == 16`).
enum MissionControlState {
    /// Short grace interval right after `MissionControlLauncher.open()` so captures cannot sneak
    /// in while Mission Control is animating into view before its overlay windows appear.
    static let launchGraceInterval: TimeInterval = 0.55

    private static let lock = NSLock()
    private static var lastLaunchTriggerTime: Date?
    private static var _activeStateOverride: (() -> Bool)?

    /// Test-only hook to deterministically simulate active/inactive Mission Control.
    static var activeStateOverride: (() -> Bool)? {
        get { lock.withLock { _activeStateOverride } }
        set { lock.withLock { _activeStateOverride = newValue } }
    }

    static func recordLaunchTriggered(at date: Date = Date()) {
        lock.withLock {
            lastLaunchTriggerTime = date
        }
    }

    static func clearLaunchGrace() {
        lock.withLock {
            lastLaunchTriggerTime = nil
        }
    }

    static func isWithinLaunchGrace(now: Date = Date()) -> Bool {
        lock.withLock {
            guard let triggerTime = lastLaunchTriggerTime else { return false }
            let elapsed = now.timeIntervalSince(triggerTime)
            if elapsed < 0 || elapsed >= launchGraceInterval {
                lastLaunchTriggerTime = nil
                return false
            }
            return true
        }
    }

    /// Returns `true` while Mission Control or Exposé is actively transforming windows on screen,
    /// or during the brief launch grace interval right after SwitchMate triggers Mission Control.
    static func isActive(now: Date = Date()) -> Bool {
        if let override = activeStateOverride {
            return override()
        }
        if isWithinLaunchGrace(now: now) {
            return true
        }
        return isOverlayActive()
    }

    /// Queries WindowServer for currently on-screen Mission Control / Exposé overlay windows.
    static func isOverlayActive() -> Bool {
        guard let rawList = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        let descriptors = rawList.compactMap(MissionControlWindowDescriptor.init(cgWindowInfo:))
        let screenSizes = NSScreen.screens.map(\.frame.size)
        return isMissionControlActive(windows: descriptors, screenSizes: screenSizes)
    }

    /// Pure window-list classifier for Mission Control / Exposé overlays.
    ///
    /// Verified live on macOS 27.2:
    /// - Normal desktop: `WindowManager` only shows wallpaper (`layer < 0`) and small handles
    ///   (`layer == 0`), and `Dock` shows its regular bar (`layer == 20`, `name == nil`).
    /// - Active Mission Control: `WindowManager` (macOS 15–27+) or `Dock` (macOS 13–14) maps
    ///   full-display Exposé overlays (`layer == 18` or `19`) and/or a full-width Spaces Bar strip
    ///   (`layer == 14`).
    static func isMissionControlActive(
        windows: [MissionControlWindowDescriptor],
        screenSizes: [CGSize] = [],
        dockPIDs: Set<pid_t> = [],
        windowManagerPIDs: Set<pid_t> = []
    ) -> Bool {
        for window in windows {
            guard window.alpha > 0.01, window.bounds.width > 0, window.bounds.height > 0 else {
                continue
            }

            let isWindowManager = window.ownerName == "WindowManager"
                || (window.ownerPID.map { windowManagerPIDs.contains($0) } ?? false)
            let isDock = window.ownerName == "Dock"
                || (window.ownerPID.map { dockPIDs.contains($0) } ?? false)
            guard isWindowManager || isDock else { continue }

            // Exclude wallpaper/desktop layers and layer-0 handles.
            guard window.layer > 0 else { continue }

            // Explicit Mission Control title (defensive across macOS versions).
            if let name = window.windowName?.trimmingCharacters(in: .whitespacesAndNewlines),
               name.caseInsensitiveCompare("Mission Control") == .orderedSame
            {
                return true
            }

            // Full-display Mission Control / App Exposé backdrop overlay (layer 18 or 19, strictly below Dock's layer 20).
            if window.layer == 18 || window.layer == 19 {
                if matchesDisplayOverlay(bounds: window.bounds, screenSizes: screenSizes) {
                    return true
                }
            }

            // Mission Control Spaces Bar strip across the top of a display (layer 14).
            if window.layer == 14 {
                if matchesSpacesBarStrip(bounds: window.bounds, screenSizes: screenSizes) {
                    return true
                }
            }
        }
        return false
    }

    private static func matchesDisplayOverlay(bounds: CGRect, screenSizes: [CGSize]) -> Bool {
        guard bounds.width >= 300, bounds.height >= 200 else { return false }
        guard !screenSizes.isEmpty else { return true }
        return screenSizes.contains { screenSize in
            screenSize.width > 0 && screenSize.height > 0
                && bounds.width >= screenSize.width * 0.9
                && bounds.height >= screenSize.height * 0.9
        }
    }

    private static func matchesSpacesBarStrip(bounds: CGRect, screenSizes: [CGSize]) -> Bool {
        guard bounds.width >= 300, bounds.height >= 40, bounds.height <= 400 else { return false }
        guard !screenSizes.isEmpty else { return true }
        return screenSizes.contains { screenSize in
            screenSize.width > 0 && bounds.width >= screenSize.width * 0.9
        }
    }
}
