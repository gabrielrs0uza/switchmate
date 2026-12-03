import Defaults
import SwiftUI

/// One honest background choice that mirrors `BlurView`'s precedence:
/// custom color > solid > the style (Liquid Glass, Frosted or Clear).
enum SwitcherBackgroundChoice: Hashable, CaseIterable {
    case liquidGlass
    case frosted
    case clear
    case solid
    case custom

    /// The choices this macOS can draw. Liquid Glass needs macOS 26.
    static var available: [SwitcherBackgroundChoice] {
        if #available(macOS 26.0, *) {
            return allCases
        }
        return [.frosted, .clear, .solid, .custom]
    }

    var localizedName: String {
        switch self {
        case .liquidGlass: String(localized: "Liquid Glass", comment: "Dock background style option")
        case .frosted: String(localized: "Frosted", comment: "Dock background style option")
        case .clear: String(localized: "Clear", comment: "Dock background style option")
        case .solid: String(localized: "Solid", comment: "Switcher background option")
        case .custom: String(localized: "Custom", comment: "Switcher background option")
        }
    }

    /// Reads the choice the switcher actually draws.
    static func current(
        style: DockBackgroundStyle,
        useOpaqueBackground: Bool,
        customBackgroundColor: Color?
    ) -> SwitcherBackgroundChoice {
        if customBackgroundColor != nil { return .custom }
        if useOpaqueBackground { return .solid }
        switch style {
        case .liquidGlass: return .liquidGlass
        case .frostedMaterial: return .frosted
        case .clear: return .clear
        }
    }

    /// The writes that make the switcher draw this choice. Solid and Custom leave the style
    /// alone, so going back to it later restores what was there.
    func apply(
        style: inout DockBackgroundStyle,
        useOpaqueBackground: inout Bool,
        customBackgroundColor: inout Color?
    ) {
        switch self {
        case .liquidGlass, .frosted, .clear:
            style = switch self {
            case .liquidGlass: .liquidGlass
            case .frosted: .frostedMaterial
            default: .clear
            }
            useOpaqueBackground = false
            customBackgroundColor = nil
        case .solid:
            useOpaqueBackground = true
            customBackgroundColor = nil
        case .custom:
            if customBackgroundColor == nil {
                customBackgroundColor = Self.defaultCustomColor
            }
        }
    }

    /// Custom's first color: the window background tinted with the accent color. The plain window
    /// background would look exactly like Solid, so picking Custom would seem to do nothing.
    static var defaultCustomColor: Color {
        let base = NSColor.windowBackgroundColor.usingColorSpace(.sRGB) ?? .windowBackgroundColor
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .controlAccentColor
        return Color(nsColor: base.blended(withFraction: 0.35, of: accent) ?? accent)
    }

    /// Advanced overrides that sit on top of every background: a hidden or faded panel makes all
    /// five swatches look alike, so picking one puts them back.
    static func clearOverrides(hideBackground: inout Bool, backgroundOpacity: inout CGFloat) {
        hideBackground = false
        backgroundOpacity = Defaults.Keys.dockPreviewBackgroundOpacity.defaultValue
    }

    /// A Defaults-backed binding for the swatch row.
    static func binding() -> Binding<SwitcherBackgroundChoice> {
        Binding(
            get: {
                current(
                    style: Defaults[.dockBackgroundStyle],
                    useOpaqueBackground: Defaults[.useOpaquePreviewBackground],
                    customBackgroundColor: Defaults[.customBackgroundColor]
                )
            },
            set: { choice in
                var style = Defaults[.dockBackgroundStyle]
                var opaque = Defaults[.useOpaquePreviewBackground]
                var custom = Defaults[.customBackgroundColor]
                choice.apply(style: &style, useOpaqueBackground: &opaque, customBackgroundColor: &custom)
                if style != Defaults[.dockBackgroundStyle] { Defaults[.dockBackgroundStyle] = style }
                if opaque != Defaults[.useOpaquePreviewBackground] { Defaults[.useOpaquePreviewBackground] = opaque }
                if custom != Defaults[.customBackgroundColor] { Defaults[.customBackgroundColor] = custom }

                var hide = Defaults[.hideHoverContainerBackground]
                var opacity = Defaults[.dockPreviewBackgroundOpacity]
                clearOverrides(hideBackground: &hide, backgroundOpacity: &opacity)
                if hide != Defaults[.hideHoverContainerBackground] { Defaults[.hideHoverContainerBackground] = hide }
                if opacity != Defaults[.dockPreviewBackgroundOpacity] { Defaults[.dockPreviewBackgroundOpacity] = opacity }
            }
        )
    }

    /// `appearance` with this choice substituted, so a swatch renders through the real `BlurView`.
    func previewAppearance(from appearance: BackgroundAppearance) -> BackgroundAppearance {
        var style = appearance.style
        var opaque = appearance.useOpaqueBackground
        var custom = appearance.customBackgroundColor
        apply(style: &style, useOpaqueBackground: &opaque, customBackgroundColor: &custom)
        return BackgroundAppearance(
            style: style,
            material: appearance.material,
            glassFlavor: appearance.glassFlavor,
            glassRefraction: appearance.glassRefraction,
            glassOpacity: appearance.glassOpacity,
            glassBlurRadius: appearance.glassBlurRadius,
            glassSaturation: appearance.glassSaturation,
            glassVariant: appearance.glassVariant,
            tintOpacity: appearance.tintOpacity,
            borderOpacity: appearance.borderOpacity,
            borderWidth: appearance.borderWidth,
            useOpaqueBackground: opaque,
            customBackgroundColor: custom
        )
    }
}

/// Appearance › Background: one swatch per background, each drawn by the real `BlurView`
/// over a crop of the desktop picture.
struct BackgroundStyleSwatches: View {
    @Binding var choice: SwitcherBackgroundChoice
    let appearance: BackgroundAppearance

    @State private var wallpaper: NSImage? = SettingsWallpaper.cached
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(SwitcherBackgroundChoice.available, id: \.self) { option in
                swatch(option)
            }
            Spacer(minLength: 0)
        }
        .onAppear {
            SettingsWallpaper.load { wallpaper = $0 }
        }
    }

    private func swatch(_ option: SwitcherBackgroundChoice) -> some View {
        let isSelected = option == choice
        return SettingsChoiceCardButton(isSelected: isSelected, action: {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                choice = option
            }
        }) { isHovered in
            VStack(spacing: 6) {
                ZStack {
                    backdrop
                    BlurView(cornerRadius: 8, appearance: option.previewAppearance(from: appearance))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.3), lineWidth: 0.5)
                        )
                        .overlay {
                            if option == .custom, appearance.customBackgroundColor == nil {
                                Image(systemName: "eyedropper.halffull")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(9)
                }
                .frame(width: 76, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.25 : 0.1), lineWidth: isSelected ? 2.5 : 1)
                )

                Text(verbatim: option.localizedName)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
        }
        .help(option.localizedName)
        .accessibilityLabel(Text(verbatim: option.localizedName))
    }

    private var backdrop: some View {
        Group {
            if let wallpaper {
                Image(nsImage: wallpaper)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [Color(nsColor: .controlAccentColor).opacity(0.55), .teal.opacity(0.5), .orange.opacity(0.35)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .frame(width: 76, height: 52)
        .clipped()
        // The filled wallpaper is wider than the tile and would otherwise hit-test over the
        // neighboring swatch.
        .allowsHitTesting(false)
    }
}
