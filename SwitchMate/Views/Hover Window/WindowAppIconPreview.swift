import Defaults
import SwiftUI

/// One entry of the App Icons switcher layout: the app's large icon with the window title
/// underneath, in the same card chrome as the other layouts (background, selection, active
/// window border, traffic lights). It needs no window image, so it works without Screen Recording.
struct WindowAppIconPreview: View, Equatable {
    let windowInfo: WindowInfo
    let index: Int
    let handleWindowAction: (WindowAction) -> Void
    let isSelected: Bool
    let mockPreviewActive: Bool
    let onTap: (() -> Void)?
    let onHoverIndexChange: ((Int?, CGPoint?) -> Void)?
    var appearance: PreviewAppearanceSettings
    let backgroundAppearance: BackgroundAppearance
    let focusedWindowID: CGWindowID?
    var spaceBadge: SpaceBadge? = nil

    @State private var isHovering = false

    /// Room above the icon for the traffic light pill.
    private static let controlsInset: CGFloat = 28

    static func == (l: Self, r: Self) -> Bool {
        l.index == r.index && l.isSelected == r.isSelected
            && l.mockPreviewActive == r.mockPreviewActive
            && l.appearance == r.appearance
            && l.windowInfo.viewSnapshot == r.windowInfo.viewSnapshot
            && l.backgroundAppearance == r.backgroundAppearance
            && l.focusedWindowID == r.focusedWindowID
            && l.spaceBadge == r.spaceBadge
    }

    private var isActiveWindow: Bool {
        guard appearance.showActiveWindowBorder, windowInfo.app.isActive else { return false }
        return windowInfo.id == focusedWindowID
    }

    private var appName: String {
        windowInfo.app.localizedName ?? "Unknown"
    }

    private var windowTitle: String? {
        guard appearance.showWindowTitle else { return nil }
        let title = windowInfo.windowName ?? ""
        return title.isEmpty || title == appName ? nil : title
    }

    /// Minimized and hidden windows are dimmed and labelled, like in the other layouts.
    private var isDimmed: Bool {
        appearance.showMinimizedHiddenLabels && (windowInfo.isMinimized || windowInfo.isHidden)
    }

    /// App name and subtitle both off: an icon-only card, without the label rows.
    private var showsLabels: Bool {
        WindowSwitcherLayout.appIconCardShowsLabels(
            showAppName: appearance.showAppName,
            showWindowTitle: appearance.showWindowTitle
        )
    }

    private var stateLabel: String? {
        if windowInfo.isWindowlessApp {
            guard appearance.showWindowTitle else { return nil }
            return String(localized: "No Open Windows", comment: "Label for running apps without any open windows in the window switcher")
        }
        guard isDimmed else { return nil }
        return windowInfo.isMinimized
            ? String(localized: "Minimized", comment: "Window state badge")
            : String(localized: "Hidden", comment: "Window state badge")
    }

    private var shouldShowTrafficLightButtons: Bool {
        guard appearance.trafficLightVisibility != .never else { return false }
        if windowInfo.isWindowlessApp { return appearance.showWindowlessAppQuitButton }
        return windowInfo.closeButton != nil && !isDimmed
    }

    private var highlightColor: Color {
        appearance.hoverHighlightColor ?? Color(nsColor: .controlAccentColor)
    }

    var body: some View {
        let size = WindowSwitcherLayout.appIconCardSize(iconScale: appearance.appIconScale, showsLabels: showsLabels)

        VStack(spacing: 6) {
            icon
                .padding(.top, Self.controlsInset)
            if showsLabels {
                labels
            }
        }
        .padding(.horizontal, 8)
        .frame(width: size.width, height: size.height, alignment: .top)
        .overlay(alignment: .top) {
            if shouldShowTrafficLightButtons {
                TrafficLightButtons(
                    displayMode: appearance.trafficLightVisibility,
                    hoveringOverParentWindow: isSelected || isHovering,
                    onWindowAction: handleWindowAction,
                    pillStyling: !appearance.disableDockStyleTrafficLights,
                    mockPreviewActive: mockPreviewActive,
                    enabledButtons: windowInfo.isWindowlessApp ? [.quit] : appearance.enabledTrafficLightButtons,
                    useMonochrome: appearance.useMonochromeTrafficLights,
                    buttonScale: min(appearance.trafficLightButtonScale, 1),
                    backgroundAppearance: backgroundAppearance
                )
                .padding(.top, 4)
            }
        }
        .background { cardBackground }
        .opacity(isSelected ? 1.0 : appearance.unselectedContentOpacity)
        .contentShape(RoundedRectangle(cornerRadius: appearance.radii.card, style: .continuous))
        .onContinuousHover { phase in
            let setHoverState: (Bool) -> Void = { newState in
                if appearance.showAnimations {
                    withAnimation(.snappy(duration: 0.175)) { isHovering = newState }
                } else {
                    isHovering = newState
                }
            }

            switch phase {
            case let .active(location):
                if !isHovering { setHoverState(true) }
                onHoverIndexChange?(index, location)
            case .ended:
                onHoverIndexChange?(nil, nil)
                if isHovering { setHoverState(false) }
            }
        }
        .windowPreviewInteractions(
            windowInfo: windowInfo,
            handleWindowAction: handleWindowAction,
            onTap: onTap
        )
        .allowsHitTesting(!mockPreviewActive)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(windowTitle.map { "\(appName), \($0)" } ?? appName)
    }

    private var icon: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let appIcon = windowInfo.app.icon {
                    Image(nsImage: appIcon)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "app.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: WindowSwitcherLayout.appIconSize(iconScale: appearance.appIconScale), height: WindowSwitcherLayout.appIconSize(iconScale: appearance.appIconScale))
            .opacity(isDimmed ? 0.5 : 1)

            if let spaceBadge {
                SpaceNumberBadge(badge: spaceBadge, font: .caption2, backgroundAppearance: backgroundAppearance)
                    .offset(x: 10, y: 2)
            }
        }
    }

    private var labels: some View {
        // App name off: the window title leads alone, and an app without a title shows only its state.
        let primary = windowTitle ?? (appearance.showAppName ? appName : nil)
        let fallback = windowTitle != nil && appearance.showAppName ? appName : nil
        return VStack(spacing: 1) {
            if let primary {
                primaryText(primary)
            }

            if let secondary = stateLabel ?? fallback {
                Text(secondary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .italic(stateLabel != nil)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func primaryText(_ text: String) -> some View {
        let font = Font.callout.weight(.medium)
        switch appearance.titleOverflowStyle {
        case .marquee:
            MarqueeText(text: text, startDelay: 1)
                .font(font)
                .foregroundStyle(.primary)
        case .truncateTail:
            Text(text).font(font).lineLimit(1).truncationMode(.tail)
        case .truncateMiddle:
            Text(text).font(font).lineLimit(1).truncationMode(.middle)
        case .truncateHead:
            Text(text).font(font).lineLimit(1).truncationMode(.head)
        }
    }

    @ViewBuilder
    private var cardBackground: some View {
        let cornerRadius = appearance.radii.card

        if !appearance.hidePreviewCardBackground {
            BlurView(cornerRadius: cornerRadius, appearance: backgroundAppearance)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .borderedBackground(.primary.opacity(0.1), lineWidth: 1.75, cornerRadius: cornerRadius)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(highlightColor.opacity(appearance.selectionOpacity))
                    } else if isHovering {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(.primary.opacity(0.06))
                    }
                }
                .overlay {
                    if isActiveWindow {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .strokeBorder(Color.accentColor, lineWidth: 2.5)
                    }
                }
        }

        // Drawn outside the background branch so the selection stays visible when
        // hidePreviewCardBackground is on.
        if isSelected {
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(highlightColor, lineWidth: appearance.selectionBorderWidth)
        }
    }
}
