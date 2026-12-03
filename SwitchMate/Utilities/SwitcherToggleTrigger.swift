import AppKit
import Defaults
import os

/// A mouse button that opens and closes the switcher on its own, with no keyboard shortcut.
enum SwitcherMouseTriggerButton: String, CaseIterable, Identifiable, Defaults.Serializable {
    case none
    case middle
    case button4
    case button5

    var id: Self { self }

    /// The `CGEvent` button number (`.mouseEventButtonNumber`). 0 and 1 are the left and right buttons.
    var buttonNumber: Int64? {
        switch self {
        case .none: nil
        case .middle: 2
        case .button4: 3
        case .button5: 4
        }
    }

    init?(buttonNumber: Int64) {
        guard let match = Self.allCases.first(where: { $0.buttonNumber == buttonNumber }) else { return nil }
        self = match
    }

    var localizedName: String {
        switch self {
        case .none: String(localized: "Off", comment: "Mouse trigger button")
        case .middle: String(localized: "Middle", comment: "Mouse trigger button")
        case .button4: String(localized: "Back (4)", comment: "Mouse trigger button")
        case .button5: String(localized: "Forward (5)", comment: "Mouse trigger button")
        }
    }
}

/// What can open and close the switcher with a single press.
enum SwitcherToggleTrigger: Equatable {
    /// The main switcher shortcut, while "Press shortcut again to close" is on.
    case mainShortcut
    /// The dedicated toggle shortcut.
    case toggleShortcut
    /// The configured mouse button.
    case mouseButton
}

enum SwitcherToggleAction: Equatable {
    /// Not a toggle: the event goes on to the usual handling.
    case passThrough
    /// Swallow the event and do nothing, such as a key repeat.
    case swallow
    /// Open the switcher and keep it open until a window is picked or it is dismissed.
    case openSticky
    /// Close the switcher without switching windows.
    case dismiss
}

struct SwitcherToggleState: Equatable {
    var isSwitcherEnabled = true
    /// A session is opening or open.
    var isSwitcherOpen = false
    /// A key held down long enough to auto-repeat.
    var isRepeat = false
    /// The frontmost app is set to ignore switcher shortcuts.
    var ignoresFrontmostApp = false
    /// "Stay open until I pick": letting go of the shortcut doesn't switch.
    var staysOpenOnRelease = false
    var pressShortcutAgainToClose = false
}

/// The rules for one-press open and close, shared by the keyboard and mouse paths.
enum SwitcherToggleRouter {
    static func route(_ trigger: SwitcherToggleTrigger, state: SwitcherToggleState) -> SwitcherToggleAction {
        guard state.isSwitcherEnabled else { return .passThrough }

        switch trigger {
        case .mainShortcut:
            // Only a second press while the switcher stays open closes it; anything else is the
            // usual shortcut (open, or step in classic mode).
            guard state.staysOpenOnRelease, state.pressShortcutAgainToClose, state.isSwitcherOpen else {
                return .passThrough
            }
            return state.isRepeat ? .swallow : .dismiss

        case .toggleShortcut, .mouseButton:
            if state.isRepeat { return .swallow }
            if state.isSwitcherOpen { return .dismiss }
            if state.ignoresFrontmostApp { return .passThrough }
            return .openSticky
        }
    }
}

/// Settings fields that record a key. While one records, the switcher's event tap lets every
/// key through so the recorder sees it, instead of acting on the shortcut it is replacing.
enum ShortcutRecordingState {
    private static let recorders = OSAllocatedUnfairLock(initialState: Set<UUID>())

    static var isActive: Bool {
        recorders.withLock { !$0.isEmpty }
    }

    static func set(_ recorder: UUID, recording: Bool) {
        recorders.withLock {
            if recording {
                $0.insert(recorder)
            } else {
                $0.remove(recorder)
            }
        }
    }
}

/// Decides, per mouse event, whether the trigger button is ours. A press that is swallowed also
/// swallows its drags and its release, so the app under the pointer never sees half a click.
struct SwitcherMouseTriggerPolicy: Equatable {
    enum EventKind {
        case down
        case dragged
        case up
    }

    enum Decision: Equatable {
        case passThrough
        case swallow
        case swallowAndToggle
    }

    var button: SwitcherMouseTriggerButton
    private(set) var heldButtons: Set<Int64> = []

    init(button: SwitcherMouseTriggerButton) {
        self.button = button
    }

    /// - Parameter passesThrough: the press belongs to someone else: SwitchMate posted it, a
    ///   shortcut is being recorded, or it is a middle click on a window in the open switcher.
    mutating func handle(_ kind: EventKind, buttonNumber: Int64, passesThrough: Bool = false) -> Decision {
        switch kind {
        case .down:
            if heldButtons.contains(buttonNumber) { return .swallow }
            guard buttonNumber == button.buttonNumber, !passesThrough else { return .passThrough }
            heldButtons.insert(buttonNumber)
            return .swallowAndToggle
        case .dragged:
            return heldButtons.contains(buttonNumber) ? .swallow : .passThrough
        case .up:
            return heldButtons.remove(buttonNumber) != nil ? .swallow : .passThrough
        }
    }
}

/// A listen-and-swallow tap for the configured mouse button. It exists only while a button is
/// chosen and the switcher is on, so a Mac that doesn't use it pays nothing.
final class SwitcherMouseTrigger {
    private let policy: OSAllocatedUnfairLock<SwitcherMouseTriggerPolicy>
    private let passesThrough: (Int64) -> Bool
    private let onToggle: () -> Void

    // Written on the main thread before the tap is enabled, read on EventTapThread.
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retainedSelf: Unmanaged<SwitcherMouseTrigger>?

    private static let eventMask: CGEventMask =
        (1 << CGEventType.otherMouseDown.rawValue)
            | (1 << CGEventType.otherMouseUp.rawValue)
            | (1 << CGEventType.otherMouseDragged.rawValue)

    /// - Parameters:
    ///   - passesThrough: called on the tap thread for a press of the trigger button.
    ///   - onToggle: called on the tap thread; dispatch to the main thread inside.
    init(button: SwitcherMouseTriggerButton, passesThrough: @escaping (Int64) -> Bool, onToggle: @escaping () -> Void) {
        policy = OSAllocatedUnfairLock(initialState: SwitcherMouseTriggerPolicy(button: button))
        self.passesThrough = passesThrough
        self.onToggle = onToggle
        install()
    }

    var button: SwitcherMouseTriggerButton {
        get { policy.withLock { $0.button } }
        set { policy.withLock { $0.button = newValue } }
    }

    var isInstalled: Bool { tap != nil }

    private func install() {
        let retained = Unmanaged.passRetained(self)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: Self.eventMask,
            callback: Self.callback,
            userInfo: retained.toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            retained.release()
            return
        }
        retainedSelf = retained
        tap = port
        runLoopSource = source
        EventTapThread.shared.add(source)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func invalidate() {
        guard let tap else { return }
        let retained = retainedSelf
        EventTapThread.shared.remove(tap, source: runLoopSource) { retained?.release() }
        self.tap = nil
        runLoopSource = nil
        retainedSelf = nil
    }

    private static let callback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let trigger = Unmanaged<SwitcherMouseTrigger>.fromOpaque(refcon).takeUnretainedValue()
        return trigger.handle(type: type, event: event)
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if let passthrough = reEnableIfNeeded(tap: tap, type: type, event: event) {
            return passthrough
        }
        let kind: SwitcherMouseTriggerPolicy.EventKind
        switch type {
        case .otherMouseDown: kind = .down
        case .otherMouseDragged: kind = .dragged
        case .otherMouseUp: kind = .up
        default: return Unmanaged.passUnretained(event)
        }

        let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)
        var passes = false
        if kind == .down, buttonNumber == button.buttonNumber {
            let isOwnEvent = event.getIntegerValueField(.eventSourceUnixProcessID) == Int64(getpid())
            passes = isOwnEvent || ShortcutRecordingState.isActive || passesThrough(buttonNumber)
        }

        switch policy.withLock({ $0.handle(kind, buttonNumber: buttonNumber, passesThrough: passes) }) {
        case .passThrough:
            return Unmanaged.passUnretained(event)
        case .swallow:
            return nil
        case .swallowAndToggle:
            onToggle()
            return nil
        }
    }
}
