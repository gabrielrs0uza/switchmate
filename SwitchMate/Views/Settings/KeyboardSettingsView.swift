import Carbon.HIToolbox
import Defaults
import SwiftUI

struct KeyboardSettingsView: View {
    @Default(.enableWindowSwitcher) var enableWindowSwitcher
    @Default(.enableWindowSwitcherSearch) var enableWindowSwitcherSearch
    @Default(.searchBarDisplayMode) var searchBarDisplayMode
    @Default(.searchTriggerKey) var searchTriggerKey
    @Default(.preventSwitcherHide) var preventSwitcherHide
    @Default(.pressShortcutAgainToCloseSwitcher) var pressShortcutAgainToCloseSwitcher
    @Default(.switcherToggleKeybind) var switcherToggleKeybind
    @Default(.UserKeybind) var mainKeybind
    @Default(.fullscreenAppBlacklist) var fullscreenAppBlacklist
    @Default(.alternateKeybindKey) var alternateKeybindKey
    @Default(.alternateKeybindMode) var alternateKeybindMode
    @Default(.alternateKeybindModifierFlags) var alternateKeybindModifierFlags
    @Default(.additionalAlternateKeybinds) var additionalAlternateKeybinds
    @Default(.requireShiftTabToGoBack) var requireShiftTabToGoBack
    @Default(.switcherBackwardKeyCode) var switcherBackwardKeyCode
    @Default(.windowSwitcherSelectionKeyCode) var selectionKeyCode
    @Default(.enableVimMotions) var enableVimMotions
    @Default(.passArrowsThroughToSystem) var passArrowsThroughToSystem
    @Default(.cmdShortcut1Key) var cmdShortcut1Key
    @Default(.cmdShortcut1Action) var cmdShortcut1Action
    @Default(.cmdShortcut2Key) var cmdShortcut2Key
    @Default(.cmdShortcut2Action) var cmdShortcut2Action
    @Default(.cmdShortcut3Key) var cmdShortcut3Key
    @Default(.cmdShortcut3Action) var cmdShortcut3Action

    @StateObject private var keybindModel = KeybindModel()
    @State private var showingAddBlacklistAppSheet = false
    @State private var newBlacklistApp = ""

    var body: some View {
        SettingsFormView {
            if !enableWindowSwitcher {
                Section {
                    SettingsNote(icon: "info.circle", text: "The window switcher is turned off, so these shortcuts do nothing. Turn it back on in General › Advanced.")
                }
            }

            shortcutSection
            toggleShortcutSection
            whileOpenSection
            alternateShortcutsSection

            SettingsAdvancedGroup(tab: .keyboard) {
                advancedNavigationSection
                advancedBlacklistSection
            }
        }
        .onAppear {
            keybindModel.modifierKey = Defaults[.UserKeybind].modifierFlags
            keybindModel.currentKeybind = Defaults[.UserKeybind]
        }
        .onChange(of: keybindModel.modifierKey) { newValue in
            if let currentKeybind = keybindModel.currentKeybind, currentKeybind.keyCode != 0 {
                let updatedKeybind = UserKeyBind(keyCode: currentKeybind.keyCode, modifierFlags: newValue)
                Defaults[.UserKeybind] = updatedKeybind
                keybindModel.currentKeybind = updatedKeybind
            }
        }
    }

    // MARK: - Switcher shortcut

    private static let defaultKeybind = UserKeyBind(keyCode: 48, modifierFlags: Defaults[.Int64maskAlternate])

    private var isDefaultShortcut: Bool {
        keybindModel.currentKeybind?.keyCode == Self.defaultKeybind.keyCode
            && keybindModel.currentKeybind?.modifierFlags == Self.defaultKeybind.modifierFlags
    }

    private var releaseToSelect: Binding<Bool> {
        Binding(get: { !preventSwitcherHide }, set: { preventSwitcherHide = !$0 })
    }

    private var mainShortcutLabel: String {
        ToggleShortcutRecorder.displayLabel(for: keybindModel.currentKeybind ?? mainKeybind)
    }

    private var shortcutSection: some View {
        SettingsSection("Switcher Shortcut", footer: "Click the modifier keys to toggle them; you can combine several. Left and right Command, Option and Control both work. You can also hold the modifiers while recording.") {
            ShortcutHeroCard(model: keybindModel, isDefault: isDefaultShortcut) {
                Defaults[.UserKeybind] = Self.defaultKeybind
                keybindModel.currentKeybind = Self.defaultKeybind
                keybindModel.modifierKey = Self.defaultKeybind.modifierFlags
            }
            .settingsSearchTarget("gestures.switcherKeybind")

            VStack(alignment: .leading, spacing: 6) {
                Text("When you let go")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                SettingsChoiceCardRow(
                    selection: releaseToSelect,
                    options: [true, false],
                    minCardWidth: 200,
                    artAspect: 2.6,
                    title: { switches in
                        switches ? Text("Switch on release") : Text("Stay open until I pick")
                    },
                    subtitle: { switches in
                        switches
                            ? Text("Letting go of the modifier switches to the selected window immediately.")
                            : Text("The switcher stays up with Search; click a window or press Return to switch.")
                    }
                ) { switches, isSelected in
                    ReleaseBehaviorArt(switchesOnRelease: switches, isSelected: isSelected)
                }
            }
            .settingsSearchTarget("windowSwitcher.releaseToSelect")

            if preventSwitcherHide {
                Toggle(isOn: $pressShortcutAgainToCloseSwitcher) {
                    Text("Press \(mainShortcutLabel) again to close")
                }
                .settingsSearchTarget("keyboard.pressShortcutAgainToClose")
                .settingsAnnotation("Turns \(mainShortcutLabel) into a one-press toggle, like Mission Control.")
            }
        }
    }

    // MARK: - Stay-open toggle shortcut

    private var toggleShortcutSection: some View {
        SettingsSection(
            "Stay-Open Toggle Shortcut",
            footer: "1st press opens SwitchMate and keeps it open with Search; 2nd press closes it. Independent from \(mainShortcutLabel) — great for Launcher mode or mapping to a programmable mouse."
        ) {
            LabeledContent("Toggle shortcut") {
                ToggleShortcutRecorder(
                    keybind: $switcherToggleKeybind,
                    mainKeybind: keybindModel.currentKeybind ?? mainKeybind,
                    showSuggestedPresetButton: false,
                    clashHelp: String(localized: "This is also the main switcher shortcut. Pick a different key or use Stay open until I pick above.")
                )
            }
            .settingsSearchTarget("keyboard.toggleShortcut")
        }
    }

    // MARK: - While the switcher is open

    private var modifierPrefix: String {
        let switcherModifiers = ShortcutModifier.contained(in: keybindModel.modifierKey)
        guard !switcherModifiers.isEmpty, !switcherModifiers.contains(.command) else { return "⌘" }
        return "⌘/" + switcherModifiers.map(\.symbol).joined()
    }

    private var whileOpenSection: some View {
        SettingsSection("While the Switcher Is Open", footer: "Hold ⌘ or the switcher's modifier and press a key to act on the selected window.") {
            KeyLegendRow(keycap: "⇥", action: Text("Next window"))

            KeyLegendRow(keycap: KeyboardLabel.localizedKey(for: switcherBackwardKeyCode), action: Text("Previous window")) {
                HStack(spacing: 8) {
                    KeyCaptureButton(keyCode: $switcherBackwardKeyCode, captureModifiers: true)
                    SettingsResetButton(isModified: switcherBackwardKeyCode != 56) { switcherBackwardKeyCode = 56 }
                        .frame(width: 16)
                }
            }
            .settingsSearchTarget("gestures.backwardKey")

            KeyLegendRow(keycap: KeyboardLabel.localizedKey(for: selectionKeyCode), action: Text("Switch to the selected window")) {
                HStack(spacing: 8) {
                    KeyCaptureButton(keyCode: $selectionKeyCode)
                    SettingsResetButton(isModified: selectionKeyCode != UInt16(kVK_Return)) { selectionKeyCode = UInt16(kVK_Return) }
                        .frame(width: 16)
                }
            }
            .settingsSearchTarget("gestures.selectionKey")

            if SearchBarDisplayMode.resolved(isEnabled: enableWindowSwitcherSearch, mode: searchBarDisplayMode).isEnabled {
                KeyLegendRow(
                    keycap: KeyboardLabel.localizedKey(for: searchTriggerKey),
                    action: Text("Open search & stay open")
                ) {
                    HStack(spacing: 8) {
                        KeyCaptureButton(keyCode: $searchTriggerKey)
                        Color.clear.frame(width: 16, height: 1)
                    }
                }
                .settingsSearchTarget("gestures.searchTriggerKey")
            }

            cmdShortcutRow(keyBinding: $cmdShortcut1Key, actionBinding: $cmdShortcut1Action)
                .settingsSearchTarget("gestures.cmdShortcuts")
            cmdShortcutRow(keyBinding: $cmdShortcut2Key, actionBinding: $cmdShortcut2Action)
            cmdShortcutRow(keyBinding: $cmdShortcut3Key, actionBinding: $cmdShortcut3Action)

            HStack {
                Spacer()
                Button("Reset Window Shortcuts") {
                    cmdShortcut1Key = Defaults.Keys.cmdShortcut1Key.defaultValue
                    cmdShortcut1Action = Defaults.Keys.cmdShortcut1Action.defaultValue
                    cmdShortcut2Key = Defaults.Keys.cmdShortcut2Key.defaultValue
                    cmdShortcut2Action = Defaults.Keys.cmdShortcut2Action.defaultValue
                    cmdShortcut3Key = Defaults.Keys.cmdShortcut3Key.defaultValue
                    cmdShortcut3Action = Defaults.Keys.cmdShortcut3Action.defaultValue
                }
                .buttonStyle(.settings)
            }
        }
    }

    private func cmdShortcutRow(keyBinding: Binding<UInt16>, actionBinding: Binding<WindowAction>) -> some View {
        KeyLegendRow(
            keycap: keyBinding.wrappedValue == 0 ? "–" : KeyboardLabel.localizedKey(for: keyBinding.wrappedValue),
            prefix: modifierPrefix,
            action: Text(verbatim: actionBinding.wrappedValue.localizedName)
        ) {
            HStack(spacing: 6) {
                KeyCaptureButton(keyCode: keyBinding)
                Image(systemName: "arrow.right")
                    .foregroundStyle(.tertiary)
                Picker("Action", selection: actionBinding) {
                    ForEach(WindowAction.gestureActions, id: \.self) { windowAction in
                        Label(windowAction.localizedName, systemImage: windowAction.iconName)
                            .tag(windowAction)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    // MARK: - Alternate shortcuts

    private var alternateShortcutsSection: some View {
        SettingsSection("Alternate Shortcuts", footer: "Extra trigger keys that open the switcher with a different filter. Alternates with no modifiers selected use the main shortcut's modifiers.") {
            alternateShortcutRow(firstAlternate, index: 0, canRemove: alternateKeybindKey != 0 || !additionalAlternateKeybinds.isEmpty, onRemove: removeFirstAlternate)
                .settingsSearchTarget("gestures.alternateShortcut")

            ForEach(Array($additionalAlternateKeybinds.enumerated()), id: \.element.id) { offset, alternate in
                let id = alternate.wrappedValue.id
                alternateShortcutRow(alternate, index: offset + 1, canRemove: true) {
                    additionalAlternateKeybinds.removeAll { $0.id == id }
                }
            }

            Button {
                additionalAlternateKeybinds.append(AlternateKeybind())
            } label: {
                Label("Add Alternate Shortcut", systemImage: "plus")
            }
            .buttonStyle(.settings)
        }
    }

    private var firstAlternate: Binding<AlternateKeybind> {
        Binding(
            get: {
                AlternateKeybind(keyCode: alternateKeybindKey, modifierFlags: alternateKeybindModifierFlags, mode: alternateKeybindMode)
            },
            set: { AlternateKeybind.first = $0 }
        )
    }

    private func removeFirstAlternate() {
        if additionalAlternateKeybinds.isEmpty {
            alternateKeybindKey = 0
        } else {
            AlternateKeybind.first = additionalAlternateKeybinds.removeFirst()
        }
    }

    private func alternateShortcutRow(_ alternate: Binding<AlternateKeybind>, index: Int, canRemove: Bool, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            ModifierKeyToggles(modifierFlags: alternate.modifierFlags, compact: true, inheritedModifierFlags: keybindModel.modifierKey)
            Text("+")
                .foregroundStyle(.secondary)

            KeyCaptureButton(keyCode: alternate.keyCode, emptyLabel: "Not set", allowsEscape: true)

            if isConflictingAlternate(at: index) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .help(String(localized: "This shortcut is already used by another window switcher shortcut."))
            }

            Spacer()

            Picker("Mode", selection: alternate.mode) {
                ForEach(SwitcherInvocationMode.allCases) { mode in
                    Text(mode.localizedName).tag(mode)
                }
            }
            .labelsHidden()
            .fixedSize()

            Button(action: onRemove) {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(String(localized: "Remove alternate shortcut"))
            .accessibilityLabel(String(localized: "Remove alternate shortcut"))
            .opacity(canRemove ? 1 : 0)
            .disabled(!canRemove)
        }
    }

    private func isConflictingAlternate(at index: Int) -> Bool {
        let primary = keybindModel.currentKeybind ?? Defaults[.UserKeybind]
        let resolved = AlternateKeybind.all.map {
            $0.resolved(primaryModifierFlags: primary.modifierFlags)
        }
        guard resolved.indices.contains(index), let current = resolved[index] else { return false }
        let matches = { (other: UserKeyBind) in
            other.keyCode == current.keyCode && other.modifierFlags == current.modifierFlags
        }
        return matches(primary) || resolved.prefix(index).compactMap { $0 }.contains(where: matches)
    }

    // MARK: - Advanced

    private var advancedNavigationSection: some View {
        SettingsSection("Advanced · Navigation") {
            Toggle(isOn: $requireShiftTabToGoBack) {
                Text("Require \(KeyboardLabel.localizedKey(for: switcherBackwardKeyCode))+Tab to go back")
            }
            .settingsSearchTarget("gestures.requireShiftTab")
            .settingsAnnotation("When enabled, pressing the backward key alone won't go back. Use it with Tab to navigate backward.")

            Toggle(isOn: $enableVimMotions) { Text("Enable Vim motions") }
                .settingsSearchTarget("gestures.vimMotions")
                .settingsAnnotation("Use H/J/K/L keys to navigate left/down/up/right in the window switcher. Disabled while search is focused.")

            Toggle(isOn: $passArrowsThroughToSystem) { Text("Pass arrow keys through to the system") }
                .settingsSearchTarget("gestures.arrowPassthrough")
                .settingsAnnotation("When enabled, Ctrl+Arrow keys will be passed through to the system instead of navigating the switcher. Useful for Spaces switching.")
        }
    }

    private var advancedBlacklistSection: some View {
        SettingsListSection(
            title: "Advanced · Fullscreen App Blacklist",
            footer: "Apps in this list will not respond to window switcher shortcuts when in fullscreen mode.",
            items: fullscreenAppBlacklist,
            itemIcon: "app",
            emptyText: "No apps in blacklist",
            addTitle: "Add App",
            onAdd: { showingAddBlacklistAppSheet = true },
            onRemove: { appName in fullscreenAppBlacklist.removeAll { $0 == appName } },
            onRemoveAll: { fullscreenAppBlacklist.removeAll() }
        )
        .settingsSearchTarget("gestures.fullscreenBlacklist")
        .sheet(isPresented: $showingAddBlacklistAppSheet) {
            AddBlacklistAppSheet(
                isPresented: $showingAddBlacklistAppSheet,
                appNameToAdd: $newBlacklistApp,
                onAdd: { appName in
                    if !appName.isEmpty, !fullscreenAppBlacklist.contains(where: { $0.caseInsensitiveCompare(appName) == .orderedSame }) {
                        fullscreenAppBlacklist.append(appName)
                    }
                }
            )
        }
    }
}
