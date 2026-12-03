import SwiftUI

/// A large keyboard key with a symbol or a short label.
struct BigKeyCap: View {
    let text: String
    var caption: String?
    var height: CGFloat = 46

    var body: some View {
        VStack(spacing: 1) {
            Text(verbatim: text)
                .font(.system(size: height * 0.4, weight: .medium, design: .rounded))
            if let caption {
                Text(verbatim: caption)
                    .font(.system(size: height * 0.17, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, height * 0.28)
        .frame(minWidth: height * 1.1, minHeight: height)
        .background(
            RoundedRectangle(cornerRadius: height * 0.2, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .shadow(color: .black.opacity(0.22), radius: 0, y: 1.5)
                .shadow(color: .black.opacity(0.08), radius: 3, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: height * 0.2, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
        )
    }
}

/// Keyboard › Switcher shortcut: the current shortcut as big keycaps, with Change…, reset and
/// the modifier toggles. Recording reuses `ShortcutCaptureView` unchanged.
struct ShortcutHeroCard: View {
    @ObservedObject var model: KeybindModel
    let isDefault: Bool
    let onReset: () -> Void

    private var modifiers: [ShortcutModifier] {
        ShortcutModifier.contained(in: model.modifierKey)
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                if model.isRecording {
                    Text("Press the new shortcut…", comment: "Shown while recording the switcher shortcut")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .frame(minHeight: 46)
                } else if let keybind = model.currentKeybind, keybind.keyCode != 0 {
                    ForEach(modifiers) { modifier in
                        BigKeyCap(text: modifier.symbol, caption: modifier.localizedName.lowercased())
                        Text(verbatim: "+")
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                    }
                    BigKeyCap(text: KeyboardLabel.localizedKey(for: keybind.keyCode))
                } else {
                    Text("No shortcut set")
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 46)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .animation(.easeInOut(duration: 0.15), value: model.isRecording)

            HStack(spacing: 10) {
                ModifierKeyToggles(modifierFlags: $model.modifierKey)
                Spacer()
                Button(model.isRecording ? "Cancel" : "Change…") {
                    model.isRecording.toggle()
                }
                .buttonStyle(.settings)

                SettingsResetButton(isModified: !isDefault, action: onReset)
                    .frame(width: 16)
            }
        }
        .background(
            ShortcutCaptureView(
                currentKeybind: $model.currentKeybind,
                isRecording: $model.isRecording,
                modifierKey: $model.modifierKey
            )
            .allowsHitTesting(false)
            .frame(width: 0, height: 0)
        )
    }
}

/// One row of the "while the switcher is open" key map: a keycap, what it does, and an
/// optional control to change it.
struct KeyLegendRow<Control: View>: View {
    let keycap: String
    var prefix: String?
    let action: Text
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                if let prefix {
                    Text(verbatim: prefix)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                BigKeyCap(text: keycap, height: 28)
            }
            .frame(minWidth: 64, alignment: .leading)

            action
                .font(.callout)
                .lineLimit(1)

            Spacer(minLength: 6)

            control
        }
    }
}

extension KeyLegendRow where Control == EmptyView {
    init(keycap: String, prefix: String? = nil, action: Text) {
        self.init(keycap: keycap, prefix: prefix, action: action) { EmptyView() }
    }
}
