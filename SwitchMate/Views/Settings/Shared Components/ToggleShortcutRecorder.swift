import Carbon.HIToolbox
import SwiftUI

/// Inline shortcut recorder for `Defaults[.switcherToggleKeybind]`, shared between
/// Keyboard → Stay-Open Toggle Shortcut and Trackpad & Mouse → Programmable Mouse.
struct ToggleShortcutRecorder: View {
    @Binding var keybind: UserKeyBind?
    let mainKeybind: UserKeyBind
    var showSuggestedPresetButton = false
    var clashHelp: String

    @State private var pendingModifiers = ShortcutModifier.modifierFlags(for: [.control, .option])

    static func suggestedKeybind(avoiding mainKeybind: UserKeyBind) -> UserKeyBind {
        let preferred = UserKeyBind(
            keyCode: UInt16(kVK_Tab),
            modifierFlags: ShortcutModifier.modifierFlags(for: [.control, .option])
        )
        if preferred != mainKeybind {
            return preferred
        }
        return UserKeyBind(
            keyCode: UInt16(kVK_Space),
            modifierFlags: ShortcutModifier.modifierFlags(for: [.control, .option])
        )
    }

    static func displayLabel(for keybind: UserKeyBind) -> String {
        let modifiers = ShortcutModifier.contained(in: keybind.modifierFlags).map(\.symbol).joined()
        let key = KeyboardLabel.localizedKey(for: keybind.keyCode)
        return modifiers.isEmpty ? key : "\(modifiers) \(key)"
    }

    private var toggleKeyCode: Binding<UInt16> {
        Binding(
            get: { keybind?.keyCode ?? 0 },
            set: { keyCode in
                keybind = keyCode == 0
                    ? nil
                    : UserKeyBind(keyCode: keyCode, modifierFlags: keybind?.modifierFlags ?? pendingModifiers)
            }
        )
    }

    private var toggleModifiers: Binding<Int> {
        Binding(
            get: { keybind?.modifierFlags ?? pendingModifiers },
            set: { flags in
                pendingModifiers = flags
                if var existing = keybind {
                    existing.modifierFlags = flags
                    keybind = existing
                }
            }
        )
    }

    private var clashesWithMain: Bool {
        guard let keybind else { return false }
        return keybind == mainKeybind
    }

    private var suggested: UserKeyBind {
        Self.suggestedKeybind(avoiding: mainKeybind)
    }

    var body: some View {
        HStack(spacing: 8) {
            ModifierKeyToggles(modifierFlags: toggleModifiers, compact: true, inheritedModifierFlags: 0)
            Text("+")
                .foregroundStyle(.secondary)
            KeyCaptureButton(keyCode: toggleKeyCode, emptyLabel: String(localized: "Not set"))

            if showSuggestedPresetButton, keybind == nil {
                Button(String(localized: "Set to \(Self.displayLabel(for: suggested))", comment: "One-click button to set a suggested toggle shortcut")) {
                    keybind = suggested
                }
                .buttonStyle(.settings)
                .controlSize(.small)
            }

            if clashesWithMain {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .help(clashHelp)
            }

            Button {
                keybind = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(String(localized: "Clear toggle shortcut"))
            .accessibilityLabel(String(localized: "Clear toggle shortcut"))
            .opacity(keybind == nil ? 0 : 1)
            .disabled(keybind == nil)
        }
    }
}
