import SwiftUI

/// A small status line under a choice card's title.
enum SettingsChoiceBadge {
    /// Something is missing before this choice works, such as a permission.
    case lock(String)
    /// The choice works as is.
    case ok(String)

    var text: String {
        switch self {
        case let .lock(text), let .ok(text): text
        }
    }

    var symbol: String {
        switch self {
        case .lock: "lock.fill"
        case .ok: "checkmark.circle"
        }
    }

    var tint: Color {
        switch self {
        case .lock: .orange
        case .ok: .secondary
        }
    }
}

/// The shared look of a visual setting card: a picture "well" on top, a title and an optional
/// subtitle and badge below, and an accent ring when selected.
struct SettingsCardChrome<Art: View>: View {
    let title: Text
    var subtitle: Text?
    var badge: SettingsChoiceBadge?
    var isSelected = false
    var isHovered = false
    var artAspect: CGFloat = 16.0 / 10.0
    @ViewBuilder let art: Art

    static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            art
                .frame(maxWidth: .infinity)
                .aspectRatio(artAspect, contentMode: .fit)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let subtitle {
                    subtitle
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let badge {
                    Label {
                        Text(verbatim: badge.text)
                    } icon: {
                        Image(systemName: badge.symbol)
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(badge.tint)
                    .lineLimit(1)
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 2)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            SettingsCardBackground(isHovered: isHovered)
        }
        .contentShape(Self.shape)
    }
}

/// Card fill that follows the app's glass conventions.
struct SettingsCardBackground: View {
    var isHovered = false

    var body: some View {
        if #available(macOS 26.0, *) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(isHovered ? 0.06 : 0.025))
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(isHovered ? 0.08 : 0.05))
        }
    }
}

/// Accent ring plus a checkmark badge around the selected card.
struct SettingsSelectionRing: View {
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: 2)
            if differentiateWithoutColor {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary, lineWidth: 1.5)
                    .padding(2)
            }
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Color.accentColor)
                .background(Circle().fill(Color(nsColor: .windowBackgroundColor)).padding(1))
                .offset(x: 5, y: -5)
        }
        .allowsHitTesting(false)
    }
}

/// A row of clickable picture cards that pick one value. Reflows with the pane width.
struct SettingsChoiceCardRow<Value: Hashable, Art: View>: View {
    @Binding var selection: Value
    let options: [Value]
    var minCardWidth: CGFloat = 140
    var artAspect: CGFloat = 16.0 / 10.0
    let title: (Value) -> Text
    var subtitle: ((Value) -> Text?)?
    var badge: ((Value) -> SettingsChoiceBadge?)?
    @ViewBuilder let art: (Value, _ isSelected: Bool) -> Art

    @Namespace private var ringNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minCardWidth), spacing: 12, alignment: .top)], spacing: 12) {
            ForEach(options, id: \.self) { option in
                card(for: option)
            }
        }
        .padding(.vertical, 4)
        .focusable()
        .settingsFocusEffectDisabled()
        .onMoveCommand { direction in
            guard let index = options.firstIndex(of: selection) else { return }
            let offset = switch direction {
            case .left: -1
            case .right: 1
            default: 0
            }
            guard offset != 0, options.indices.contains(index + offset) else { return }
            choose(options[index + offset])
        }
    }

    private func card(for option: Value) -> some View {
        let isSelected = option == selection
        return SettingsChoiceCardButton(
            isSelected: isSelected,
            action: { choose(option) }
        ) { isHovered in
            SettingsCardChrome(
                title: title(option),
                subtitle: subtitle?(option),
                badge: badge?(option),
                isSelected: isSelected,
                isHovered: isHovered,
                artAspect: artAspect
            ) {
                art(option, isSelected)
            }
            .overlay {
                if isSelected {
                    if reduceMotion {
                        SettingsSelectionRing()
                            .transition(.opacity)
                    } else {
                        SettingsSelectionRing()
                            .matchedGeometryEffect(id: "ring", in: ringNamespace)
                    }
                }
            }
        }
    }

    private func choose(_ option: Value) {
        guard option != selection else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.85)) {
            selection = option
        }
    }
}

/// The button wrapper shared by every visual card: plain style, hover tracking and the
/// selected-state accessibility traits.
struct SettingsChoiceCardButton<Label: View>: View {
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let label: (_ isHovered: Bool) -> Label

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            // The whole card is the target, and nothing a picture inside it draws past its
            // edges can take clicks from a neighbor.
            label(isHovered)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
