import Defaults
import SwiftUI

struct WindowlessAppPreview: View, Equatable {
    let windowInfo: WindowInfo
    let index: Int
    let uniformCardRadius: Bool
    let isSelected: Bool
    let dimensions: WindowPreviewHoverContainer.WindowDimensions?
    let onTap: (() -> Void)?
    let onHoverIndexChange: ((Int?, CGPoint?) -> Void)?
    let handleWindowAction: (WindowAction) -> Void
    var appearance: PreviewAppearanceSettings
    let backgroundAppearance: BackgroundAppearance

    @Default(.middleClickAction) private var middleClickAction

    @State private var isHovering = false

    static func == (l: Self, r: Self) -> Bool {
        l.index == r.index && l.isSelected == r.isSelected
            && l.uniformCardRadius == r.uniformCardRadius
            && l.dimensions == r.dimensions
            && l.appearance == r.appearance
            && l.windowInfo.viewSnapshot == r.windowInfo.viewSnapshot
            && l.backgroundAppearance == r.backgroundAppearance
    }

    private var appName: String {
        windowInfo.app.localizedName ?? "Unknown"
    }

    private var switcherToolbarHorizontalPadding: CGFloat {
        CardRadius.switcherToolbarHorizontalPadding(uniformCardRadius: uniformCardRadius)
    }

    private var shouldShowQuitButton: Bool {
        appearance.showWindowlessAppQuitButton &&
            appearance.trafficLightVisibility != .never
    }

    private func toolbarContent(isLeadingControls: Bool, showTitleContent: Bool, showControlsContent: Bool) -> some View {
        // "No Open Windows" follows the Subtitle setting and, like a window title, keeps its
        // line while hidden on hover so the header doesn't change size.
        let subtitle = WindowTitlePresentation.resolve(
            title: "",
            showWindowTitle: appearance.showWindowTitle,
            visibility: appearance.windowTitleVisibility,
            isHighlighted: isSelected || isHovering
        )
        let shouldShowTitle = appearance.showAppHeader && showTitleContent
        let shouldShowControls = shouldShowQuitButton && showControlsContent

        return HStack(spacing: 4) {
            if appearance.controlPosition.isCentered {
                Spacer(minLength: 0)
                if shouldShowTitle {
                    titleContent(subtitle: subtitle)
                }
                if shouldShowControls { quitButton(alignment: .center) }
                Spacer(minLength: 0)
            } else if isLeadingControls {
                if shouldShowControls { quitButton(alignment: .leading) }
                Spacer(minLength: 8)
                if shouldShowTitle {
                    titleContent(subtitle: subtitle)
                }
            } else {
                if shouldShowTitle {
                    titleContent(subtitle: subtitle)
                }
                Spacer(minLength: 0)
                if shouldShowControls { quitButton(alignment: .trailing) }
            }
        }
        // The card body already shows the app's icon large, so the header leaves out its small
        // copy but keeps that icon's height, lining up with the window cards beside it.
        .frame(minHeight: appearance.headerAppIconSize)
    }

    private func quitButton(alignment: Alignment) -> some View {
        TrafficLightButtons(
            displayMode: appearance.trafficLightVisibility,
            hoveringOverParentWindow: isSelected || isHovering,
            onWindowAction: handleWindowAction,
            pillStyling: !appearance.disableDockStyleTrafficLights,
            mockPreviewActive: false,
            enabledButtons: [.quit],
            useMonochrome: appearance.useMonochromeTrafficLights,
            buttonScale: appearance.trafficLightButtonScale,
            backgroundAppearance: backgroundAppearance
        )
        .frame(minWidth: 34, minHeight: 34, alignment: alignment)
        .contentShape(Rectangle())
    }

    /// With App name off and the subtitle hidden there's no text: the big icon in the card body
    /// says it all, and the header's minimum height still lines the card up with its neighbors.
    @ViewBuilder
    private func titleContent(subtitle: WindowTitlePresentation) -> some View {
        if appearance.showAppName || subtitle.reservesSpace {
            VStack(alignment: .leading, spacing: 0) {
                if appearance.showAppName {
                    Text(appName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                if subtitle.reservesSpace {
                    Text(String(localized: "No Open Windows", comment: "Label for running apps without any open windows in the window switcher"))
                        .font(appearance.windowTitleFontSize.font)
                        .foregroundStyle(.secondary)
                        .italic()
                        .lineLimit(1)
                        .opacity(subtitle.isVisible ? 1 : 0)
                }
            }
            .padding(.trailing, 8)
        }
    }

    /// The header's width: the icon area, less the header's own side padding.
    private var headerWidth: CGFloat? {
        guard let dimensions else { return nil }
        var width = max(dimensions.size.width, 50)
        if dimensions.maxDimensions.width > 0 { width = min(width, dimensions.maxDimensions.width) }
        return max(0, width - switcherToolbarHorizontalPadding * 2)
    }

    /// App name and subtitle both off: the header would be an empty strip above the icon.
    private var hasHeaderText: Bool {
        appearance.showAppHeader && (appearance.showAppName || appearance.showWindowTitle)
    }

    private var iconDimensions: WindowPreviewHoverContainer.WindowDimensions {
        dimensions ?? WindowPreviewHoverContainer.WindowDimensions(size: .zero, maxDimensions: .zero)
    }

    var body: some View {
        cardContent
        .frame(maxWidth: (dimensions?.maxDimensions.width ?? 0) > 0 ? dimensions!.maxDimensions.width : nil)
        .background {
            let cornerRadius = appearance.radii.card

            if !appearance.hidePreviewCardBackground {
                BlurView(cornerRadius: cornerRadius, appearance: backgroundAppearance)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                    .borderedBackground(.primary.opacity(0.1), lineWidth: 1.75, cornerRadius: cornerRadius)
                    .padding(-CardRadius.innerPadding)
                    .overlay {
                        if isSelected || isHovering {
                            let highlightColor = appearance.hoverHighlightColor ?? Color(nsColor: .controlAccentColor)
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .fill(highlightColor.opacity(appearance.selectionOpacity))
                                .padding(-CardRadius.innerPadding)
                        }
                    }
            }
        }
        .contentShape(Rectangle())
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
        .onTapGesture {
            if NSEvent.modifierFlags.contains(.shift) {
                WindowUtil.activateAndOpenNewWindow(app: windowInfo.app)
                onTap?()
                return
            }

            WindowUtil.selectWindowlessApp(windowInfo.app)
            onTap?()
        }
        .onMiddleClick {
            if middleClickAction != .none {
                handleWindowAction(middleClickAction)
            }
        }
        .contextMenu {
            WindowActionsMenuContent(windowInfo: windowInfo, handleWindowAction: handleWindowAction)
        }
        .fixedSize()
    }

    @ViewBuilder
    private var cardContent: some View {
        if hasHeaderText {
            headerLayout
        } else {
            centeredIconLayout
        }
    }

    private var headerLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            if appearance.controlPosition.showsOnTop {
                let config = appearance.controlPosition.topConfiguration
                if (appearance.showAppHeader && config.showTitle) || (shouldShowQuitButton && config.showControls) {
                    CardHeaderWidth(width: headerWidth) {
                        toolbarContent(
                            isLeadingControls: config.isLeadingControls,
                            showTitleContent: config.showTitle,
                            showControlsContent: config.showControls
                        )
                    }
                    .padding(.horizontal, switcherToolbarHorizontalPadding)
                    .padding(.bottom, 4)
                }
            }

            iconContent
                .clipShape(RoundedRectangle(cornerRadius: appearance.radii.image, style: .continuous))
                .dynamicWindowFrame(
                    allowDynamicSizing: false,
                    dimensions: dimensions ?? WindowPreviewHoverContainer.WindowDimensions(size: .zero, maxDimensions: .zero)
                )
                .opacity(isSelected ? 1.0 : appearance.unselectedContentOpacity)

            if appearance.controlPosition.showsOnBottom {
                let config = appearance.controlPosition.bottomConfiguration
                if (appearance.showAppHeader && config.showTitle) || (shouldShowQuitButton && config.showControls) {
                    CardHeaderWidth(width: headerWidth) {
                        toolbarContent(
                            isLeadingControls: config.isLeadingControls,
                            showTitleContent: config.showTitle,
                            showControlsContent: config.showControls
                        )
                    }
                    .padding(.horizontal, switcherToolbarHorizontalPadding)
                    .padding(.top, 4)
                }
            }
        }
    }

    /// Keeps the card exactly as tall as with its header, so the row still lines up, but centers
    /// the icon in the whole card. The hover-only Quit button floats in the corner instead of
    /// claiming a strip of its own.
    private var centeredIconLayout: some View {
        let top = appearance.controlPosition.topConfiguration
        let bottom = appearance.controlPosition.bottomConfiguration
        return VStack(alignment: .leading, spacing: 0) {
            if appearance.controlPosition.showsOnTop,
               (appearance.showAppHeader && top.showTitle) || (shouldShowQuitButton && top.showControls)
            {
                reservedHeaderSpace(isLeadingControls: top.isLeadingControls, showTitle: top.showTitle, showControls: top.showControls)
                    .padding(.bottom, 4)
            }

            Color.clear
                .dynamicWindowFrame(allowDynamicSizing: false, dimensions: iconDimensions)

            if appearance.controlPosition.showsOnBottom,
               (appearance.showAppHeader && bottom.showTitle) || (shouldShowQuitButton && bottom.showControls)
            {
                reservedHeaderSpace(isLeadingControls: bottom.isLeadingControls, showTitle: bottom.showTitle, showControls: bottom.showControls)
                    .padding(.top, 4)
            }
        }
        .overlay {
            iconContent
                .opacity(isSelected ? 1.0 : appearance.unselectedContentOpacity)
        }
        .overlay(alignment: .topLeading) {
            if shouldShowQuitButton {
                quitButton(alignment: .leading)
                    .padding(.leading, switcherToolbarHorizontalPadding)
            }
        }
    }

    /// The header's footprint, drawn invisibly so the card keeps its height.
    private func reservedHeaderSpace(isLeadingControls: Bool, showTitle: Bool, showControls: Bool) -> some View {
        CardHeaderWidth(width: headerWidth) {
            toolbarContent(isLeadingControls: isLeadingControls, showTitleContent: showTitle, showControlsContent: showControls)
        }
        .padding(.horizontal, switcherToolbarHorizontalPadding)
        .hidden()
    }

    @ViewBuilder
    private var iconContent: some View {
        if let appIcon = windowInfo.app.icon {
            Image(nsImage: appIcon)
                .resizable()
                .scaledToFit()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Color.clear
        }
    }
}
