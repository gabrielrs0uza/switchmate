import Defaults
import SwiftUI
import UniformTypeIdentifiers

struct PreviewAppearanceSettings: Equatable {
    let trafficLightVisibility: TrafficLightButtonsVisibility
    let enabledTrafficLightButtons: Set<WindowAction>
    let useMonochromeTrafficLights: Bool
    let showAppHeader: Bool
    let showAppName: Bool
    let showWindowTitle: Bool
    let windowTitleVisibility: WindowTitleVisibility
    let controlPosition: WindowSwitcherControlPosition
    let useEmbeddedElements: Bool
    let disableDockStyleTrafficLights: Bool
    let disableDockStyleTitles: Bool
    let showMinimizedHiddenLabels: Bool
    let selectionOpacity: Double
    let unselectedContentOpacity: Double
    let hoverHighlightColor: Color?
    let allowDynamicImageSizing: Bool
    let hidePreviewCardBackground: Bool
    let showActiveWindowBorder: Bool
    let showAnimations: Bool
    let globalPaddingMultiplier: CGFloat
    let radii: CardRadius.Resolved
    let windowTitleFontSize: WindowTitleFontSize
    let switcherAppIconSize: CGFloat
    let switcherAppIconScale: CGFloat
    let selectionBorderWidth: CGFloat
    let trafficLightButtonScale: CGFloat
    let livePreviewQuality: LivePreviewQuality
    let livePreviewFrameRate: LivePreviewFrameRate
    let previewWidth: CGFloat
    let compactModeTitleFormat: CompactModeTitleFormat
    let compactModeItemSize: CompactModeItemSize
    let compactListWidth: CGFloat
    let compactModeHideTrafficLights: Bool
    let showWindowlessAppQuitButton: Bool
    let titleOverflowStyle: TitleOverflowStyle
    let spaceBadgeDisplayMode: SpaceBadgeDisplayMode

    /// App icon scale, kept to a size every layout can lay out.
    var appIconScale: CGFloat {
        min(max(switcherAppIconScale, 0.5), 2)
    }

    /// The Thumbnails header icon: the exact size from Advanced, or the automatic size scaled.
    /// It doesn't depend on the subtitle, so hiding the subtitle doesn't shrink the icon.
    var headerAppIconSize: CGFloat {
        if switcherAppIconSize > 0 {
            return min(max(switcherAppIconSize, 16), 64)
        }
        return 35 * appIconScale
    }

    /// The Compact List icon, never taller than its row.
    var compactAppIconSize: CGFloat {
        min(compactModeItemSize.iconSize * appIconScale, compactModeItemSize.rowHeight - 4)
    }

    var isDiagonalPosition: Bool {
        switch controlPosition {
        case .diagonalTopLeftBottomRight, .diagonalTopRightBottomLeft,
             .diagonalBottomLeftTopRight, .diagonalBottomRightTopLeft:
            true
        default:
            false
        }
    }

    static let observedKeys: [Defaults._AnyKey] = [
        .switcherTrafficLightButtonsVisibility, .switcherEnabledTrafficLightButtons, .switcherUseMonochromeTrafficLights,
        .switcherShowAppHeader, .switcherShowAppName, .switcherShowWindowTitle, .switcherWindowTitleVisibility,
        .windowSwitcherControlPosition, .switcherUseEmbeddedDockPreviewElements,
        .switcherDisableDockStyleTrafficLights, .disableDockStyleTitles,
        .windowSwitcherLivePreviewQuality, .windowSwitcherLivePreviewFrameRate,
        .showMinimizedHiddenLabels, .selectionOpacity, .unselectedContentOpacity, .hoverHighlightColor,
        .allowDynamicImageSizing, .hidePreviewCardBackground,
        .showActiveWindowBorder, .showAnimations, .globalPaddingMultiplier, .uniformCardRadius, .previewCornerRadius,
        .windowTitleFontSize, .switcherAppIconSize, .switcherAppIconScale, .selectionBorderWidth, .trafficLightButtonScale,
        .previewWidth, .compactModeTitleFormat, .compactModeItemSize, .compactListWidth, .compactModeHideTrafficLights,
        .showWindowlessAppQuitButton, .titleOverflowStyle, .spaceBadgeDisplayMode, .showSpaceNumber,
    ]

    static func resolve() -> PreviewAppearanceSettings {
        PreviewAppearanceSettings(
            trafficLightVisibility: Defaults[.switcherTrafficLightButtonsVisibility],
            enabledTrafficLightButtons: Defaults[.switcherEnabledTrafficLightButtons],
            useMonochromeTrafficLights: Defaults[.switcherUseMonochromeTrafficLights],
            showAppHeader: Defaults[.switcherShowAppHeader],
            showAppName: Defaults[.switcherShowAppName],
            showWindowTitle: Defaults[.switcherShowWindowTitle],
            windowTitleVisibility: Defaults[.switcherWindowTitleVisibility],
            controlPosition: Defaults[.windowSwitcherControlPosition],
            useEmbeddedElements: Defaults[.switcherUseEmbeddedDockPreviewElements],
            disableDockStyleTrafficLights: Defaults[.switcherDisableDockStyleTrafficLights],
            disableDockStyleTitles: Defaults[.disableDockStyleTitles],
            showMinimizedHiddenLabels: Defaults[.showMinimizedHiddenLabels],
            selectionOpacity: Defaults[.selectionOpacity],
            unselectedContentOpacity: Defaults[.unselectedContentOpacity],
            hoverHighlightColor: Defaults[.hoverHighlightColor],
            allowDynamicImageSizing: Defaults[.allowDynamicImageSizing],
            hidePreviewCardBackground: Defaults[.hidePreviewCardBackground],
            showActiveWindowBorder: Defaults[.showActiveWindowBorder],
            showAnimations: animationsEnabled,
            globalPaddingMultiplier: Defaults[.globalPaddingMultiplier],
            radii: .current(),
            windowTitleFontSize: Defaults[.windowTitleFontSize],
            switcherAppIconSize: Defaults[.switcherAppIconSize],
            switcherAppIconScale: Defaults[.switcherAppIconScale],
            selectionBorderWidth: Defaults[.selectionBorderWidth],
            trafficLightButtonScale: Defaults[.trafficLightButtonScale],
            livePreviewQuality: Defaults[.windowSwitcherLivePreviewQuality],
            livePreviewFrameRate: Defaults[.windowSwitcherLivePreviewFrameRate],
            previewWidth: Defaults[.previewWidth],
            compactModeTitleFormat: Defaults[.compactModeTitleFormat],
            compactModeItemSize: Defaults[.compactModeItemSize],
            compactListWidth: min(max(Defaults[.compactListWidth], 240), 800),
            compactModeHideTrafficLights: Defaults[.compactModeHideTrafficLights],
            showWindowlessAppQuitButton: Defaults[.showWindowlessAppQuitButton],
            titleOverflowStyle: Defaults[.titleOverflowStyle],
            spaceBadgeDisplayMode: SpaceBadgeDisplayMode.current()
        )
    }
}

struct WindowTitlePresentation: Equatable {
    let isVisible: Bool
    let reservesSpace: Bool

    static func resolve(
        title: String?,
        showWindowTitle: Bool,
        visibility: WindowTitleVisibility,
        isHighlighted: Bool
    ) -> Self {
        let hasTitle = showWindowTitle && title != nil
        let isVisible = hasTitle && (visibility == .alwaysVisible || isHighlighted)
        let reservesSpace = hasTitle
        return Self(isVisible: isVisible, reservesSpace: reservesSpace)
    }
}

struct WindowPreview: View, Equatable {
    let windowInfo: WindowInfo
    let onTap: (() -> Void)?
    let index: Int
    let uniformCardRadius: Bool
    let handleWindowAction: (WindowAction) -> Void
    var isSelected: Bool
    let dimensions: WindowPreviewHoverContainer.WindowDimensions
    let mockPreviewActive: Bool
    let onHoverIndexChange: ((Int?, CGPoint?) -> Void)?
    let onDragHoverIndexChange: ((Int?) -> Void)?
    let useLivePreview: Bool
    var skeletonMode: Bool = false
    var appearance: PreviewAppearanceSettings
    let backgroundAppearance: BackgroundAppearance
    let focusedWindowID: CGWindowID?
    var spaceBadge: SpaceBadge? = nil

    @State private var isHovering = false
    @State private var isDraggingOver = false

    static func == (l: Self, r: Self) -> Bool {
        l.index == r.index && l.isSelected == r.isSelected && l.useLivePreview == r.useLivePreview
            && l.skeletonMode == r.skeletonMode && l.dimensions == r.dimensions
            && l.uniformCardRadius == r.uniformCardRadius
            && l.appearance == r.appearance && l.windowInfo.viewSnapshot == r.windowInfo.viewSnapshot
            && l.backgroundAppearance == r.backgroundAppearance
            && l.focusedWindowID == r.focusedWindowID
            && l.spaceBadge == r.spaceBadge
    }

    private var isActiveWindow: Bool {
        guard appearance.showActiveWindowBorder else { return false }
        guard windowInfo.app.isActive else { return false }
        return windowInfo.id == focusedWindowID
    }

    private var dynamicSwitcherCardWidth: CGFloat? {
        guard appearance.allowDynamicImageSizing, dimensions.size.width > 0 else {
            return nil
        }
        let chromeWidth = min(
            dimensions.maxDimensions.width,
            WindowPreviewHoverContainer.dynamicSwitcherMinimumCardWidth
        )
        return max(dimensions.size.width, chromeWidth)
    }

    private var switcherToolbarHorizontalPadding: CGFloat {
        CardRadius.switcherToolbarHorizontalPadding(uniformCardRadius: uniformCardRadius)
    }

    /// The header's width: the card's picture, less the header's own side padding.
    private var headerWidth: CGFloat? {
        let pictureWidth = dynamicSwitcherCardWidth
            ?? (appearance.allowDynamicImageSizing ? dimensions.size.width : max(dimensions.size.width, 50))
        guard pictureWidth > 0 else { return nil }
        let capped = dimensions.maxDimensions.width > 0 ? min(pictureWidth, dimensions.maxDimensions.width) : pictureWidth
        return max(0, capped - switcherToolbarHorizontalPadding * 2)
    }

    private var hasWindowSwitcherControlContent: Bool {
        let canShowWindowControls = appearance.showMinimizedHiddenLabels ? (!windowInfo.isMinimized && !windowInfo.isHidden) : true

        if windowInfo.closeButton != nil,
           appearance.trafficLightVisibility != .never,
           canShowWindowControls
        {
            return true
        }

        return (windowInfo.isMinimized || windowInfo.isHidden) &&
            appearance.showMinimizedHiddenLabels &&
            appearance.trafficLightVisibility != .never
    }

    @ViewBuilder
    private func titleLabel(_ text: String, scrolls: Bool = true) -> some View {
        switch appearance.titleOverflowStyle {
        case .marquee:
            MarqueeText(text: text, startDelay: 1, enableScrolling: scrolls)
        case .truncateTail:
            MarqueeText(text: text, truncationMode: .tail, enableScrolling: false)
        case .truncateMiddle:
            MarqueeText(text: text, truncationMode: .middle, enableScrolling: false)
        case .truncateHead:
            MarqueeText(text: text, truncationMode: .head, enableScrolling: false)
        }
    }

    @ViewBuilder
    private func windowContent(isMinimized: Bool, isHidden: Bool, isSelected: Bool) -> some View {
        let inactive = (isMinimized || isHidden) && appearance.showMinimizedHiddenLabels
        let quality = appearance.livePreviewQuality
        let frameRate = appearance.livePreviewFrameRate

        Group {
            if skeletonMode {
                Color.clear
            } else if useLivePreview {
                LivePreviewImage(windowID: windowInfo.id, fallbackImage: windowInfo.image, quality: quality, frameRate: frameRate)
            } else if let cgImage = windowInfo.image {
                Image(decorative: cgImage, scale: 1.0)
                    .resizable()
                    .scaledToFit()
            }
        }
        .markHidden(isHidden: inactive || !isSelected)
        .overlay {
            if inactive, appearance.showMinimizedHiddenLabels {
                Image(systemName: "eye.slash")
                    .font(.largeTitle)
                    .foregroundColor(.primary)
                    .shadow(radius: 2)
                    .transition(.opacity)
            }
        }
        .animation(appearance.showAnimations ? .easeInOut(duration: 0.15) : nil, value: inactive)
        .clipShape(RoundedRectangle(cornerRadius: appearance.radii.image, style: .continuous))
        .opacity(isSelected ? 1.0 : appearance.unselectedContentOpacity)
        .overlay(alignment: spaceBadgeAlignment) {
            if let spaceBadge, !skeletonMode {
                SpaceNumberBadge(
                    badge: spaceBadge,
                    font: appearance.windowTitleFontSize.font,
                    backgroundAppearance: backgroundAppearance
                )
                .padding(8)
            }
        }
        .dynamicWindowFrame(
            allowDynamicSizing: appearance.allowDynamicImageSizing,
            dimensions: dimensions
        )
    }

    private var spaceBadgeAlignment: Alignment {
        switch appearance.controlPosition {
        case .topLeading, .topTrailing:
            .bottomTrailing
        case .diagonalTopRightBottomLeft, .diagonalBottomLeftTopRight,
             .parallelTopRightBottomRight, .parallelBottomRightTopRight:
            .topLeading
        default:
            .topTrailing
        }
    }

    @ViewBuilder
    private func embeddedWindowSwitcherControls(_ selected: Bool) -> some View {
        VStack(spacing: 0) {
            if appearance.controlPosition.showsOnTop {
                let config = appearance.controlPosition.topConfiguration
                let shouldShowTopToolbar = (config.showControls && hasWindowSwitcherControlContent) || (config.showTitle && appearance.showAppHeader)
                if shouldShowTopToolbar {
                    windowSwitcherContent(
                        selected,
                        isLeadingControls: config.isLeadingControls,
                        showTitleContent: config.showTitle,
                        showControlsContent: config.showControls
                    )
                    .padding(8)
                }
            }

            Spacer()

            if appearance.controlPosition.showsOnBottom {
                let config = appearance.controlPosition.bottomConfiguration
                let shouldShowBottomToolbar = (config.showControls && hasWindowSwitcherControlContent) || (config.showTitle && appearance.showAppHeader)
                if shouldShowBottomToolbar {
                    windowSwitcherContent(
                        selected,
                        isLeadingControls: config.isLeadingControls,
                        showTitleContent: config.showTitle,
                        showControlsContent: config.showControls
                    )
                    .padding(8)
                }
            }
        }
    }

    private func windowSwitcherContent(_ selected: Bool, isLeadingControls: Bool, showTitleContent: Bool = true, showControlsContent: Bool = true) -> some View {
        let shouldShowAppHeader = appearance.showAppHeader && showTitleContent
        let shouldShowControls = showControlsContent && hasWindowSwitcherControlContent
        let windowTitle = windowInfo.windowName.flatMap { title in
            title.isEmpty || title == windowInfo.app.localizedName ? nil : title
        }
        // A title shown only on hover or selection keeps its line (and the larger icon) while
        // hidden, so hovering a card never changes the header's size.
        let titlePresentation = WindowTitlePresentation.resolve(
            title: windowTitle,
            showWindowTitle: appearance.showWindowTitle,
            visibility: appearance.windowTitleVisibility,
            isHighlighted: selected || isHovering
        )
        let appIconSize = appearance.headerAppIconSize

        // With App name off and no subtitle the header is just the icon; the icon keeps the
        // header's height, so the card lines up with its neighbors.
        let showsSubtitle = windowTitle != nil && titlePresentation.reservesSpace
        let titleAndSubtitleContent = Group {
            if appearance.showAppName || showsSubtitle {
                VStack(alignment: .leading, spacing: 0) {
                    if appearance.showAppName {
                        Text(windowInfo.app.localizedName ?? "Unknown")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }

                    if let windowTitle, showsSubtitle {
                        titleLabel(windowTitle, scrolls: titlePresentation.isVisible)
                            .font(appearance.windowTitleFontSize.font)
                            .foregroundStyle(.secondary)
                            .opacity(titlePresentation.isVisible ? 1 : 0)
                    }
                }
                .padding(.trailing, 8)
            }
        }

        let appIconContent = Group {
            if let appIcon = windowInfo.app.icon {
                Image(nsImage: appIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: appIconSize, height: appIconSize)
            }
        }

        let controlsContent = Group {
            if windowInfo.closeButton != nil && (appearance.showMinimizedHiddenLabels ? (!windowInfo.isMinimized && !windowInfo.isHidden) : true) {
                TrafficLightButtons(
                    displayMode: appearance.trafficLightVisibility,
                    hoveringOverParentWindow: selected || isHovering,
                    onWindowAction: handleWindowAction,
                    pillStyling: !appearance.disableDockStyleTrafficLights,
                    mockPreviewActive: mockPreviewActive,
                    enabledButtons: appearance.enabledTrafficLightButtons,
                    useMonochrome: appearance.useMonochromeTrafficLights,
                    buttonScale: appearance.trafficLightButtonScale,
                    backgroundAppearance: backgroundAppearance
                )
            } else if windowInfo.isMinimized || windowInfo.isHidden,
                      appearance.showMinimizedHiddenLabels,
                      appearance.trafficLightVisibility != .never
            {
                Text(windowInfo.isMinimized ? String(localized: "Minimized", comment: "Window state badge") : String(localized: "Hidden", comment: "Window state badge"))
                    .font(appearance.windowTitleFontSize.font)
                    .italic()
                    .foregroundStyle(.secondary)
                    .frame(height: 17)
                    .padding(4)
                    .if(!appearance.disableDockStyleTitles) { view in
                        view.materialPill(backgroundAppearance: backgroundAppearance)
                    }
            }
        }

        return Group {
            if shouldShowAppHeader || shouldShowControls {
                HStack(spacing: 4) {
                    if appearance.controlPosition.isCentered {
                        Spacer(minLength: 0)
                        if shouldShowAppHeader {
                            appIconContent
                            titleAndSubtitleContent
                        }
                        if shouldShowControls { controlsContent }
                        Spacer(minLength: 0)
                    } else if isLeadingControls {
                        if shouldShowControls { controlsContent }
                        Spacer(minLength: 8)
                        if shouldShowAppHeader {
                            appIconContent
                            titleAndSubtitleContent
                        }
                    } else {
                        if shouldShowAppHeader {
                            appIconContent
                            titleAndSubtitleContent
                        }
                        Spacer(minLength: 8)
                        if shouldShowControls { controlsContent }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var previewCoreContent: some View {
        let switcherCardWidth = dynamicSwitcherCardWidth

        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                if !appearance.useEmbeddedElements,
                   appearance.controlPosition.showsOnTop
                {
                    let config = appearance.controlPosition.topConfiguration
                    let shouldShowTopToolbar = (config.showControls && hasWindowSwitcherControlContent) || (config.showTitle && appearance.showAppHeader)
                    if shouldShowTopToolbar {
                        CardHeaderWidth(width: headerWidth) {
                            windowSwitcherContent(isSelected, isLeadingControls: config.isLeadingControls, showTitleContent: config.showTitle, showControlsContent: config.showControls)
                        }
                        .padding(.horizontal, switcherToolbarHorizontalPadding)
                        .padding(.bottom, 4)
                    }
                }

                windowContent(
                    isMinimized: windowInfo.isMinimized,
                    isHidden: windowInfo.isHidden,
                    isSelected: isSelected
                )
                .if(switcherCardWidth != nil) { view in
                    view.frame(width: switcherCardWidth, alignment: .center)
                }

                if !appearance.useEmbeddedElements,
                   appearance.controlPosition.showsOnBottom
                {
                    let config = appearance.controlPosition.bottomConfiguration
                    let shouldShowBottomToolbar = (config.showControls && hasWindowSwitcherControlContent) || (config.showTitle && appearance.showAppHeader)
                    if shouldShowBottomToolbar {
                        CardHeaderWidth(width: headerWidth) {
                            windowSwitcherContent(isSelected, isLeadingControls: config.isLeadingControls, showTitleContent: config.showTitle, showControlsContent: config.showControls)
                        }
                        .padding(.horizontal, switcherToolbarHorizontalPadding)
                        .padding(.top, 4)
                    }
                }
            }
            .if(switcherCardWidth != nil) { view in
                view.frame(width: switcherCardWidth, alignment: .center)
            }
            .if(switcherCardWidth == nil) { view in
                view.frame(maxWidth: dimensions.maxDimensions.width > 0 ? dimensions.maxDimensions.width : nil)
            }
            .background {
                let cornerRadius = appearance.radii.card

                if !appearance.hidePreviewCardBackground {
                    BlurView(cornerRadius: cornerRadius, appearance: backgroundAppearance)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                        .borderedBackground(.primary.opacity(0.1), lineWidth: 1.75, cornerRadius: cornerRadius)
                        .padding(-CardRadius.innerPadding)
                        .overlay {
                            if isSelected {
                                let highlightColor = appearance.hoverHighlightColor ?? Color(nsColor: .controlAccentColor)
                                RoundedRectangle(cornerRadius: cornerRadius)
                                    .fill(highlightColor.opacity(appearance.selectionOpacity))
                                    .padding(-CardRadius.innerPadding)
                            }
                        }
                        .overlay {
                            if isActiveWindow {
                                RoundedRectangle(cornerRadius: cornerRadius)
                                    .strokeBorder(Color.accentColor, lineWidth: 2.5)
                                    .padding(-CardRadius.innerPadding)
                            }
                        }
                }

                // Selection border drawn outside the card-background branch so the
                // selected item stays visible when hidePreviewCardBackground is on.
                if isSelected {
                    let highlightColor = appearance.hoverHighlightColor ?? Color(nsColor: .controlAccentColor)
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(highlightColor, lineWidth: appearance.selectionBorderWidth)
                        .padding(-CardRadius.innerPadding)
                }
            }
        }
        .overlay {
            if appearance.useEmbeddedElements {
                embeddedWindowSwitcherControls(isSelected)
            }
        }
        .onDrop(of: [UTType.item], isTargeted: $isDraggingOver) { _ in
            if !isDraggingOver { return false }
            handleWindowTap()
            return true
        }
        .onChange(of: isDraggingOver) { isOver in
            if isOver { onDragHoverIndexChange?(index) }
        }
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            if isDraggingOver { return }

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
    }

    var body: some View {
        previewCoreContent
            .windowPreviewInteractions(
                windowInfo: windowInfo,
                handleWindowAction: handleWindowAction,
                onTap: onTap
            )
            .fixedSize()
            .opacity(skeletonMode ? 0 : 1)
            .allowsHitTesting(!skeletonMode && !mockPreviewActive)
    }

    private func handleWindowTap() {
        if windowInfo.isMinimized {
            handleWindowAction(.minimize)
        } else if windowInfo.isHidden {
            handleWindowAction(.hide)
        } else {
            onTap?()
            windowInfo.bringToFront()
        }
    }
}

/// Lays a card's header out exactly as wide as the card's picture, so its parts sit in the
/// card's corners (window buttons on one side, icon and title on the other) and the title gets
/// all the room between them. The header's natural width changes with hover, and a header wider
/// than the card overflowed it: the card's width clamp centered the overflow, which pushed the
/// picture out past the card's edge. The header only grows past the picture when its fixed
/// parts (buttons, icon) cannot fit at all.
struct CardHeaderWidth: Layout {
    let width: CGFloat?

    /// The header's width for its natural and minimum widths.
    static func width(ideal: CGFloat, minimum: CGFloat, target: CGFloat?, proposed: CGFloat?) -> CGFloat {
        if let target, target > 0 { return max(target, minimum) }
        if let proposed, proposed.isFinite { return min(ideal, max(proposed, minimum)) }
        return ideal
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let header = subviews.first else { return .zero }
        let ideal = header.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height)).width
        let minimum = header.sizeThatFits(ProposedViewSize(width: 0, height: proposal.height)).width
        let width = Self.width(ideal: ideal, minimum: minimum, target: self.width, proposed: proposal.width)
        let height = header.sizeThatFits(ProposedViewSize(width: width, height: proposal.height)).height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
