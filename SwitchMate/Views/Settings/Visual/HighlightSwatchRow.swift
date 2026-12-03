import SwiftUI

/// Selection highlight color, laid out like the accent color picker in System Settings:
/// Accent (the system color, stored as `nil`), six presets and a color well for anything else.
struct HighlightSwatchRow: View {
    @Binding var color: Color?

    private static let presets: [(name: String, color: Color)] = [
        (String(localized: "Blue", comment: "Highlight color"), Color(nsColor: .systemBlue)),
        (String(localized: "Purple", comment: "Highlight color"), Color(nsColor: .systemPurple)),
        (String(localized: "Pink", comment: "Highlight color"), Color(nsColor: .systemPink)),
        (String(localized: "Orange", comment: "Highlight color"), Color(nsColor: .systemOrange)),
        (String(localized: "Green", comment: "Highlight color"), Color(nsColor: .systemGreen)),
        (String(localized: "Graphite", comment: "Highlight color"), Color(nsColor: .systemGray)),
    ]

    private var matchedPresetIndex: Int? {
        guard let color else { return nil }
        return Self.presets.firstIndex { Self.isSame($0.color, color) }
    }

    private var isCustom: Bool {
        color != nil && matchedPresetIndex == nil
    }

    var body: some View {
        HStack(spacing: 8) {
            swatch(
                name: String(localized: "Accent color", comment: "Highlight color that follows the system accent color"),
                isSelected: color == nil,
                action: { color = nil }
            ) {
                Circle()
                    .fill(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .red], center: .center))
                    .overlay(Circle().fill(Color(nsColor: .controlAccentColor)).padding(5))
            }

            ForEach(Self.presets.indices, id: \.self) { index in
                swatch(
                    name: Self.presets[index].name,
                    isSelected: matchedPresetIndex == index,
                    action: { color = Self.presets[index].color }
                ) {
                    Circle().fill(Self.presets[index].color.gradient)
                }
            }

            ColorPicker(
                String(localized: "Custom highlight color", comment: "Color well for a custom highlight color"),
                selection: Binding(
                    get: { color ?? Color(nsColor: .controlAccentColor) },
                    set: { color = $0 }
                )
            )
            .labelsHidden()
            .overlay {
                if isCustom {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.6), lineWidth: 1.5)
                        .padding(-4)
                        .allowsHitTesting(false)
                }
            }
            .help(String(localized: "Pick any color", comment: "Highlight color well tooltip"))
        }
    }

    private func swatch(
        name: String,
        isSelected: Bool,
        action: @escaping () -> Void,
        @ViewBuilder fill: () -> some View
    ) -> some View {
        Button(action: action) {
            fill()
                .frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
                .padding(3)
                .overlay(
                    Circle()
                        .strokeBorder(isSelected ? Color.primary.opacity(0.75) : Color.clear, lineWidth: 2)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// Stored colors round-trip through sRGB, so compare components with a tolerance.
    private static func isSame(_ lhs: Color, _ rhs: Color) -> Bool {
        guard let a = NSColor(lhs).usingColorSpace(.sRGB), let b = NSColor(rhs).usingColorSpace(.sRGB) else { return false }
        return abs(a.redComponent - b.redComponent) < 0.02
            && abs(a.greenComponent - b.greenComponent) < 0.02
            && abs(a.blueComponent - b.blueComponent) < 0.02
    }
}

/// The switcher's window control buttons as tappable dots: tap one to show or hide it.
struct TrafficLightDotsPicker: View {
    @Binding var enabledButtons: Set<WindowAction>
    var onAllRemoved: () -> Void

    private static let actions: [(action: WindowAction, name: String, color: Color, symbol: String)] = [
        (.close, String(localized: "Close"), Color(nsColor: .systemRed), "xmark"),
        (.minimize, String(localized: "Minimize"), Color(nsColor: .systemYellow), "minus"),
        (.toggleFullScreen, String(localized: "Fullscreen"), Color(nsColor: .systemGreen), "arrow.up.left.and.arrow.down.right"),
        (.maximize, String(localized: "Maximize"), Color(nsColor: .systemTeal), "plus"),
        (.quit, String(localized: "Quit"), Color(nsColor: .systemPink), "power"),
        (.bringToCurrentSpace, String(localized: "Bring to Current Space"), Color(nsColor: .systemIndigo), "square.on.square"),
        (.openNewWindow, String(localized: "New Window"), Color(nsColor: .systemGray), "macwindow.badge.plus"),
    ]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.actions, id: \.action) { item in
                dot(item.action, name: item.name, color: item.color, symbol: item.symbol)
            }
        }
    }

    private func dot(_ action: WindowAction, name: String, color: Color, symbol: String) -> some View {
        let isOn = enabledButtons.contains(action)
        return Button {
            if isOn {
                enabledButtons.remove(action)
                if enabledButtons.isEmpty { onAllRemoved() }
            } else {
                enabledButtons.insert(action)
            }
        } label: {
            ZStack {
                Circle()
                    .fill(isOn ? AnyShapeStyle(color.gradient) : AnyShapeStyle(Color.primary.opacity(0.08)))
                Circle()
                    .strokeBorder(isOn ? Color.black.opacity(0.15) : Color.primary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: isOn ? [] : [2, 2]))
                Image(systemName: symbol)
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(isOn ? Color.black.opacity(0.55) : Color.secondary)
            }
            .frame(width: 18, height: 18)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(isOn
            ? String(localized: "\(name): shown. Click to hide.", comment: "Window control dot tooltip")
            : String(localized: "\(name): hidden. Click to show.", comment: "Window control dot tooltip"))
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}
