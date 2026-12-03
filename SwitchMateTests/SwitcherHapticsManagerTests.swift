import AppKit
@testable import SwitchMate
import Testing

/// Records what the manager would have sent to the trackpad.
private final class HapticsProbe {
    var isEnabled = true
    var strength: SwitcherHapticsStrength = .medium
    private(set) var patterns: [NSHapticFeedbackManager.FeedbackPattern] = []

    @MainActor
    func makeManager() -> SwitcherHapticsManager {
        SwitcherHapticsManager(
            isEnabled: { self.isEnabled },
            strength: { self.strength },
            perform: { self.patterns.append($0) }
        )
    }
}

private let windowA = SwitcherSelectionKey(windowID: 11, processIdentifier: 100)
private let windowB = SwitcherSelectionKey(windowID: 22, processIdentifier: 100)
private let windowC = SwitcherSelectionKey(windowID: 33, processIdentifier: 200)

/// Comfortably longer than the hover debounce and the second pulse of the strong pattern.
private let settle: Duration = .milliseconds(250)

/// Waits for a pulse that is scheduled for later, such as the second pulse of the strong pattern.
/// A busy test runner can delay that task well past `settle`, so poll up to a generous deadline
/// instead of sleeping a fixed time; the caller still checks the exact patterns afterwards.
@MainActor
private func waitForPatterns(_ probe: HapticsProbe, count: Int, timeout: Duration = .seconds(5)) async throws {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while probe.patterns.count < count, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
struct SwitcherHapticsManagerTests {
    // MARK: Open and dismiss

    @Test func presentingPulsesOncePerVisibleSession() {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()

        #expect(!haptics.isSwitcherPresented)
        haptics.switcherDidPresent()
        #expect(haptics.isSwitcherPresented)
        // Refreshes and re-layouts order the panel front again without a new session.
        haptics.switcherDidPresent()
        haptics.switcherDidPresent()

        #expect(probe.patterns == [.generic])
    }

    @Test func dismissingPulsesOncePerHide() {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()
        haptics.switcherWillDismiss()
        #expect(!haptics.isSwitcherPresented)
        haptics.switcherWillDismiss()
        haptics.switcherWillDismiss()

        #expect(probe.patterns == [.generic, .generic])
    }

    @Test func dismissingIsSilentWhenNothingWasPresented() {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()

        haptics.switcherWillDismiss()

        #expect(probe.patterns.isEmpty)
    }

    @Test func everySessionGetsItsOwnOpenAndDismissPulse() {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()
        let first = haptics.presentedSessionID
        haptics.switcherWillDismiss()
        haptics.switcherDidPresent()
        let second = haptics.presentedSessionID
        haptics.switcherWillDismiss()

        #expect(first != nil)
        #expect(second != nil)
        #expect(first != second)
        #expect(haptics.presentedSessionID == nil)
        #expect(probe.patterns.count == 4)
    }

    // MARK: Selection steps

    @Test func selectionStepPulsesWhenTheSelectionChanges() {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        haptics.selectionDidStep(from: windowA, to: windowB)
        haptics.selectionDidStep(from: windowB, to: windowC)
        haptics.selectionDidStep(from: nil, to: windowA)

        #expect(probe.patterns.count == 4)
    }

    @Test func selectionStepIsSilentWhenNothingChanged() {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        // A single window, or a step that hit the end of the list.
        haptics.selectionDidStep(from: windowA, to: windowA)
        haptics.selectionDidStep(from: windowA, to: nil)
        haptics.selectionDidStep(from: nil, to: nil)

        #expect(probe.patterns.count == 1)
    }

    @Test func selectionStepIsSilentWhileTheSwitcherIsNotOnScreen() {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()

        haptics.selectionDidStep(from: windowA, to: windowB)
        haptics.switcherDidPresent()
        haptics.switcherWillDismiss()
        haptics.selectionDidStep(from: windowB, to: windowC)

        #expect(probe.patterns.count == 2)
    }

    @Test func windowlessAppsWithTheSameWindowIDAreDifferentSelections() {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        let firstApp = SwitcherSelectionKey(windowID: 0, processIdentifier: 300)
        let secondApp = SwitcherSelectionKey(windowID: 0, processIdentifier: 301)
        haptics.selectionDidStep(from: firstApp, to: secondApp)

        #expect(probe.patterns.count == 2)
    }

    // MARK: Hover

    @Test func hoverPulsesOnceAfterThePointerSettles() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        haptics.hoverDidSelect(windowA) { true }
        #expect(probe.patterns.count == 1)

        try await waitForPatterns(probe, count: 2)
        // Keep waiting a full settle so a stray extra pulse would still be caught.
        try await Task.sleep(for: settle)
        #expect(probe.patterns.count == 2)
    }

    @Test func repeatedHoverEventsForTheSameCardPulseOnce() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        for _ in 0 ..< 5 {
            haptics.hoverDidSelect(windowA) { true }
        }

        try await waitForPatterns(probe, count: 2)
        // Keep waiting a full settle so a stray extra pulse would still be caught.
        try await Task.sleep(for: settle)
        #expect(probe.patterns.count == 2)
    }

    @Test func sweepingAcrossCardsPulsesOnlyForTheCardThePointerSettlesOn() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        var selected = windowA
        for key in [windowA, windowB, windowC] {
            selected = key
            haptics.hoverDidSelect(key) { selected == key }
        }

        try await waitForPatterns(probe, count: 2)
        // Keep waiting a full settle so a stray extra pulse would still be caught.
        try await Task.sleep(for: settle)
        #expect(probe.patterns.count == 2)
    }

    @Test func hoverIsSilentIfTheSelectionMovedOnBeforeItSettled() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        haptics.hoverDidSelect(windowA) { false }

        try await Task.sleep(for: settle)
        #expect(probe.patterns.count == 1)
    }

    @Test func hoverIsSilentWhileTheSwitcherIsNotOnScreen() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()

        haptics.hoverDidSelect(windowA) { true }

        try await Task.sleep(for: settle)
        #expect(probe.patterns.isEmpty)
    }

    @Test func aKeyboardStepCancelsPendingHoverFeedback() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        haptics.hoverDidSelect(windowA) { true }
        haptics.selectionDidStep(from: windowA, to: windowB)

        try await Task.sleep(for: settle)
        // Open and the step; the hover never fires.
        #expect(probe.patterns.count == 2)
    }

    @Test func leavingThePanelCancelsPendingHoverFeedback() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        haptics.hoverDidSelect(windowA) { true }
        haptics.cancelPendingHoverFeedback()

        try await Task.sleep(for: settle)
        #expect(probe.patterns.count == 1)
    }

    @Test func aCancelledHoverCanBeFeltAgainOnTheSameCard() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        haptics.hoverDidSelect(windowA) { true }
        haptics.cancelPendingHoverFeedback()
        haptics.hoverDidSelect(windowA) { true }

        try await waitForPatterns(probe, count: 2)
        // Keep waiting a full settle so a stray extra pulse would still be caught.
        try await Task.sleep(for: settle)
        #expect(probe.patterns.count == 2)
    }

    @Test func dismissingCancelsPendingHoverFeedback() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        haptics.hoverDidSelect(windowA) { true }
        haptics.switcherWillDismiss()

        try await Task.sleep(for: settle)
        // Open and dismiss only.
        #expect(probe.patterns.count == 2)
    }

    @Test func pendingHoverNeverLeaksIntoTheNextSession() async throws {
        let probe = HapticsProbe()
        let haptics = probe.makeManager()
        haptics.switcherDidPresent()

        haptics.hoverDidSelect(windowA) { true }
        haptics.switcherWillDismiss()
        haptics.switcherDidPresent()

        try await Task.sleep(for: settle)
        // Open, dismiss, open.
        #expect(probe.patterns.count == 3)
    }

    // MARK: Strength

    @Test func lightUsesTheAlignmentPattern() {
        let probe = HapticsProbe()
        probe.strength = .light
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()

        #expect(probe.patterns == [.alignment])
    }

    @Test func mediumUsesASingleGenericPulse() async throws {
        let probe = HapticsProbe()
        probe.strength = .medium
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()

        try await Task.sleep(for: settle)
        #expect(probe.patterns == [.generic])
    }

    @Test func strongAddsASecondPulse() async throws {
        let probe = HapticsProbe()
        probe.strength = .strong
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()
        #expect(probe.patterns == [.generic])

        try await waitForPatterns(probe, count: 2)
        // Keep waiting a full settle so a stray extra pulse would still be caught.
        try await Task.sleep(for: settle)
        #expect(probe.patterns == [.generic, .generic])
    }

    @Test func aNewPulseCancelsTheSecondHalfOfThePreviousStrongPulse() async throws {
        let probe = HapticsProbe()
        probe.strength = .strong
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()
        haptics.selectionDidStep(from: windowA, to: windowB)

        try await waitForPatterns(probe, count: 3)
        // Keep waiting a full settle so an uncancelled second half would still be caught.
        try await Task.sleep(for: settle)
        // First halves of both pulses, then one second half.
        #expect(probe.patterns.count == 3)
    }

    @Test func turningHapticsOffSuppressesALateSecondPulse() async throws {
        let probe = HapticsProbe()
        probe.strength = .strong
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()
        probe.isEnabled = false

        try await Task.sleep(for: settle)
        #expect(probe.patterns == [.generic])
    }

    @Test func strengthIsReadForEveryPulse() {
        let probe = HapticsProbe()
        probe.strength = .light
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()
        probe.strength = .medium
        haptics.selectionDidStep(from: windowA, to: windowB)

        #expect(probe.patterns == [.alignment, .generic])
    }

    // MARK: Turned off

    @Test func nothingPulsesWhileHapticsAreOff() async throws {
        let probe = HapticsProbe()
        probe.isEnabled = false
        probe.strength = .strong
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()
        haptics.selectionDidStep(from: windowA, to: windowB)
        haptics.hoverDidSelect(windowC) { true }
        try await Task.sleep(for: settle)
        haptics.previewCurrentStrength()
        haptics.switcherWillDismiss()

        try await Task.sleep(for: settle)
        #expect(probe.patterns.isEmpty)
    }

    @Test func sessionsAreStillTrackedWhileHapticsAreOff() {
        let probe = HapticsProbe()
        probe.isEnabled = false
        let haptics = probe.makeManager()

        haptics.switcherDidPresent()
        #expect(haptics.isSwitcherPresented)

        // Turned on from Settings while the switcher is up: the dismissal is felt.
        probe.isEnabled = true
        haptics.switcherWillDismiss()

        #expect(probe.patterns == [.generic])
    }

    // MARK: Settings preview

    @Test func previewPlaysTheCurrentStrengthWithoutASwitcherSession() async throws {
        let probe = HapticsProbe()
        probe.strength = .light
        let haptics = probe.makeManager()

        haptics.previewCurrentStrength()
        #expect(probe.patterns == [.alignment])
        #expect(!haptics.isSwitcherPresented)

        probe.strength = .strong
        haptics.previewCurrentStrength()
        try await waitForPatterns(probe, count: 3)
        #expect(probe.patterns == [.alignment, .generic, .generic])
    }

    @Test func previewPlaysTheRequestedStrengthEvenWhileHapticsAreOff() async throws {
        let probe = HapticsProbe()
        probe.isEnabled = false
        probe.strength = .light
        let haptics = probe.makeManager()

        haptics.preview(.medium)
        #expect(probe.patterns == [.generic])

        haptics.preview(.light)
        #expect(probe.patterns == [.generic, .alignment])
        #expect(!haptics.isSwitcherPresented)
    }

    @Test func previewOfStrongPlaysTwoPulsesWhileHapticsAreOff() async throws {
        let probe = HapticsProbe()
        probe.isEnabled = false
        let haptics = probe.makeManager()

        haptics.preview(.strong)
        try await waitForPatterns(probe, count: 2)
        #expect(probe.patterns == [.generic, .generic])
    }

    @Test func previewDoesNotTurnSessionFeedbackOn() {
        let probe = HapticsProbe()
        probe.isEnabled = false
        let haptics = probe.makeManager()

        haptics.preview(.light)
        haptics.switcherDidPresent()
        haptics.switcherWillDismiss()
        #expect(probe.patterns == [.alignment])
    }

    @Test func timingConstantsMatchTheDesign() {
        #expect(SwitcherHapticsManager.strongSecondPulseDelay == .milliseconds(35))
        #expect(SwitcherHapticsManager.hoverDebounce == .milliseconds(50))
    }
}
