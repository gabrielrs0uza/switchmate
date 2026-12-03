import AppKit
import Defaults
import SwiftUI

struct TrackpadMouseSettingsView: View {
    @Default(.enableTrackpadSwitcherSwipe) var enableTrackpadSwitcherSwipe
    @Default(.enableTrackpadSwipeDownToDismiss) var enableTrackpadSwipeDownToDismiss
    @Default(.trackpadSwipeUpAgainForMissionControl) var trackpadSwipeUpAgainForMissionControl
    @Default(.trackpadSwitcherSwipeFingers) var trackpadSwitcherSwipeFingers
    @Default(.trackpadSwitcherSwipeDirection) var trackpadSwitcherSwipeDirection
    @Default(.trackpadSwitcherSwipeSensitivity) var trackpadSwitcherSwipeSensitivity
    @Default(.trackpadSwipeStaysOpen) var trackpadSwipeStaysOpen
    @Default(.enableSwitcherHaptics) var enableSwitcherHaptics
    @Default(.switcherHapticsStrength) var switcherHapticsStrength
    @Default(.enableMouseHoverInSwitcher) var enableMouseHoverInSwitcher
    @Default(.mouseHoverAutoScrollSpeed) var mouseHoverAutoScrollSpeed
    @Default(.middleClickAction) var middleClickAction
    @Default(.switcherMouseTriggerButton) var switcherMouseTriggerButton
    @Default(.switcherToggleKeybind) var switcherToggleKeybind
    @Default(.UserKeybind) var mainKeybind

    private static let trackpadSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension")!

    var body: some View {
        SettingsFormView {
            gesturesSection
            hapticsSection
            mouseSection
            mouseTriggerSection

            SettingsAdvancedGroup(tab: .trackpad) {
                advancedMouseSection
            }
        }
    }

    // MARK: - Trackpad gestures

    private var swipeLength: Binding<Double> {
        // A higher sensitivity means a shorter swipe, so the slider runs inverted: left is short.
        let range = TrackpadSwipeDetector.sensitivityRange
        return Binding(
            get: { Double(range.upperBound + range.lowerBound - trackpadSwitcherSwipeSensitivity) },
            set: { trackpadSwitcherSwipeSensitivity = range.upperBound + range.lowerBound - CGFloat($0) }
        )
    }

    private var gesturesSection: some View {
        SettingsSection("Trackpad Gestures") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 12, alignment: .top)], spacing: 12) {
                openCard
                chooseCard
                dismissCard
            }
            .padding(.vertical, 4)

            LabeledContent("When you lift fingers") {
                SettingsSegmentedChips(
                    selection: $trackpadSwipeStaysOpen,
                    options: [
                        SettingsChipOption(false, String(localized: "Switch to window", comment: "Trackpad lift behavior"), symbol: "hand.point.up"),
                        SettingsChipOption(true, String(localized: "Stay open", comment: "Trackpad lift behavior"), symbol: "pin"),
                    ]
                )
            }
            .settingsSearchTarget("trackpad.swipeStaysOpen")
            .settingsAnnotation(verbatim: Self.liftBehaviorDescription(staysOpen: trackpadSwipeStaysOpen))
            .disabled(!enableTrackpadSwitcherSwipe)

            Toggle(isOn: $trackpadSwipeUpAgainForMissionControl) {
                Text("Swipe up again to open Mission Control")
            }
            .settingsSearchTarget("gestures.trackpadSwipeUpForMissionControl")
            .settingsAnnotation("While SwitchMate is already open, a second quick three-finger swipe up dismisses SwitchMate and opens macOS Mission Control.")

            if enableTrackpadSwitcherSwipe || enableTrackpadSwipeDownToDismiss || trackpadSwipeUpAgainForMissionControl {
                SettingsCallout(
                    tone: .info,
                    icon: "hand.raised",
                    message: Text("If macOS uses the same swipe for Mission Control, App Exposé or switching between full-screen apps, turn that gesture off in Trackpad settings."),
                    actionTitle: "Open Trackpad Settings",
                    action: { NSWorkspace.shared.open(Self.trackpadSettingsURL) }
                )
            }
        }
    }

    private var openCard: some View {
        TrackpadGestureCard(
            title: "Open",
            caption: trackpadSwitcherSwipeDirection == .vertical ? "Swipe up to open the switcher." : "Swipe to either side to open the switcher.",
            diagram: .open(horizontal: trackpadSwitcherSwipeDirection == .horizontal),
            fingers: trackpadSwitcherSwipeFingers,
            isOn: $enableTrackpadSwitcherSwipe
        ) {
            VStack(alignment: .leading, spacing: 8) {
                SettingsSegmentedChips(
                    selection: $trackpadSwitcherSwipeFingers,
                    options: [
                        SettingsChipOption(3, String(localized: "3 fingers", comment: "Trackpad swipe fingers")),
                        SettingsChipOption(4, String(localized: "4 fingers", comment: "Trackpad swipe fingers")),
                    ],
                    compact: true
                )
                .settingsSearchTarget("gestures.trackpadSwitcherSwipeFingers")

                SettingsSegmentedChips(
                    selection: $trackpadSwitcherSwipeDirection,
                    options: [
                        SettingsChipOption(.vertical, String(localized: "Up", comment: "Trackpad swipe direction"), symbol: "arrow.up"),
                        SettingsChipOption(.horizontal, String(localized: "Sideways", comment: "Trackpad swipe direction"), symbol: "arrow.left.and.right"),
                    ],
                    compact: true
                )
                .settingsSearchTarget("gestures.trackpadSwitcherSwipeDirection")
            }
            .disabled(!enableTrackpadSwitcherSwipe)
        }
        .settingsSearchTarget("gestures.trackpadSwitcherSwipe")
    }

    static func chooseCardCaption(staysOpen: Bool) -> String {
        staysOpen
            ? String(localized: "Lift right away to stay open, or slide to a window and lift to switch.", comment: "Trackpad Choose card caption when staying open")
            : String(localized: "Keep your fingers down and slide left or right to pick a window, then lift to switch.", comment: "Trackpad Choose card caption when lifting switches")
    }

    private static func liftBehaviorDescription(staysOpen: Bool) -> String {
        staysOpen
            ? String(localized: "Lifting right away keeps SwitchMate open with Search; sliding to a window and lifting switches to it. Independent from your keyboard shortcut.", comment: "Trackpad lift behavior description")
            : String(localized: "Lifting your fingers switches straight to the highlighted window. Independent from your keyboard shortcut.", comment: "Trackpad lift behavior description")
    }

    private var chooseCard: some View {
        TrackpadGestureCard(
            title: "Choose",
            caption: LocalizedStringKey(Self.chooseCardCaption(staysOpen: trackpadSwipeStaysOpen)),
            diagram: .choose,
            fingers: trackpadSwitcherSwipeFingers,
            isOn: nil
        ) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Short")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: swipeLength,
                        in: Double(TrackpadSwipeDetector.sensitivityRange.lowerBound) ... Double(TrackpadSwipeDetector.sensitivityRange.upperBound),
                        step: 0.1
                    )
                    .labelsHidden()
                    .controlSize(.small)
                    Text("Long")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text("Swipe length")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .settingsSearchTarget("gestures.trackpadSwitcherSwipeSensitivity")
            .disabled(!enableTrackpadSwitcherSwipe)
        }
    }

    private var dismissCard: some View {
        TrackpadGestureCard(
            title: "Dismiss",
            caption: "While the switcher is open, a quick three-finger swipe down closes it without switching.",
            diagram: .dismiss,
            fingers: 3,
            isOn: $enableTrackpadSwipeDownToDismiss
        ) {
            Text("Always 3 fingers. Works however the switcher was opened.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .settingsSearchTarget("gestures.trackpadSwipeDownToDismiss")
    }

    // MARK: - Haptics

    private var hapticsSection: some View {
        SettingsSection("Haptic Feedback", footer: "Needs a Force Touch trackpad. Click a strength to feel it, even while haptics are off.") {
            Toggle(isOn: $enableSwitcherHaptics) { Text("Tap the trackpad as the selection moves") }
                .settingsSearchTarget("windowSwitcher.enableSwitcherHaptics")
                .settingsAnnotation("Also taps when the switcher opens and closes.")
                .onChange(of: enableSwitcherHaptics) { isOn in
                    if isOn { SwitcherHapticsManager.shared.previewCurrentStrength() }
                }

            LabeledContent("Strength") {
                HapticStrengthPills(strength: $switcherHapticsStrength)
            }
            .settingsSearchTarget("windowSwitcher.switcherHapticsStrength")
        }
    }

    // MARK: - Mouse

    private var mouseSection: some View {
        SettingsSection("Mouse") {
            Toggle(isOn: $enableMouseHoverInSwitcher) { Text("Select by hovering") }
                .settingsSearchTarget("windowSwitcher.mouseHover")
                .settingsAnnotation("Moving the pointer over a window selects it, and the switcher scrolls when the pointer nears an edge.")

            Picker("Middle click on a window", selection: $middleClickAction) {
                ForEach(WindowAction.middleClickActions, id: \.self) { windowAction in
                    Label(windowAction.localizedName, systemImage: windowAction.iconName)
                        .tag(windowAction)
                }
            }
            .settingsSearchTarget("gestures.middleClick")
        }
    }

    // MARK: - Open with mouse

    private var mainShortcutLabel: String {
        ToggleShortcutRecorder.displayLabel(for: mainKeybind)
    }

    private var suggestedShortcutLabel: String {
        ToggleShortcutRecorder.displayLabel(for: ToggleShortcutRecorder.suggestedKeybind(avoiding: mainKeybind))
    }

    private var mouseTriggerSection: some View {
        SettingsSection(
            "Open with Mouse",
            footer: "Both options open SwitchMate and keep it open with Search without changing your keyboard shortcut."
        ) {
            LabeledContent("Direct mouse button") {
                SettingsSegmentedChips(
                    selection: $switcherMouseTriggerButton,
                    options: SwitcherMouseTriggerButton.allCases.map { SettingsChipOption($0, $0.localizedName) },
                    compact: true
                )
            }
            .settingsSearchTarget("trackpad.mouseTriggerButton")
            .settingsAnnotation("No mouse software needed. One click opens SwitchMate and keeps it open; the next click closes it. A middle click on a window in the switcher still runs its action.")

            programmableMouseCard
                .settingsSearchTarget("trackpad.programmableMouseTip")
        }
    }

    private var programmableMouseCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "computermouse")
                    .font(.system(size: 18, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 22)

                Text("Programmable mouse (MX Master, Razer, Stream Deck)")
                    .font(.callout.weight(.semibold))
            }

            LabeledContent("Toggle shortcut") {
                ToggleShortcutRecorder(
                    keybind: $switcherToggleKeybind,
                    mainKeybind: mainKeybind,
                    showSuggestedPresetButton: true,
                    clashHelp: String(localized: "This is also your main keyboard shortcut. Pick a different key so \(mainShortcutLabel) stays fast.")
                )
            }
            .settingsSearchTarget("trackpad.toggleShortcut")

            VStack(alignment: .leading, spacing: 5) {
                tipStep(1, Text("Pick a Toggle shortcut above (or click “Set to \(suggestedShortcutLabel)”)."))
                tipStep(2, Text("Assign any mouse button to it in Logi Options+ or your mouse app — 1 click opens with Search, 2nd click closes, and keeps \(mainShortcutLabel) fast."))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
    }

    private func tipStep(_ number: Int, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: "\(number)")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 16)
                .background(Circle().fill(Color.primary.opacity(0.1)))
            text
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var advancedMouseSection: some View {
        SettingsSection("Advanced · Mouse") {
            SettingsSliderRow(
                title: "Hover auto-scroll speed",
                value: $mouseHoverAutoScrollSpeed,
                range: 1 ... 10,
                step: 0.5
            )
            .settingsSearchTarget("trackpad.hoverAutoScrollSpeed")
            .disabled(!enableMouseHoverInSwitcher)
            .settingsAnnotation("How fast the switcher scrolls while the pointer rests near its edge.")
        }
    }
}
