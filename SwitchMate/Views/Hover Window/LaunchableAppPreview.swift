import SwiftUI

/// A search result for an installed app that isn't open. It wears the same card chrome as the
/// window entries of the active layout, without window controls, and a small "Open" badge says
/// that choosing it launches the app.
struct LaunchableAppPreview: View, Equatable {
    enum Style: Equatable {
        case thumbnail(WindowPreviewHoverContainer.WindowDimensions)
        case listRow(width: CGFloat)
        case appIcon
    }

    let app: IndexedApp
    let icon: NSImage
    let index: Int
    let style: Style
    var uniformCardRadius: Bool = true
    let isSelected: Bool
    let mockPreviewActive: Bool
    let onLaunch: () -> Void
    let onHoverIndexChange: ((Int?, CGPoint?) -> Void)?
    var appearance: PreviewAppearanceSettings
    let backgroundAppearance: BackgroundAppearance

    @State private var isHovering = false

    static func == (l: Self, r: Self) -> Bool {
        l.app == r.app && l.index == r.index && l.style == r.style && l.uniformCardRadius == r.uniformCardRadius
            && l.isSelected == r.isSelected && l.mockPreviewActive == r.mockPreviewActive
            && l.appearance == r.appearance && l.backgroundAppearance == r.backgroundAppearance
    }

    private var highlightColor: Color {
        appearance.hoverHighlightColor ?? Color(nsColor: .controlAccentColor)
    }

    var body: some View {
        content
            .opacity(isSelected ? 1.0 : appearance.unselectedContentOpacity)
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
            .onTapGesture(perform: onLaunch)
            .allowsHitTesting(!mockPreviewActive)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(app.name))
            .accessibilityHint(Text(Self.openAppLabel))
            .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var content: some View {
        switch style {
        case let .thumbnail(dimensions):
            thumbnailCard(dimensions: dimensions)
        case let .listRow(width):
            listRow(width: width)
        case .appIcon:
            appIconCard
        }
    }

    // MARK: - Thumbnails

    private func thumbnailCard(dimensions: WindowPreviewHoverContainer.WindowDimensions) -> some View {
        let horizontalPadding = CardRadius.switcherToolbarHorizontalPadding(uniformCardRadius: uniformCardRadius)
        let showsOnTop = appearance.controlPosition.showsOnTop || !appearance.controlPosition.showsOnBottom
        let headerWidth = max(0, max(dimensions.size.width, 50) - horizontalPadding * 2)

        let header = CardHeaderWidth(width: headerWidth) {
            HStack(spacing: 6) {
                Text(app.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                OpenAppBadge(compact: false)
            }
            .frame(minHeight: appearance.headerAppIconSize)
        }
        .padding(.horizontal, horizontalPadding)

        return VStack(alignment: .leading, spacing: 0) {
            if showsOnTop {
                header.padding(.bottom, 4)
            }

            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: appearance.radii.image, style: .continuous))
                .dynamicWindowFrame(allowDynamicSizing: false, dimensions: dimensions)

            if !showsOnTop {
                header.padding(.top, 4)
            }
        }
        .frame(maxWidth: dimensions.maxDimensions.width > 0 ? dimensions.maxDimensions.width : nil)
        .background { cardBackground(inset: -CardRadius.innerPadding) }
        .fixedSize()
    }

    // MARK: - Compact list

    private func listRow(width: CGFloat) -> some View {
        let size = appearance.compactModeItemSize
        return HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
                .frame(width: appearance.compactAppIconSize, height: appearance.compactAppIconSize)

            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(size.primaryFont)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(Self.notOpenLabel)
                    .font(size.secondaryFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            OpenAppBadge(compact: false)
        }
        .padding(.vertical, 8)
        .frame(width: width, height: size.rowHeight, alignment: .leading)
        .clipped()
        .background { cardBackground(horizontalInset: -CardRadius.innerPadding) }
        .padding(.horizontal, CardRadius.innerPadding)
    }

    // MARK: - App icons

    private var appIconCard: some View {
        let showsLabels = WindowSwitcherLayout.appIconCardShowsLabels(
            showAppName: appearance.showAppName,
            showWindowTitle: appearance.showWindowTitle
        )
        let size = WindowSwitcherLayout.appIconCardSize(iconScale: appearance.appIconScale, showsLabels: showsLabels)
        let iconSide = WindowSwitcherLayout.appIconSize(iconScale: appearance.appIconScale)

        return VStack(spacing: 6) {
            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
                .frame(width: iconSide, height: iconSide)
                .padding(.top, 28)

            if showsLabels {
                VStack(spacing: 1) {
                    Text(app.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(Self.openAppLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .frame(width: size.width, height: size.height, alignment: .top)
        .overlay(alignment: .topTrailing) {
            OpenAppBadge(compact: true)
                .padding(.top, 7)
                .padding(.trailing, 7)
        }
        .background { cardBackground(inset: 0) }
    }

    // MARK: - Chrome

    @ViewBuilder
    private func cardBackground(inset: CGFloat = 0, horizontalInset: CGFloat? = nil) -> some View {
        let cornerRadius = appearance.radii.card
        let horizontal = horizontalInset ?? inset
        let vertical = horizontalInset == nil ? inset : 0

        if !appearance.hidePreviewCardBackground {
            BlurView(cornerRadius: cornerRadius, appearance: backgroundAppearance)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .borderedBackground(.primary.opacity(0.1), lineWidth: 1.75, cornerRadius: cornerRadius)
                .padding(.horizontal, horizontal)
                .padding(.vertical, vertical)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(highlightColor.opacity(appearance.selectionOpacity))
                            .padding(.horizontal, horizontal)
                            .padding(.vertical, vertical)
                    } else if isHovering {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(.primary.opacity(0.06))
                            .padding(.horizontal, horizontal)
                            .padding(.vertical, vertical)
                    }
                }
        }

        // Outside the background branch so the selection shows with card backgrounds hidden.
        if isSelected {
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(highlightColor, lineWidth: appearance.selectionBorderWidth)
                .padding(.horizontal, horizontal)
                .padding(.vertical, vertical)
        }
    }

    static var openAppLabel: String {
        String(localized: "Open App", comment: "Caption on a switcher search result that launches an installed app")
    }

    static var notOpenLabel: String {
        String(localized: "Not running", comment: "Subtitle of a switcher list row for an installed app that is not open")
    }
}

/// The small "Open ↗" capsule that marks a search result as an app to launch.
private struct OpenAppBadge: View {
    /// Icon only, for the tight corner of an App Icons card.
    let compact: Bool

    var body: some View {
        HStack(spacing: 3) {
            if !compact {
                Text(String(localized: "Open", comment: "Badge on a switcher search result that launches an installed app"))
            }
            Image(systemName: "arrow.up.forward")
                .imageScale(.small)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, compact ? 5 : 7)
        .padding(.vertical, 3)
        .background(Capsule(style: .continuous).fill(.primary.opacity(0.08)))
        .overlay(Capsule(style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        .fixedSize()
        .accessibilityHidden(true)
    }
}
