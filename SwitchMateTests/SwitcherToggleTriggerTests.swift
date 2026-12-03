import Defaults
import Foundation
@testable import SwitchMate
import Testing

struct SwitcherToggleRouterTests {
    private func route(_ trigger: SwitcherToggleTrigger, _ configure: (inout SwitcherToggleState) -> Void = { _ in }) -> SwitcherToggleAction {
        var state = SwitcherToggleState()
        configure(&state)
        return SwitcherToggleRouter.route(trigger, state: state)
    }

    /// Stay open plus "press again to close", with the switcher showing.
    private func stickyOpen(_ state: inout SwitcherToggleState) {
        state.staysOpenOnRelease = true
        state.pressShortcutAgainToClose = true
        state.isSwitcherOpen = true
    }

    // MARK: Main shortcut, pressed again

    @Test func aSecondPressOfTheMainShortcutClosesAStickySwitcher() {
        #expect(route(.mainShortcut, stickyOpen) == .dismiss)
    }

    @Test func theFirstPressStillOpensTheSwitcherAsUsual() {
        #expect(route(.mainShortcut) { state in
            state.staysOpenOnRelease = true
            state.pressShortcutAgainToClose = true
        } == .passThrough)
    }

    @Test func holdingTheMainShortcutDoesNotOpenThenClose() {
        #expect(route(.mainShortcut) { state in
            stickyOpen(&state)
            state.isRepeat = true
        } == .swallow)
    }

    @Test func classicHoldAndReleaseModeKeepsSteppingWithTheShortcut() {
        #expect(route(.mainShortcut) { state in
            stickyOpen(&state)
            state.staysOpenOnRelease = false
        } == .passThrough)
        #expect(route(.mainShortcut) { state in
            stickyOpen(&state)
            state.staysOpenOnRelease = false
            state.isRepeat = true
        } == .passThrough)
    }

    @Test func stickyModeWithoutTheSettingKeepsSteppingWithTheShortcut() {
        #expect(route(.mainShortcut) { state in
            stickyOpen(&state)
            state.pressShortcutAgainToClose = false
        } == .passThrough)
    }

    @Test func nothingHappensWhileTheSwitcherIsTurnedOff() {
        #expect(route(.mainShortcut) { state in
            stickyOpen(&state)
            state.isSwitcherEnabled = false
        } == .passThrough)
        #expect(route(.toggleShortcut) { $0.isSwitcherEnabled = false } == .passThrough)
        #expect(route(.mouseButton) { $0.isSwitcherEnabled = false } == .passThrough)
    }

    // MARK: Toggle shortcut and mouse button

    @Test func togglesOpenAStickySwitcherWhenClosedAndCloseItWhenOpen() {
        for trigger in [SwitcherToggleTrigger.toggleShortcut, .mouseButton] {
            #expect(route(trigger) == .openSticky)
            #expect(route(trigger) { $0.isSwitcherOpen = true } == .dismiss)
        }
    }

    @Test func togglesIgnoreTheStayOpenSettings() {
        for trigger in [SwitcherToggleTrigger.toggleShortcut, .mouseButton] {
            for staysOpen in [false, true] {
                for pressAgain in [false, true] {
                    #expect(route(trigger) { state in
                        state.staysOpenOnRelease = staysOpen
                        state.pressShortcutAgainToClose = pressAgain
                    } == .openSticky)
                }
            }
        }
    }

    @Test func togglesSwallowKeyRepeatWhetherOpenOrClosed() {
        #expect(route(.toggleShortcut) { $0.isRepeat = true } == .swallow)
        #expect(route(.toggleShortcut) { state in
            state.isRepeat = true
            state.isSwitcherOpen = true
        } == .swallow)
    }

    @Test func toggleLeavesAppsThatIgnoreShortcutsAloneButStillCloses() {
        #expect(route(.toggleShortcut) { $0.ignoresFrontmostApp = true } == .passThrough)
        #expect(route(.toggleShortcut) { state in
            state.ignoresFrontmostApp = true
            state.isSwitcherOpen = true
        } == .dismiss)
    }
}

struct SwitcherMouseTriggerTests {
    @Test func buttonsMapToCGEventButtonNumbers() {
        #expect(SwitcherMouseTriggerButton.none.buttonNumber == nil)
        #expect(SwitcherMouseTriggerButton.middle.buttonNumber == 2)
        #expect(SwitcherMouseTriggerButton.button4.buttonNumber == 3)
        #expect(SwitcherMouseTriggerButton.button5.buttonNumber == 4)

        for button in SwitcherMouseTriggerButton.allCases where button != .none {
            #expect(SwitcherMouseTriggerButton(buttonNumber: button.buttonNumber!) == button)
        }
        // Left, right and extra buttons are never triggers.
        for number: Int64 in [0, 1, 5, 6] {
            #expect(SwitcherMouseTriggerButton(buttonNumber: number) == nil)
        }
    }

    @Test func buttonsAreStoredByStableNamesAndLabelled() {
        #expect(SwitcherMouseTriggerButton.allCases.map(\.rawValue) == ["none", "middle", "button4", "button5"])
        #expect(SwitcherMouseTriggerButton.allCases.map(\.localizedName) == ["Off", "Middle", "Back (4)", "Forward (5)"])
    }

    @Test func aPressOfTheChosenButtonTogglesAndItsReleaseIsSwallowed() {
        var policy = SwitcherMouseTriggerPolicy(button: .button4)
        #expect(policy.handle(.down, buttonNumber: 3) == .swallowAndToggle)
        #expect(policy.handle(.dragged, buttonNumber: 3) == .swallow)
        #expect(policy.handle(.up, buttonNumber: 3) == .swallow)
        #expect(policy.heldButtons.isEmpty)
        // A second click toggles again.
        #expect(policy.handle(.down, buttonNumber: 3) == .swallowAndToggle)
        #expect(policy.handle(.up, buttonNumber: 3) == .swallow)
    }

    @Test func otherButtonsAndStrayReleasesPassThrough() {
        var policy = SwitcherMouseTriggerPolicy(button: .middle)
        #expect(policy.handle(.down, buttonNumber: 3) == .passThrough)
        #expect(policy.handle(.up, buttonNumber: 3) == .passThrough)
        #expect(policy.handle(.up, buttonNumber: 2) == .passThrough)
        #expect(policy.handle(.dragged, buttonNumber: 2) == .passThrough)
    }

    @Test func offNeverSwallowsAnything() {
        var policy = SwitcherMouseTriggerPolicy(button: .none)
        for number: Int64 in 0 ... 6 {
            #expect(policy.handle(.down, buttonNumber: number) == .passThrough)
            #expect(policy.handle(.up, buttonNumber: number) == .passThrough)
        }
    }

    @Test func aPressThatBelongsElsewhereKeepsItsWholeClick() {
        var policy = SwitcherMouseTriggerPolicy(button: .middle)
        #expect(policy.handle(.down, buttonNumber: 2, passesThrough: true) == .passThrough)
        #expect(policy.handle(.dragged, buttonNumber: 2) == .passThrough)
        #expect(policy.handle(.up, buttonNumber: 2) == .passThrough)
    }

    @Test func aRepeatedPressWithoutReleaseTogglesOnce() {
        var policy = SwitcherMouseTriggerPolicy(button: .button5)
        #expect(policy.handle(.down, buttonNumber: 4) == .swallowAndToggle)
        #expect(policy.handle(.down, buttonNumber: 4) == .swallow)
        #expect(policy.handle(.up, buttonNumber: 4) == .swallow)
    }

    @Test func changingTheButtonMidClickStillSwallowsTheRelease() {
        var policy = SwitcherMouseTriggerPolicy(button: .button4)
        #expect(policy.handle(.down, buttonNumber: 3) == .swallowAndToggle)
        policy.button = .middle
        #expect(policy.handle(.up, buttonNumber: 3) == .swallow)
        #expect(policy.handle(.down, buttonNumber: 3) == .passThrough)
    }
}

struct SwitcherToggleSettingsTests {
    @Test func everythingIsOffByDefault() {
        #expect(Defaults.Keys.pressShortcutAgainToCloseSwitcher.defaultValue == false)
        #expect(Defaults.Keys.switcherToggleKeybind.defaultValue == nil)
        #expect(Defaults.Keys.switcherMouseTriggerButton.defaultValue == .none)
    }

    @Test func toggleKeybindsRoundTripThroughTheirStoredForm() throws {
        let keybind = UserKeyBind(keyCode: 49, modifierFlags: ShortcutModifier.modifierFlags(for: [.control, .option]))
        let data = try JSONEncoder().encode(keybind)
        #expect(try JSONDecoder().decode(UserKeyBind.self, from: data) == keybind)
    }

    @Test func recordingAShortcutIsTrackedPerRecorder() {
        let first = UUID()
        let second = UUID()
        ShortcutRecordingState.set(first, recording: true)
        ShortcutRecordingState.set(second, recording: true)
        ShortcutRecordingState.set(first, recording: false)
        #expect(ShortcutRecordingState.isActive)
        ShortcutRecordingState.set(second, recording: false)
        ShortcutRecordingState.set(second, recording: false)
        #expect(!ShortcutRecordingState.isActive)
    }

    @Test func theCLICanReadAndWriteBothSettings() throws {
        let press = try SwitchMateCLIRegistry.setting(for: "pressShortcutAgainToCloseSwitcher")
        #expect(press.kind == .bool)
        #expect(press.defaultValue == .bool(false))

        let button = try SwitchMateCLIRegistry.setting(for: "switcherMouseTriggerButton")
        #expect(button.kind == .choice(["none", "middle", "button4", "button5"]))
        #expect(button.defaultValue == .string("none"))
        #expect(try SwitchMateCLIRegistry.validate(key: "switcherMouseTriggerButton", rawValue: "button4").value == .string("button4"))
        #expect(throws: SwitchMateCLIRegistry.RegistryError.self) {
            try SwitchMateCLIRegistry.validate(key: "switcherMouseTriggerButton", rawValue: "button6")
        }
    }

    @Test func theMouseQuickSetupTogglesWithASecondPress() throws {
        let preset = try #require(SwitchMateCLIRegistry.presets.first { $0.name == "mouse-1click" })
        let values = Dictionary(uniqueKeysWithValues: preset.values.map { ($0.key, $0.rawValue) })
        #expect(values["preventSwitcherHide"] == "true")
        #expect(values["pressShortcutAgainToCloseSwitcher"] == "true")
    }

    private static let mouseRowIds = [
        "trackpad.mouseTriggerButton", "trackpad.toggleShortcut", "trackpad.programmableMouseTip",
    ]

    private static let keyboardToggleRowIds = [
        "keyboard.toggleShortcut", "keyboard.pressShortcutAgainToClose",
    ]

    @Test func theNewRowsLiveInTheirOwnedTabs() {
        for id in Self.mouseRowIds {
            let item = SettingsSearchCatalog.items.first { $0.id == id }
            #expect(item?.tab == SettingsTab.trackpad.rawValue, "\(id)")
            #expect(item?.section == String(localized: "Open with Mouse"), "\(id)")
            #expect(item?.isAdvanced == false, "\(id)")
        }

        let toggleItem = SettingsSearchCatalog.items.first { $0.id == "keyboard.toggleShortcut" }
        #expect(toggleItem?.tab == SettingsTab.keyboard.rawValue)
        #expect(toggleItem?.section == String(localized: "Stay-Open Toggle Shortcut"))
        #expect(toggleItem?.isAdvanced == false)

        let pressAgainItem = SettingsSearchCatalog.items.first { $0.id == "keyboard.pressShortcutAgainToClose" }
        #expect(pressAgainItem?.tab == SettingsTab.keyboard.rawValue)
        #expect(pressAgainItem?.section == String(localized: "Switcher Shortcut"))
        #expect(pressAgainItem?.isAdvanced == false)
    }

    @Test func searchFindsTheNewRowsByMouseWords() {
        let allIds = Self.mouseRowIds + Self.keyboardToggleRowIds
        let items = SettingsSearchCatalog.items.filter { allIds.contains($0.id) }
        for query in ["mouse", "mx master", "logitech", "toggle", "middle click", "mission control", "close"] {
            #expect(items.contains { item in item.keywords.contains { $0.localizedCaseInsensitiveContains(query) } }, "\(query)")
        }
        for item in items {
            #expect(!item.title.localizedCaseInsensitiveContains("dockdoor"))
            #expect(!item.description.localizedCaseInsensitiveContains("dockdoor"))
        }
    }
}
