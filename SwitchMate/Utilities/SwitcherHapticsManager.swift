import AppKit
import Defaults

/// Identifies a switcher entry for feedback purposes. The window ID alone is not enough because
/// windowless app placeholders all share ID 0.
struct SwitcherSelectionKey: Equatable {
    let windowID: CGWindowID
    let processIdentifier: pid_t
    /// Set for a search result that launches an installed app, which has no window or process yet.
    var launchableAppPath: String? = nil
}

/// Single owner of trackpad haptics for the window switcher.
///
/// Feedback follows three visible transitions only: the switcher appearing, an intentional
/// selection step, and the switcher going away. Background refreshes, searches, merges and the
/// settings mock never reach this type, so they stay silent.
@MainActor
final class SwitcherHapticsManager {
    static let shared = SwitcherHapticsManager()

    static let strongSecondPulseDelay: Duration = .milliseconds(35)
    static let hoverDebounce: Duration = .milliseconds(50)

    private let isEnabled: () -> Bool
    private let strength: () -> SwitcherHapticsStrength
    private let perform: (NSHapticFeedbackManager.FeedbackPattern) -> Void

    /// Non-nil while a switcher session is on screen. A fresh token per presentation keeps
    /// debounced hover feedback from leaking into the next session.
    private(set) var presentedSessionID: UUID?
    private var secondPulseTask: Task<Void, Never>?
    private var hoverTask: Task<Void, Never>?
    private var pendingHoverKey: SwitcherSelectionKey?

    init(
        isEnabled: @escaping () -> Bool = { Defaults[.enableSwitcherHaptics] },
        strength: @escaping () -> SwitcherHapticsStrength = { Defaults[.switcherHapticsStrength] },
        perform: @escaping (NSHapticFeedbackManager.FeedbackPattern) -> Void = { pattern in
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }
    ) {
        self.isEnabled = isEnabled
        self.strength = strength
        self.perform = perform
    }

    var isSwitcherPresented: Bool { presentedSessionID != nil }

    // MARK: - Session transitions

    /// The switcher panel was ordered front. Pulses once per visible session.
    func switcherDidPresent() {
        guard presentedSessionID == nil else { return }
        presentedSessionID = UUID()
        pulse()
    }

    /// The switcher panel is about to be ordered out. Pulses once per hide transition and is
    /// silent when nothing was presented.
    func switcherWillDismiss() {
        cancelPendingHoverFeedback()
        guard presentedSessionID != nil else { return }
        presentedSessionID = nil
        pulse()
    }

    // MARK: - Selection

    /// An intentional keyboard, trackpad or scroll step moved the selection.
    func selectionDidStep(from previous: SwitcherSelectionKey?, to current: SwitcherSelectionKey?) {
        cancelPendingHoverFeedback()
        guard isSwitcherPresented, let current, current != previous else { return }
        pulse()
    }

    /// The pointer selected a card. The selection itself is applied by the caller right away;
    /// only the feedback waits, so sweeping across several cards pulses once for the card the
    /// pointer settles on.
    func hoverDidSelect(_ key: SwitcherSelectionKey, isStillSelected: @escaping @MainActor () -> Bool) {
        guard let sessionID = presentedSessionID else { return }
        guard key != pendingHoverKey else { return }

        hoverTask?.cancel()
        pendingHoverKey = key
        hoverTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.hoverDebounce)
            guard !Task.isCancelled, let self else { return }
            pendingHoverKey = nil
            hoverTask = nil
            guard presentedSessionID == sessionID, isStillSelected() else { return }
            pulse()
        }
    }

    /// Call when the pointer leaves the panel, on keyboard input, or on dismissal.
    func cancelPendingHoverFeedback() {
        hoverTask?.cancel()
        hoverTask = nil
        pendingHoverKey = nil
    }

    // MARK: - Settings

    /// Plays the current pattern once so a strength change can be felt from Settings.
    func previewCurrentStrength() {
        pulse()
    }

    /// Plays `strength` once, even while haptics are turned off: the user asked to feel it.
    func preview(_ strength: SwitcherHapticsStrength) {
        play(strength, respectingEnabled: false)
    }

    // MARK: - Pattern

    private func pulse() {
        guard isEnabled() else {
            secondPulseTask?.cancel()
            secondPulseTask = nil
            return
        }
        play(strength(), respectingEnabled: true)
    }

    private func play(_ strength: SwitcherHapticsStrength, respectingEnabled: Bool) {
        secondPulseTask?.cancel()
        secondPulseTask = nil

        switch strength {
        case .light:
            perform(.alignment)
        case .medium:
            perform(.generic)
        case .strong:
            // The API has no intensity dial; a quick second pulse makes Strong clearly firmer than Medium.
            perform(.generic)
            secondPulseTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: Self.strongSecondPulseDelay)
                guard !Task.isCancelled, let self else { return }
                secondPulseTask = nil
                guard !respectingEnabled || isEnabled() else { return }
                perform(.generic)
            }
        }
    }
}
