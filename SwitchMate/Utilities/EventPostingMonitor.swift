import ApplicationServices
import Cocoa
import IOKit

/// Watches whether this process can still post and tap input events.
///
/// macOS silently stops delivering events to a tap when the Accessibility grant is revoked or
/// goes stale (for example after an update re-signs the app). The monitor posts a private canary
/// event to itself after user input; two misses in a row mean posting is refused, and the owner
/// is asked to rebuild its taps. It also drives the Accessibility prompt and the restart request
/// once the grant arrives.
final class EventPostingMonitor {
    private static let postingCanarySubtype: Int16 = 0x0D0D
    private static let checkInterval: TimeInterval = 5.0

    private(set) var canPostEvents = true
    /// Called on the main thread when `canPostEvents` flips, so event taps can be rebuilt.
    var onPostingAbilityChanged: (() -> Void)?

    private var canaryMonitor: Any?
    private var healthCheckTimer: Timer?
    private var canaryPending = false
    private var canaryMisses = 0
    private var lastCanaryUptime: TimeInterval = 0
    private var accessibilityPromptShown = false
    private var awaitingAccessibilityGrant = false

    init() {
        canaryMonitor = NSEvent.addLocalMonitorForEvents(matching: .applicationDefined) { [weak self] event in
            guard event.subtype.rawValue == EventPostingMonitor.postingCanarySubtype else { return event }
            self?.canaryArrived()
            return nil
        }
        healthCheckTimer = Timer.scheduledTimer(withTimeInterval: Self.checkInterval, repeats: true) { [weak self] _ in
            self?.performHealthCheck()
        }
        promptForAccessibilityIfNeeded()
    }

    deinit {
        if let canaryMonitor {
            NSEvent.removeMonitor(canaryMonitor)
        }
        healthCheckTimer?.invalidate()
    }

    private func promptForAccessibilityIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        // The health check keeps watching for the grant; show the prompt once per launch.
        awaitingAccessibilityGrant = true
        guard !accessibilityPromptShown else { return }
        accessibilityPromptShown = true
        MessageUtil.showAlert(
            title: String(localized: "Accessibility Permissions Required"),
            message: String(localized: "You need to enable accessibility permissions for SwitchMate to function, click OK to open System Settings. A restart is required after granting permissions."),
            actions: [.ok, .cancel],
            completion: { _ in
                SystemPreferencesHelper.openAccessibilityPreferences()
            }
        )
    }

    private func performHealthCheck() {
        if awaitingAccessibilityGrant {
            if AXIsProcessTrusted() {
                awaitingAccessibilityGrant = false
                askUserToRestartApplication()
            }
            return
        }

        if hasInputSinceLastCanary {
            sendCanary()
        }
    }

    private var hasInputSinceLastCanary: Bool {
        guard let idle = Self.hidIdleSeconds else { return true }
        return idle + 0.5 < ProcessInfo.processInfo.systemUptime - lastCanaryUptime
    }

    private static var hidIdleSeconds: TimeInterval? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        let idle = IORegistryEntryCreateCFProperty(service, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber
        return idle.map { $0.doubleValue / 1_000_000_000 }
    }

    private func sendCanary() {
        if canaryPending {
            canaryMisses += 1
            if canaryMisses >= 2, canPostEvents {
                update(canPostEvents: false)
            }
        }
        canaryPending = true
        NSEvent.otherEvent(
            with: .applicationDefined,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: Self.postingCanarySubtype,
            data1: 0,
            data2: 0
        )?.cgEvent?.postToPid(getpid())
        lastCanaryUptime = ProcessInfo.processInfo.systemUptime
    }

    private func canaryArrived() {
        canaryPending = false
        canaryMisses = 0
        if !canPostEvents {
            update(canPostEvents: true)
        }
    }

    private func update(canPostEvents newValue: Bool) {
        canPostEvents = newValue
        DebugLogger.log("EventPostingMonitor", details: "Event posting \(newValue ? "allowed" : "refused"), rebuilding event taps")
        onPostingAbilityChanged?()
    }
}
