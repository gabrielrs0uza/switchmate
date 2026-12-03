import SwiftUI

struct SettingsChipOption<Value: Hashable> {
    let value: Value
    let title: String
    var symbol: String?
    /// Tooltip and VoiceOver hint.
    var help: String?

    init(_ value: Value, _ title: String, symbol: String? = nil, help: String? = nil) {
        self.value = value
        self.title = title
        self.symbol = symbol
        self.help = help
    }
}

/// A capsule track of buttons that picks one value. The selected chip gets an accent capsule
/// that slides between chips. Built from plain buttons, never a segmented picker.
struct SettingsSegmentedChips<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [SettingsChipOption<Value>]
    /// Runs on every tap, including a tap on the chip that is already selected.
    var onSelect: ((Value) -> Void)?
    var compact = false

    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                chip(option)
            }
        }
        .padding(2)
        .background {
            SettingsChipTrack()
        }
        .fixedSize()
        .focusable()
        .settingsFocusEffectDisabled()
        .onMoveCommand { direction in
            guard let index = options.firstIndex(where: { $0.value == selection }) else { return }
            let offset = switch direction {
            case .left: -1
            case .right: 1
            default: 0
            }
            guard offset != 0, options.indices.contains(index + offset) else { return }
            choose(options[index + offset].value)
        }
        .opacity(isEnabled ? 1 : 0.5)
    }

    private func chip(_ option: SettingsChipOption<Value>) -> some View {
        let isSelected = option.value == selection
        return Button {
            choose(option.value)
        } label: {
            HStack(spacing: 5) {
                if let symbol = option.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: compact ? 10 : 11, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                }
                Text(verbatim: option.title)
                    .font(compact ? .caption.weight(isSelected ? .semibold : .regular) : .callout.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 3 : 4)
            .background {
                if isSelected {
                    selectedCapsule
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(option.help ?? option.title)
        .accessibilityLabel(Text(verbatim: option.title))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var selectedCapsule: some View {
        let capsule = Capsule(style: .continuous)
            .fill(Color.accentColor.opacity(0.22))
            .overlay(Capsule(style: .continuous).strokeBorder(Color.accentColor.opacity(differentiateWithoutColor ? 0.9 : 0.4), lineWidth: differentiateWithoutColor ? 1.5 : 1))
        if reduceMotion {
            capsule
        } else {
            capsule.matchedGeometryEffect(id: "selection", in: namespace)
        }
    }

    private func choose(_ value: Value) {
        if value != selection {
            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.85)) {
                selection = value
            }
        }
        onSelect?(value)
    }
}

private struct SettingsChipTrack: View {
    var body: some View {
        if #available(macOS 26.0, *) {
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(0.03))
                .glassEffect(.regular, in: Capsule(style: .continuous))
        } else {
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(0.06))
        }
    }
}
