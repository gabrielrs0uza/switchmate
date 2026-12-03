import SwiftUI

/// A feature card for one trackpad gesture: an animated diagram, a caption, an optional header
/// toggle and the gesture's own controls.
struct TrackpadGestureCard<Controls: View>: View {
    let title: LocalizedStringKey
    let caption: LocalizedStringKey
    let diagram: TrackpadDiagram.Kind
    var fingers = 3
    var isOn: Binding<Bool>?
    @ViewBuilder let controls: Controls

    private var isActive: Bool {
        isOn?.wrappedValue ?? true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                if let isOn {
                    Toggle(isOn: isOn) { Text(title) }
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }

            TrackpadDiagram(kind: diagram, fingers: fingers, isActive: isActive)
                .frame(maxWidth: .infinity)
                .frame(height: 104)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )

            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            controls
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SettingsCardBackground())
    }
}

/// A drawn trackpad with finger dots that act out a gesture.
struct TrackpadDiagram: View {
    enum Kind: Equatable {
        /// Open: up, or to either side.
        case open(horizontal: Bool)
        /// Keep fingers down and slide to choose.
        case choose
        /// Swipe down to close.
        case dismiss
    }

    let kind: Kind
    let fingers: Int
    var isActive = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var animates: Bool {
        guard #available(macOS 14.0, *) else { return false }
        return isActive && !reduceMotion
    }

    /// Steps the dots walk through, as offsets in units of the travel distance.
    private var phases: [CGSize] {
        switch kind {
        case .open(horizontal: false): [.zero, CGSize(width: 0, height: -1), CGSize(width: 0, height: -1.15)]
        case .open(horizontal: true): [.zero, CGSize(width: -1, height: 0), .zero, CGSize(width: 1, height: 0)]
        case .choose: [CGSize(width: -1, height: 0), .zero, CGSize(width: 1, height: 0), .zero]
        case .dismiss: [.zero, CGSize(width: 0, height: 1), CGSize(width: 0, height: 1.15)]
        }
    }

    private var staticSymbol: String {
        switch kind {
        case .open(horizontal: false): "arrow.up"
        case .open(horizontal: true), .choose: "arrow.left.and.right"
        case .dismiss: "arrow.down"
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                    .frame(width: 120, height: 70)

                if #available(macOS 14.0, *), animates {
                    PhaseAnimatorDots(phases: phases, fingers: fingers, fades: kind != .choose)
                } else {
                    VStack(spacing: 4) {
                        FingerDots(count: fingers)
                        Image(systemName: staticSymbol)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }

            if kind == .choose {
                if #available(macOS 14.0, *), animates {
                    ChooseStripAnimated(phases: phases)
                } else {
                    MiniCardStrip(highlighted: 1)
                }
            }
        }
        .opacity(isActive ? 1 : 0.4)
        .accessibilityHidden(true)
    }
}

private struct FingerDots: View {
    let count: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0 ..< count, id: \.self) { _ in
                Circle()
                    .fill(Color.accentColor.gradient)
                    .frame(width: 9, height: 9)
                    .shadow(color: Color.accentColor.opacity(0.4), radius: 2)
            }
        }
    }
}

@available(macOS 14.0, *)
private struct PhaseAnimatorDots: View {
    let phases: [CGSize]
    let fingers: Int
    let fades: Bool

    private let travel: CGFloat = 16

    var body: some View {
        FingerDots(count: fingers)
            .phaseAnimator(phases) { dots, phase in
                dots
                    .offset(x: phase.width * travel, y: phase.height * travel)
                    .opacity(fades && abs(phase.width) + abs(phase.height) > 1.05 ? 0 : 1)
            } animation: { phase in
                abs(phase.width) + abs(phase.height) > 1.05 ? .easeOut(duration: 0.25) : .easeInOut(duration: 0.55)
            }
    }
}

@available(macOS 14.0, *)
private struct ChooseStripAnimated: View {
    let phases: [CGSize]

    var body: some View {
        MiniCardStrip(highlighted: 1)
            .hidden()
            .phaseAnimator(phases) { _, phase in
                MiniCardStrip(highlighted: Int(phase.width.rounded()) + 1)
            } animation: { _ in
                .easeInOut(duration: 0.55)
            }
    }
}

private struct MiniCardStrip: View {
    let highlighted: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0 ..< 3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(index == highlighted ? Color.accentColor.opacity(0.8) : Color.primary.opacity(0.12))
                    .frame(width: 22, height: 14)
            }
        }
    }
}

/// Light / Medium / Strong. Every tap plays that strength right away, including a tap on the
/// selected pill and while haptics are turned off, so it can be felt before turning it on.
struct HapticStrengthPills: View {
    @Binding var strength: SwitcherHapticsStrength

    var body: some View {
        SettingsSegmentedChips(
            selection: $strength,
            options: [
                SettingsChipOption(.light, SwitcherHapticsStrength.light.localizedName, symbol: "circle.dotted",
                                   help: String(localized: "Click to feel it", comment: "Haptic strength pill tooltip")),
                SettingsChipOption(.medium, SwitcherHapticsStrength.medium.localizedName, symbol: "circle.circle",
                                   help: String(localized: "Click to feel it", comment: "Haptic strength pill tooltip")),
                SettingsChipOption(.strong, SwitcherHapticsStrength.strong.localizedName, symbol: "circle.inset.filled",
                                   help: String(localized: "Click to feel it", comment: "Haptic strength pill tooltip")),
            ],
            onSelect: { SwitcherHapticsManager.shared.preview($0) }
        )
    }
}
