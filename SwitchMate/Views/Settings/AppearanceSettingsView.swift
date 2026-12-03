import Defaults
import SwiftUI

struct AppearanceSettingsView: View {
    @Default(.windowSwitcherLayout) var windowSwitcherLayout

    // Background
    @Default(.dockBackgroundStyle) var backgroundStyle
    @Default(.dockBackgroundMaterial) var material
    @Default(.dockLiquidGlassFlavor) var glassFlavor
    @Default(.dockGlassRefraction) var glassRefraction
    @Default(.dockGlassOpacity) var glassOpacity
    @Default(.dockGlassBlurRadius) var blurRadius
    @Default(.dockGlassSaturation) var saturation
    @Default(.dockGlassVariant) var glassVariant
    @Default(.dockBackgroundTintOpacity) var tintOpacity
    @Default(.dockBackgroundBorderOpacity) var borderOpacity
    @Default(.dockBackgroundBorderWidth) var borderWidth
    @Default(.useOpaquePreviewBackground) var useOpaquePreviewBackground
    @Default(.customBackgroundColor) var customBackgroundColor
    @Default(.dockPreviewBackgroundOpacity) var dockPreviewBackgroundOpacity
    @Default(.hideHoverContainerBackground) var hideHoverContainerBackground
    @Default(.hidePreviewCardBackground) var hidePreviewCardBackground
    @Default(.showPreviewShadow) var showPreviewShadow
    @Default(.previewShadowRadius) var previewShadowRadius
    @Default(.previewShadowOpacity) var previewShadowOpacity

    // Shape & color
    @Default(.uniformCardRadius) var uniformCardRadius
    @Default(.previewCornerRadius) var previewCornerRadius
    @Default(.hoverHighlightColor) var hoverHighlightColor
    @Default(.selectionOpacity) var selectionOpacity
    @Default(.unselectedContentOpacity) var unselectedContentOpacity
    @Default(.showActiveWindowBorder) var showActiveWindowBorder
    @Default(.selectionBorderWidth) var selectionBorderWidth

    // Size
    @Default(.previewWidth) var previewWidth
    @Default(.previewHeight) var previewHeight
    @Default(.lockAspectRatio) var lockAspectRatio
    @Default(.allowDynamicImageSizing) var allowDynamicImageSizing
    @Default(.compactModeItemSize) var compactModeItemSize
    @Default(.compactListWidth) var compactListWidth
    @Default(.globalPaddingMultiplier) var globalPaddingMultiplier
    @Default(.enableLivePreview) var enableLivePreview
    @Default(.enableLivePreviewForWindowSwitcher) var enableLivePreviewForWindowSwitcher
    @Default(.windowSwitcherLivePreviewQuality) var windowSwitcherLivePreviewQuality
    @Default(.windowSwitcherLivePreviewFrameRate) var windowSwitcherLivePreviewFrameRate
    @Default(.windowSwitcherLivePreviewScope) var windowSwitcherLivePreviewScope

    // Window details
    @Default(.switcherTrafficLightButtonsVisibility) var trafficLightVisibility
    @Default(.switcherEnabledTrafficLightButtons) var enabledTrafficLightButtons
    @Default(.switcherShowAppHeader) var switcherShowAppHeader
    @Default(.switcherShowAppName) var switcherShowAppName
    @Default(.switcherShowWindowTitle) var switcherShowWindowTitle
    @Default(.switcherWindowTitleVisibility) var switcherWindowTitleVisibility
    @Default(.compactModeTitleFormat) var compactModeTitleFormat
    @Default(.compactModeHideTrafficLights) var compactModeHideTrafficLights
    @Default(.switcherAppIconSize) var switcherAppIconSize
    @Default(.switcherAppIconScale) var switcherAppIconScale
    @Default(.trafficLightButtonScale) var trafficLightButtonScale
    @Default(.switcherUseMonochromeTrafficLights) var switcherUseMonochromeTrafficLights
    @Default(.switcherDisableDockStyleTrafficLights) var switcherDisableDockStyleTrafficLights
    @Default(.windowSwitcherControlPosition) var windowSwitcherControlPosition
    @Default(.switcherUseEmbeddedDockPreviewElements) var switcherUseEmbeddedDockPreviewElements

    // Titles & grid
    @Default(.titleOverflowStyle) var titleOverflowStyle
    @Default(.showMinimizedHiddenLabels) var showMinimizedHiddenLabels
    @Default(.showWindowlessAppQuitButton) var showWindowlessAppQuitButton
    @Default(.windowSwitcherScrollDirection) var windowSwitcherScrollDirection
    @Default(.switcherMaxRows) var switcherMaxRows
    @Default(.switcherIgnoreScreenLimit) var switcherIgnoreScreenLimit

    @Default(.appAppearanceMode) var appAppearanceMode

    @Environment(\.settingsScrollTarget) private var scrollTarget
    /// Layout-specific rows that a search result asked to show although the current layout hides them.
    @State private var revealedTargets: Set<String> = []
    @State private var lastDimmedUnselectedOpacity: CGFloat = Defaults.Keys.unselectedContentOpacity.defaultValue

    private let aspectRatio: CGFloat = 16.0 / 10.0

    var body: some View {
        SettingsFormView(pinnedHeaderInteractive: true) {
            backgroundSection
            highlightSection
            windowButtonsSection
            windowDetailsSection
            sizeSection
            themeSection

            SettingsAdvancedGroup(tab: .appearance) {
                advancedBackgroundSection
                advancedShapeSection
                advancedSizeSection
                advancedWindowDetailsSection
                advancedTitlesSection
                advancedGridSection
                advancedGradientSection
            }
        } pinnedHeader: {
            LivePreviewCard()
        }
        .onAppear { reveal(scrollTarget) }
        .onChange(of: scrollTarget) { reveal($0) }
    }

    // MARK: - Layout-aware visibility

    private static let layoutGatedTargets: Set<String> = [
        "appearance.thumbnailSize", "advanced.livePreview", "appearance.switcherShowAppHeader",
        "appearance.switcherShowAppName", "appearance.switcherWindowTitle", "appearance.compactItemSize", "appearance.compactListWidth", "appearance.compactTitleFormat",
        "appearance.hideTrafficLights",
    ]

    private func reveal(_ target: String?) {
        guard let target, Self.layoutGatedTargets.contains(target) else { return }
        revealedTargets.insert(target)
    }

    private func shows(_ target: String, for layouts: Set<WindowSwitcherLayout>) -> Bool {
        layouts.contains(windowSwitcherLayout) || revealedTargets.contains(target)
    }

    private var layoutFooter: LocalizedStringKey {
        switch windowSwitcherLayout {
        case .thumbnails: "Showing options for the Thumbnails layout."
        case .compactList: "Showing options for the Compact List layout."
        case .appIcons: "Showing options for the App Icons layout."
        }
    }

    // MARK: - Background

    private var backgroundAppearance: BackgroundAppearance {
        BackgroundAppearance(
            style: backgroundStyle,
            material: material,
            glassFlavor: glassFlavor,
            glassRefraction: glassRefraction,
            glassOpacity: glassOpacity,
            glassBlurRadius: blurRadius,
            glassSaturation: saturation,
            glassVariant: glassVariant,
            tintOpacity: tintOpacity,
            borderOpacity: borderOpacity,
            borderWidth: borderWidth,
            useOpaqueBackground: useOpaquePreviewBackground,
            customBackgroundColor: customBackgroundColor
        )
    }

    private var backgroundChoice: SwitcherBackgroundChoice {
        SwitcherBackgroundChoice.current(
            style: backgroundStyle,
            useOpaqueBackground: useOpaquePreviewBackground,
            customBackgroundColor: customBackgroundColor
        )
    }

    private var usesModernGlass: Bool {
        if #available(macOS 26.0, *) { return LiquidGlass.usesModernPipeline }
        return false
    }

    private var backgroundSection: some View {
        SettingsSection("Background") {
            BackgroundStyleSwatches(choice: SwitcherBackgroundChoice.binding(), appearance: backgroundAppearance)
                .settingsSearchTarget("appearance.backgroundStyle")

            switch backgroundChoice {
            case .liquidGlass:
                if #available(macOS 26.0, *), LiquidGlass.usesModernPipeline {
                    glassClarityRows
                } else {
                    legacyGlassClarityRows
                }
            case .frosted:
                Picker("Material", selection: $material) {
                    ForEach(DockBackgroundMaterial.allCases, id: \.self) { mat in
                        Text(mat.displayName).tag(mat)
                    }
                }
                .settingsSearchTarget("appearance.material")
            case .custom:
                ColorPicker("Background color", selection: Binding(
                    get: { customBackgroundColor ?? Color(nsColor: .windowBackgroundColor) },
                    set: { customBackgroundColor = $0 }
                ))
                .settingsSearchTarget("appearance.customBackgroundColor")
            case .clear, .solid:
                EmptyView()
            }
        }
    }

    @available(macOS 26.0, *)
    @ViewBuilder
    private var glassClarityRows: some View {
        let flavors = LiquidGlass.availableFlavors
        if flavors.count > 1 {
            clarityRow(value: glassFlavorIndex(in: flavors), range: 0 ... Double(flavors.count - 1), step: 1)
                .settingsSearchTarget("appearance.glassOpacity")
        }

        let adjustable = LiquidGlass.refractionAdjustable(for: glassFlavor)
        Toggle(isOn: $glassRefraction) {
            Text("Refraction")
        }
        .disabled(!adjustable)
        .settingsAnnotation(adjustable
            ? "Bends the background at the edges and adds a bright rim. Turn off for softer frosted glass that is easier to read over busy backgrounds."
            : "The clearest glass is all lens, so it always bends the edges. Move Clarity to the right to soften it.")
        .settingsSearchTarget("appearance.glassRefraction")
    }

    /// Clarity and Refraction for the Liquid Glass drawn before macOS 27: Clarity sets the tint
    /// under the glass and Refraction its bright rim.
    @ViewBuilder
    private var legacyGlassClarityRows: some View {
        clarityRow(value: $tintOpacity, range: 0 ... 0.6, step: 0.02)
            .settingsSearchTarget("appearance.glassOpacity")

        Toggle(isOn: $glassRefraction) {
            Text("Refraction")
        }
        .settingsAnnotation("Adds a bright rim around the glass. Turn off for a softer edge.")
        .settingsSearchTarget("appearance.glassRefraction")
    }

    private func clarityRow<V: BinaryFloatingPoint>(value: Binding<V>, range: ClosedRange<V>, step: V.Stride) -> some View where V.Stride: BinaryFloatingPoint {
        LabeledContent("Clarity") {
            HStack(spacing: 8) {
                Text("Clearer")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Slider(value: value, in: range, step: step)
                    .labelsHidden()
                    .frame(width: 180)
                Text("More opaque")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @available(macOS 26.0, *)
    private func glassFlavorIndex(in flavors: [DockLiquidGlassFlavor]) -> Binding<Double> {
        Binding(
            get: { Double(LiquidGlass.sliderIndex(for: glassFlavor)) },
            set: { newValue in
                let index = Int(newValue.rounded())
                guard flavors.indices.contains(index), flavors[index] != glassFlavor else { return }
                glassFlavor = flavors[index]
            }
        )
    }

    // MARK: - Highlight & shape

    private var highlightSection: some View {
        SettingsSection("Highlight & Shape") {
            LabeledContent {
                HStack(spacing: 8) {
                    if !uniformCardRadius {
                        Button {
                            uniformCardRadius = true
                        } label: {
                            Text("Off", comment: "Chip shown when rounded corners are turned off; click to turn them on")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.orange.opacity(0.2)))
                        }
                        .buttonStyle(.plain)
                        .help(String(localized: "Rounded corners are off. Click to turn them on."))
                    }
                    RoundedRectangle(cornerRadius: uniformCardRadius ? min(previewCornerRadius * 0.4, 9) : 0, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.6), lineWidth: 1.5)
                        .frame(width: 20, height: 20)
                    Slider(value: cornerRadiusBinding, in: 0 ... 40, step: 1)
                        .labelsHidden()
                        .frame(width: 160)
                    Text(verbatim: "\(Int(previewCornerRadius)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                    SettingsResetButton(isModified: abs(previewCornerRadius - Defaults.Keys.previewCornerRadius.defaultValue) > 0.5) {
                        previewCornerRadius = Defaults.Keys.previewCornerRadius.defaultValue
                        uniformCardRadius = true
                    }
                    .frame(width: 16)
                }
                .opacity(uniformCardRadius ? 1 : 0.55)
            } label: {
                Text("Corners")
            }
            .settingsSearchTarget("appearance.cornerRadius")

            LabeledContent("Highlight") {
                HighlightSwatchRow(color: $hoverHighlightColor)
            }
            .settingsSearchTarget("appearance.hoverHighlightColor")
            .settingsAnnotation("The color behind the selected window.")

            SettingsSliderRow(
                title: "Highlight strength",
                value: $selectionOpacity,
                range: 0 ... 1,
                defaultValue: Defaults.Keys.selectionOpacity.defaultValue,
                step: 0.05
            )
            .settingsSearchTarget("appearance.selectionOpacity")

            LabeledContent("Selection ring") {
                SettingsSegmentedChips(selection: selectionRingBinding, options: selectionRingOptions, compact: true)
            }
            .settingsSearchTarget("appearance.selectionBorderWidth")
            .settingsAnnotation("The outline around the selected window. With None, only the highlight color marks it.")

            Toggle(isOn: $showActiveWindowBorder) { Text("Active window border") }
                .settingsSearchTarget("appearance.activeBorder")
                .settingsAnnotation("Outlines the window you were using before the switcher opened, in the accent color.")

            Toggle(isOn: dimUnselectedWindowsBinding) { Text("Dim unselected windows") }
                .settingsSearchTarget("appearance.unselectedOpacity")
                .settingsAnnotation("Fades cards that aren't highlighted. Turn off to keep every window at full brightness.")

            if unselectedContentOpacity < 0.999 {
                SettingsSliderRow(
                    title: "Unselected opacity",
                    value: Binding(
                        get: { unselectedContentOpacity },
                        set: {
                            unselectedContentOpacity = $0
                            if $0 < 0.999 { lastDimmedUnselectedOpacity = $0 }
                        }
                    ),
                    range: 0.2 ... 0.95,
                    defaultValue: Defaults.Keys.unselectedContentOpacity.defaultValue,
                    step: 0.05,
                    valueText: { String(format: "%.0f%%", Double($0) * 100) }
                )
            }
        }
    }

    private var dimUnselectedWindowsBinding: Binding<Bool> {
        Binding(
            get: { unselectedContentOpacity < 0.999 },
            set: { shouldDim in
                if shouldDim {
                    let restored = lastDimmedUnselectedOpacity < 0.999
                        ? lastDimmedUnselectedOpacity
                        : Defaults.Keys.unselectedContentOpacity.defaultValue
                    unselectedContentOpacity = restored
                } else {
                    if unselectedContentOpacity < 0.999 {
                        lastDimmedUnselectedOpacity = unselectedContentOpacity
                    }
                    unselectedContentOpacity = 1.0
                }
            }
        )
    }

    private enum SelectionRing: Hashable {
        case none, thin, regular, bold, custom

        var width: CGFloat? {
            switch self {
            case .none: 0
            case .thin: 1.5
            case .regular: 2.5
            case .bold: 4
            case .custom: nil
            }
        }
    }

    private var currentSelectionRing: SelectionRing {
        for ring in [SelectionRing.none, .thin, .regular, .bold] {
            if let width = ring.width, abs(selectionBorderWidth - width) < 0.05 { return ring }
        }
        return .custom
    }

    private var selectionRingOptions: [SettingsChipOption<SelectionRing>] {
        var options = [
            SettingsChipOption(SelectionRing.none, String(localized: "None", comment: "Selection ring width")),
            SettingsChipOption(SelectionRing.thin, String(localized: "Thin", comment: "Selection ring width")),
            SettingsChipOption(SelectionRing.regular, String(localized: "Regular", comment: "Selection ring width")),
            SettingsChipOption(SelectionRing.bold, String(localized: "Bold", comment: "Selection ring width")),
        ]
        if currentSelectionRing == .custom {
            options.append(SettingsChipOption(.custom, String(format: "%.1f pt", Double(selectionBorderWidth))))
        }
        return options
    }

    private var selectionRingBinding: Binding<SelectionRing> {
        Binding(
            get: { currentSelectionRing },
            set: { ring in
                guard let width = ring.width else { return }
                selectionBorderWidth = width
            }
        )
    }

    /// Dragging to 0 turns rounding off, like "Rounded corners" in Advanced; dragging back up turns it on.
    private var cornerRadiusBinding: Binding<CGFloat> {
        Binding(
            get: { uniformCardRadius ? previewCornerRadius : 0 },
            set: { newValue in
                if newValue <= 0 {
                    uniformCardRadius = false
                } else {
                    if !uniformCardRadius { uniformCardRadius = true }
                    previewCornerRadius = newValue
                }
            }
        )
    }

    // MARK: - Size

    private var sizeSection: some View {
        SettingsSection("Size", footer: layoutFooter) {
            if shows("appearance.thumbnailSize", for: [.thumbnails]) {
                LabeledContent("Thumbnail size") {
                    SettingsSegmentedChips(selection: thumbnailSizeBinding, options: thumbnailSizeOptions)
                }
                .settingsSearchTarget("appearance.thumbnailSize")
            }

            if shows("appearance.compactItemSize", for: [.compactList]) {
                LabeledContent("Row size") {
                    SettingsSegmentedChips(
                        selection: $compactModeItemSize,
                        options: CompactModeItemSize.allCases.map { SettingsChipOption($0, Self.shortName(for: $0), help: $0.localizedName) },
                        compact: true
                    )
                }
                .settingsSearchTarget("appearance.compactItemSize")
            }

            if shows("appearance.compactListWidth", for: [.compactList]) {
                LabeledContent("Width") {
                    SettingsSegmentedChips(selection: compactListWidthBinding, options: compactListWidthOptions, compact: true)
                }
                .settingsSearchTarget("appearance.compactListWidth")
                .settingsAnnotation("How wide the list is. Wider rows fit longer window titles.")
            }

            LabeledContent("Density") {
                SettingsSegmentedChips(selection: densityBinding, options: densityOptions)
            }
            .settingsSearchTarget("appearance.density")
            .settingsAnnotation(verbatim: String(
                localized: "Spacing around and between cards. Saved for \(windowSwitcherLayout.localizedName) only; each layout keeps its own.",
                comment: "Density note; the placeholder is the layout name"
            ))

            if shows("advanced.livePreview", for: [.thumbnails]) {
                Toggle(isOn: $enableLivePreview) { Text("Live video thumbnails") }
                    .settingsSearchTarget("advanced.livePreview")
                    .onChange(of: enableLivePreview) { newValue in
                        if !newValue {
                            Task { await LiveCaptureManager.shared.stopAllStreams() }
                        }
                    }
                    .settingsAnnotation(
                        "Window previews show live video instead of static screenshots. Uses ScreenCaptureKit for real-time capture.",
                        more: "Higher quality and frame rate use more CPU/GPU resources. Use lower settings if you experience lag."
                    )
            }
        }
    }

    enum ThumbnailSize: Hashable {
        case small, medium, large, extraLarge, custom

        var width: CGFloat? {
            switch self {
            case .small: 240
            case .medium: 300
            case .large: 360
            case .extraLarge: 420
            case .custom: nil
            }
        }
    }

    private var currentThumbnailSize: ThumbnailSize {
        for size in [ThumbnailSize.small, .medium, .large, .extraLarge] {
            if let width = size.width, abs(previewWidth - width) <= 5 { return size }
        }
        return .custom
    }

    private var thumbnailSizeOptions: [SettingsChipOption<ThumbnailSize>] {
        var options = [
            SettingsChipOption(ThumbnailSize.small, String(localized: "S", comment: "Small thumbnail size"), help: "240 px"),
            SettingsChipOption(ThumbnailSize.medium, String(localized: "M", comment: "Medium thumbnail size"), help: "300 px"),
            SettingsChipOption(ThumbnailSize.large, String(localized: "L", comment: "Large thumbnail size"), help: "360 px"),
            SettingsChipOption(ThumbnailSize.extraLarge, String(localized: "XL", comment: "Extra large thumbnail size"), help: "420 px"),
        ]
        if currentThumbnailSize == .custom {
            options.append(SettingsChipOption(.custom, String(localized: "Custom", comment: "Thumbnail size set with the sliders in Advanced"),
                                              help: String(localized: "\(Int(previewWidth)) px, set in Advanced")))
        }
        return options
    }

    private var thumbnailSizeBinding: Binding<ThumbnailSize> {
        Binding(
            get: { currentThumbnailSize },
            set: { size in
                guard let width = size.width else { return }
                previewWidth = width
                if lockAspectRatio {
                    previewHeight = width / aspectRatio
                }
            }
        )
    }

    private enum Density: Hashable {
        case compact, comfortable, spacious, custom

        var multiplier: Double? {
            switch self {
            // Comfortable is the default spacing (globalPaddingMultiplier 0.7).
            case .compact: 0.5
            case .comfortable: 0.7
            case .spacious: 1.1
            case .custom: nil
            }
        }
    }

    private var currentDensity: Density {
        for density in [Density.compact, .comfortable, .spacious] {
            if let value = density.multiplier, abs(Double(globalPaddingMultiplier) - value) <= 0.05 { return density }
        }
        return .custom
    }

    private var densityOptions: [SettingsChipOption<Density>] {
        var options = [
            SettingsChipOption(Density.compact, String(localized: "Compact", comment: "Switcher density"), symbol: "rectangle.compress.vertical"),
            SettingsChipOption(Density.comfortable, String(localized: "Comfortable", comment: "Switcher density")),
            SettingsChipOption(Density.spacious, String(localized: "Spacious", comment: "Switcher density"), symbol: "rectangle.expand.vertical"),
        ]
        if currentDensity == .custom {
            options.append(SettingsChipOption(.custom, String(localized: "Custom", comment: "Spacing set with the slider in Advanced"),
                                              help: String(format: "%.1f×", Double(globalPaddingMultiplier))))
        }
        return options
    }

    private var densityBinding: Binding<Density> {
        Binding(
            get: { currentDensity },
            set: { density in
                guard let value = density.multiplier else { return }
                globalPaddingMultiplier = value
            }
        )
    }

    private static let listWidthSteps: [(width: CGFloat, title: String)] = [
        (300, String(localized: "S", comment: "Narrow list width")),
        (380, String(localized: "M", comment: "Medium list width")),
        (460, String(localized: "L", comment: "Wide list width")),
        (560, String(localized: "XL", comment: "Extra wide list width")),
    ]

    /// Width chips, with a Custom chip when the width was set elsewhere (CLI).
    private var compactListWidthOptions: [SettingsChipOption<CGFloat>] {
        var options = Self.listWidthSteps.map { SettingsChipOption($0.width, $0.title, help: "\(Int($0.width)) pt") }
        if !Self.listWidthSteps.contains(where: { abs($0.width - compactListWidth) < 1 }) {
            options.append(SettingsChipOption(compactListWidth, String(localized: "Custom", comment: "List width set outside these chips"),
                                              help: "\(Int(compactListWidth)) pt"))
        }
        return options
    }

    private var compactListWidthBinding: Binding<CGFloat> {
        Binding(
            get: { Self.listWidthSteps.first { abs($0.width - compactListWidth) < 1 }?.width ?? compactListWidth },
            set: { compactListWidth = $0 }
        )
    }

    private static func shortName(for size: CompactModeItemSize) -> String {
        switch size {
        case .xSmall: "XS"
        case .small: "S"
        case .medium: "M"
        case .large: "L"
        case .xLarge: "XL"
        case .xxLarge: "XXL"
        case .xxxLarge: "XXXL"
        }
    }

    // MARK: - Window buttons

    private var windowButtonsHidden: Bool {
        trafficLightVisibility == .never || (windowSwitcherLayout == .compactList && compactModeHideTrafficLights)
    }

    private var windowButtonsSection: some View {
        SettingsSection("Window Buttons", footer: layoutFooter) {
            LabeledContent("Buttons") {
                TrafficLightDotsPicker(enabledButtons: $enabledTrafficLightButtons) {
                    trafficLightVisibility = .never
                }
            }
            .settingsSearchTarget("appearance.switcherTrafficLightButtons")
            .settingsAnnotation("Click a button to show or hide it on each window.")
            .disabled(windowButtonsHidden && trafficLightVisibility != .never)

            LabeledContent("Show") {
                SettingsSegmentedChips(
                    selection: $trafficLightVisibility,
                    options: TrafficLightButtonsVisibility.chipOrder.map { SettingsChipOption($0, $0.shortName, help: $0.localizedDescription) },
                    onSelect: { visibility in
                        // Showing buttons with none picked would still show nothing.
                        if visibility != .never, enabledTrafficLightButtons.isEmpty {
                            enabledTrafficLightButtons = Defaults.Keys.switcherEnabledTrafficLightButtons.defaultValue
                        }
                    },
                    compact: true
                )
            }
            .settingsSearchTarget("appearance.switcherTrafficLightVisibility")
            .settingsAnnotation(verbatim: trafficLightVisibility.localizedDescription)

            LabeledContent("Style") {
                HStack(spacing: 8) {
                    SettingsSegmentedChips(
                        selection: buttonBubbleBinding,
                        options: [
                            SettingsChipOption(true, String(localized: "Bubble", comment: "Window buttons drawn on a pill background"), symbol: "capsule.fill"),
                            SettingsChipOption(false, String(localized: "Bare", comment: "Window buttons drawn without a background"), symbol: "circle.dotted"),
                        ],
                        compact: true
                    )
                    .settingsSearchTarget("appearance.switcherDisableTrafficLightStyling")

                    SettingsSegmentedChips(
                        selection: $switcherUseMonochromeTrafficLights,
                        options: [
                            SettingsChipOption(false, String(localized: "Color", comment: "Window buttons in their colors"), symbol: "circle.hexagongrid.fill"),
                            SettingsChipOption(true, String(localized: "Mono", comment: "Window buttons in gray"), symbol: "circle.lefthalf.filled"),
                        ],
                        compact: true
                    )
                    .settingsSearchTarget("appearance.switcherMonochrome")
                }
            }
            .disabled(windowButtonsHidden)

            LabeledContent("Button size") {
                SettingsSegmentedChips(selection: buttonSizeBinding, options: buttonSizeOptions, compact: true)
            }
            .settingsSearchTarget("appearance.trafficLightButtonSize")
            .disabled(windowButtonsHidden)

            if shows("appearance.hideTrafficLights", for: [.compactList]) {
                Toggle("Hide window buttons in the list", isOn: $compactModeHideTrafficLights)
                    .settingsSearchTarget("appearance.hideTrafficLights")
                    .settingsAnnotation("Leaves more room for titles in the Compact List.")
            }
        }
    }

    private var buttonBubbleBinding: Binding<Bool> {
        Binding(
            get: { !switcherDisableDockStyleTrafficLights },
            set: { switcherDisableDockStyleTrafficLights = !$0 }
        )
    }

    private static let sizeSteps: [(scale: CGFloat, title: String)] = [
        (0.8, String(localized: "S", comment: "Small size")),
        (1.0, String(localized: "M", comment: "Medium size")),
        (1.25, String(localized: "L", comment: "Large size")),
        (1.5, String(localized: "XL", comment: "Extra large size")),
    ]

    /// Chips for a size scale, with a Custom chip when the value was set elsewhere (CLI).
    private static func scaleOptions(for value: CGFloat, steps: ArraySlice<(scale: CGFloat, title: String)>) -> [SettingsChipOption<CGFloat>] {
        var options = steps.map { SettingsChipOption($0.scale, $0.title, help: String(format: "%.0f%%", Double($0.scale) * 100)) }
        if !steps.contains(where: { abs($0.scale - value) < 0.01 }) {
            options.append(SettingsChipOption(value, String(format: "%.0f%%", Double(value) * 100)))
        }
        return options
    }

    private static func snapped(_ value: CGFloat, to steps: ArraySlice<(scale: CGFloat, title: String)>) -> CGFloat {
        steps.first { abs($0.scale - value) < 0.01 }?.scale ?? value
    }

    private var buttonSizeOptions: [SettingsChipOption<CGFloat>] {
        Self.scaleOptions(for: trafficLightButtonScale, steps: Self.sizeSteps.prefix(3))
    }

    private var buttonSizeBinding: Binding<CGFloat> {
        Binding(
            get: { Self.snapped(trafficLightButtonScale, to: Self.sizeSteps.prefix(3)) },
            set: { trafficLightButtonScale = $0 }
        )
    }

    // MARK: - Window details

    private var appIconSizeOptions: [SettingsChipOption<CGFloat>] {
        Self.scaleOptions(for: switcherAppIconScale, steps: Self.sizeSteps[...])
    }

    private var appIconSizeBinding: Binding<CGFloat> {
        Binding(
            get: { Self.snapped(switcherAppIconScale, to: Self.sizeSteps[...]) },
            set: { switcherAppIconScale = $0 }
        )
    }

    private var windowDetailsSection: some View {
        SettingsSection("Window Details") {
            LabeledContent("App icon size") {
                SettingsSegmentedChips(selection: appIconSizeBinding, options: appIconSizeOptions, compact: true)
            }
            .settingsSearchTarget("appearance.switcherAppIconScale")
            .settingsAnnotation(verbatim: windowSwitcherLayout == .thumbnails && switcherAppIconSize > 0
                ? String(localized: "Thumbnails use the exact size set in Advanced instead of this one.", comment: "App icon size note")
                : String(
                    localized: "Saved for \(windowSwitcherLayout.localizedName) only; each layout keeps its own icon size.",
                    comment: "App icon size note; the placeholder is the layout name"
                ))

            if shows("appearance.switcherShowAppHeader", for: [.thumbnails]) {
                Toggle("App name and icon", isOn: $switcherShowAppHeader)
                    .settingsSearchTarget("appearance.switcherShowAppHeader")
            }

            if shows("appearance.switcherShowAppName", for: [.thumbnails, .appIcons]) {
                let needsAppHeader = windowSwitcherLayout == .thumbnails && !switcherShowAppHeader
                Toggle("Show app name", isOn: $switcherShowAppName)
                    .settingsSearchTarget("appearance.switcherShowAppName")
                    .disabled(needsAppHeader)
                    .settingsAnnotation(needsAppHeader
                        ? "Turn on App name and icon first; this hides only the name."
                        : "Turn off for an icon-only look in Thumbnails and App Icons. The Compact List always shows its titles.")
            }

            if shows("appearance.switcherWindowTitle", for: [.thumbnails, .appIcons]) {
                let needsAppHeader = windowSwitcherLayout == .thumbnails && !switcherShowAppHeader
                Picker("Subtitle", selection: WindowTitleMode.binding(showTitle: $switcherShowWindowTitle, visibility: $switcherWindowTitleVisibility)) {
                    ForEach(WindowTitleMode.allCases) { mode in
                        Text(mode.localizedName).tag(mode)
                    }
                }
                .settingsSearchTarget("appearance.switcherWindowTitle")
                .disabled(needsAppHeader)
                .settingsAnnotation(needsAppHeader
                    ? "The subtitle sits under the app name, so turn on App name and icon to see it."
                    : "The line under the app name: the window's title, or No Open Windows for an app without windows. Hidden leaves just the app name, or just the icon with Show app name off.")
            }

            if shows("appearance.compactTitleFormat", for: [.compactList]) {
                Picker("Title format", selection: $compactModeTitleFormat) {
                    ForEach(CompactModeTitleFormat.allCases) { format in
                        Text(format.localizedName).tag(format)
                    }
                }
                .settingsSearchTarget("appearance.compactTitleFormat")
            }
        }
    }

    // MARK: - Theme

    private var themeSection: some View {
        SettingsSection("Theme") {
            SettingsChoiceCardRow(
                selection: $appAppearanceMode,
                options: AppAppearanceMode.allCases,
                minCardWidth: 110,
                artAspect: 2,
                title: { Text(verbatim: $0.localizedName) }
            ) { mode, _ in
                ThemeArt(mode: mode)
            }
            .settingsSearchTarget("appearance.theme")
            .onChange(of: appAppearanceMode) { newMode in
                applyAppearanceMode(newMode)
            }
        }
    }

    // MARK: - Advanced

    private var advancedBackgroundSection: some View {
        SettingsSection("Advanced · Background") {
            Picker("Switcher background", selection: SwitcherBackgroundChoice.binding()) {
                ForEach(SwitcherBackgroundChoice.available, id: \.self) { choice in
                    Text(choice.localizedName).tag(choice)
                }
            }
            .settingsSearchTarget("appearance.opaqueBackground")
            .settingsAnnotation("The same choice as the swatches above. Solid and custom colors are easier to read over busy windows.")

            SettingsSliderRow(
                title: "Background opacity",
                value: $dockPreviewBackgroundOpacity,
                range: 0 ... 1.0,
                step: 0.05
            )
            .settingsSearchTarget("appearance.dockPreviewOpacity")
            .settingsAnnotation("Transparency of the switcher background with Frosted, Clear or Liquid Glass. Lower values make the panel more transparent.")
            .disabled(useOpaquePreviewBackground || customBackgroundColor != nil)

            Toggle(isOn: $hideHoverContainerBackground) { Text("Hide switcher background") }
                .settingsSearchTarget("appearance.hideContainerBackground")
                .settingsAnnotation("Removes the panel background behind the window switcher.")

            Toggle(isOn: $hidePreviewCardBackground) { Text("Hide preview card background") }
                .settingsSearchTarget("appearance.hidePreviewBackground")
                .settingsAnnotation("Removes the background panel from individual window previews.")

            Toggle(isOn: $showPreviewShadow) { Text("Show shadow beneath previews") }
                .settingsAnnotation("Casts a soft shadow around preview panels so their edges stay visible over light backgrounds.")
                .settingsSearchTarget("appearance.previewShadow")

            if showPreviewShadow {
                SettingsSliderRow(title: "Shadow size", value: $previewShadowRadius, range: 2 ... 10, unit: " pt", step: 1)
                SettingsSliderRow(title: "Shadow opacity", value: $previewShadowOpacity, range: 0.05 ... 1.0, step: 0.05)
            }

            if !usesModernGlass {
                legacyGlassTuning
            }
        }
    }

    private var legacyGlassTuning: some View {
        DisclosureGroup("Glass Tuning") {
            if #available(macOS 26.0, *) {
                HStack {
                    Text("Variant")
                    Spacer()
                    Slider(
                        value: Binding(
                            get: { Double(glassVariant) },
                            set: { glassVariant = Int($0.rounded()) }
                        ),
                        in: 0 ... 20,
                        step: 1
                    )
                    .frame(maxWidth: 160)
                    Stepper(value: $glassVariant, in: 0 ... 20) {
                        Text("\(glassVariant)")
                            .font(.body.monospacedDigit())
                            .frame(minWidth: 20, alignment: .trailing)
                    }
                    .fixedSize()
                }
                .settingsSearchTarget("appearance.glassVariant")
            }

            SettingsSliderRow(title: "Opacity", value: $glassOpacity, range: 0 ... 1.0, step: 0.05)
            SettingsSliderRow(title: "Blur Radius", value: $blurRadius, range: 0 ... 80, unit: " pt", step: 1)
            SettingsSliderRow(title: "Saturation", value: $saturation, range: 0 ... 2.0, step: 0.05)
            SettingsSliderRow(
                title: "Tint Intensity",
                value: $tintOpacity,
                range: 0 ... 1.0,
                defaultValue: Defaults.Keys.dockBackgroundTintOpacity.defaultValue,
                step: 0.01
            )
            SettingsSliderRow(title: "Border Opacity", value: $borderOpacity, range: 0 ... 1.0, step: 0.05)
            SettingsSliderRow(title: "Border Width", value: $borderWidth, range: 0 ... 4.0, unit: " pt", step: 0.5)

            Button("Reset to Defaults") {
                withAnimation(.easeInOut(duration: 0.15)) {
                    Defaults.reset(
                        .dockGlassOpacity,
                        .dockGlassBlurRadius,
                        .dockGlassSaturation,
                        .dockGlassVariant,
                        .dockBackgroundTintOpacity,
                        .dockBackgroundBorderOpacity,
                        .dockBackgroundBorderWidth
                    )
                }
            }
            .buttonStyle(.settings)
            .padding(.top, 4)
        }
        .settingsSearchTarget("appearance.glassTuning")
        .settingsAnnotation("Applies when the background is Liquid Glass.")
    }

    private var advancedShapeSection: some View {
        SettingsSection("Advanced · Shape") {
            Toggle(isOn: $uniformCardRadius) { Text("Rounded corners") }
                .settingsSearchTarget("appearance.roundedCorners")
                .settingsAnnotation("Round the corners of window preview images for a modern look.")
        }
    }

    private var advancedSizeSection: some View {
        SettingsSection("Advanced · Thumbnails & Spacing", footer: "Window images are scaled to fit within this size while keeping their proportions.") {
            SettingsSliderRow(
                title: "Preview width",
                value: $previewWidth,
                range: 100.0 ... 600.0,
                unit: " px",
                step: 10.0
            )
            .settingsSearchTarget("appearance.previewWidth")
            .onChange(of: previewWidth) { _ in
                if lockAspectRatio {
                    previewHeight = previewWidth / aspectRatio
                }
            }

            SettingsSliderRow(
                title: "Preview height",
                value: $previewHeight,
                range: 60.0 ... 400.0,
                unit: " px",
                step: 10.0
            )
            .settingsSearchTarget("appearance.previewHeight")
            .disabled(lockAspectRatio)
            .onChange(of: previewHeight) { _ in
                if lockAspectRatio {
                    previewWidth = previewHeight * aspectRatio
                }
            }

            Toggle(isOn: $lockAspectRatio) { Text("Lock aspect ratio (16:10)") }
                .settingsSearchTarget("appearance.lockAspect")
                .onChange(of: lockAspectRatio) { newValue in
                    if newValue {
                        previewHeight = previewWidth / aspectRatio
                    }
                }

            Toggle(isOn: $allowDynamicImageSizing) { Text("Dynamic image sizing") }
                .settingsSearchTarget("appearance.dynamicSizing")
                .settingsAnnotation("Scale previews to match actual window proportions instead of using fixed dimensions.")

            SettingsSliderRow(
                title: "Spacing scale",
                value: $globalPaddingMultiplier,
                range: 0.5 ... 2.0,
                defaultValue: Defaults.Keys.globalPaddingMultiplier.defaultValue,
                unit: "×",
                step: 0.1
            )
            .settingsSearchTarget("appearance.spacingScale")

            Toggle(isOn: $enableLivePreviewForWindowSwitcher) { Text("Live video in the switcher") }
                .settingsSearchTarget("advanced.livePreviewSwitcher")
                .disabled(!enableLivePreview)
                .settingsAnnotation("Needs Live video thumbnails. How long streams stay open is in General › Advanced.")

            if enableLivePreview, enableLivePreviewForWindowSwitcher {
                Picker("Live video quality", selection: $windowSwitcherLivePreviewQuality) {
                    ForEach(LivePreviewQuality.allCases, id: \.self) { quality in
                        Text(quality.localizedName).tag(quality)
                    }
                }

                Picker("Live video frame rate", selection: $windowSwitcherLivePreviewFrameRate) {
                    ForEach(LivePreviewFrameRate.allCases, id: \.self) { fps in
                        Text(fps.localizedName).tag(fps)
                    }
                }

                Picker("Live video scope", selection: $windowSwitcherLivePreviewScope) {
                    ForEach(WindowSwitcherLivePreviewScope.allCases, id: \.self) { scope in
                        Text(scope.localizedName).tag(scope)
                    }
                }
                .settingsAnnotation(verbatim: windowSwitcherLivePreviewScope.localizedDescription)
            }
        }
    }

    private var exactAppIconSizeBinding: Binding<Bool> {
        Binding(
            get: { switcherAppIconSize > 0 },
            set: { useExactSize in
                switcherAppIconSize = useExactSize ? 35 : 0
            }
        )
    }

    private var customAppIconSizeBinding: Binding<CGFloat> {
        Binding(
            get: { switcherAppIconSize > 0 ? switcherAppIconSize : 35 },
            set: { switcherAppIconSize = $0 }
        )
    }

    private var advancedWindowDetailsSection: some View {
        SettingsSection("Advanced · Window Details") {
            Toggle("Exact app icon size in Thumbnails", isOn: exactAppIconSizeBinding)
                .settingsSearchTarget("appearance.switcherAppIconSize")
                .settingsAnnotation("Sets the Thumbnails header icon in points instead of following App icon size.")

            if switcherAppIconSize > 0 {
                SettingsSliderRow(
                    title: "Icon size",
                    value: customAppIconSizeBinding,
                    range: 16 ... 64,
                    defaultValue: 35,
                    unit: " pt",
                    step: 1
                )
            }

            Picker("Window controls position", selection: $windowSwitcherControlPosition) {
                ForEach(WindowSwitcherControlPosition.allCases, id: \.self) { position in
                    Text(position.localizedName).tag(position)
                }
            }
            .settingsSearchTarget("appearance.switcherControlPosition")

            Toggle(isOn: $switcherUseEmbeddedDockPreviewElements) { Text("Embed controls in preview frames") }
                .settingsSearchTarget("appearance.switcherEmbedControls")
                .settingsAnnotation("Places window controls and titles directly inside the preview frames.")
        }
    }

    private var advancedTitlesSection: some View {
        SettingsSection("Advanced · Titles") {
            Picker("Long title overflow", selection: $titleOverflowStyle) {
                ForEach(TitleOverflowStyle.allCases, id: \.self) { style in
                    Text(style.localizedName).tag(style)
                }
            }
            .settingsSearchTarget("appearance.marquee")
            .settingsAnnotation("How to display window titles that are too long to fit.")

            Toggle(isOn: $showMinimizedHiddenLabels) { Text("Distinguish minimized/hidden windows") }
                .settingsSearchTarget("appearance.distinguishMinimized")
                .settingsAnnotation("When enabled, shows visual indicators and dims minimized/hidden windows. When disabled, treats them as normal windows with full functionality.")

            Toggle(isOn: $showWindowlessAppQuitButton) { Text("Show quit button for apps with no open windows") }
                .settingsSearchTarget("appearance.windowlessQuitButton")
                .settingsAnnotation("Shows a quit-only control on switcher entries for running apps with no open windows.")
        }
    }

    private var advancedGridSection: some View {
        SettingsSection("Advanced · Grid") {
            Picker("Scroll direction", selection: $windowSwitcherScrollDirection) {
                ForEach(WindowSwitcherScrollDirection.allCases, id: \.self) { direction in
                    Text(direction.localizedName).tag(direction)
                }
            }
            .settingsSearchTarget("appearance.switcherScrollDirection")

            SettingsSliderRow(
                title: windowSwitcherScrollDirection == .horizontal ? "Max rows" : "Max columns",
                value: Binding<Double>(get: { Double(switcherMaxRows) }, set: { switcherMaxRows = Int($0) }),
                range: 1 ... 8,
                step: 1
            )
            .settingsSearchTarget("appearance.switcherMaxRows")
            .settingsAnnotation(windowSwitcherScrollDirection == .horizontal
                ? "How many rows of windows the switcher shows. Windows are spread across rows automatically."
                : "How many columns of windows the switcher shows. Windows are spread across columns automatically.")

            Toggle(isOn: $switcherIgnoreScreenLimit) { Text("Ignore screen size limit") }
                .settingsSearchTarget("appearance.switcherIgnoreScreenLimit")
                .settingsAnnotation("Allow columns/rows to exceed what fits on screen. May cause previews to extend beyond screen edges.")
        }
    }

    private var advancedGradientSection: some View {
        SettingsSection("Advanced · Highlight Gradient") {
            GradientColorPaletteSettingsView()
        }
    }
}

/// Theme card art: a tiny window in system, light or dark colors.
private struct ThemeArt: View {
    let mode: AppAppearanceMode

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            HStack(spacing: 0) {
                switch mode {
                case .system:
                    panel(dark: false, size: CGSize(width: size.width / 2, height: size.height))
                    panel(dark: true, size: CGSize(width: size.width / 2, height: size.height))
                case .light:
                    panel(dark: false, size: size)
                case .dark:
                    panel(dark: true, size: size)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func panel(dark: Bool, size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(dark ? Color(white: 0.17) : Color(white: 0.93))
            VStack(alignment: .leading, spacing: size.height * 0.1) {
                HStack(spacing: 3) {
                    Circle().fill(Color.red.opacity(0.8)).frame(width: 5, height: 5)
                    Circle().fill(Color.yellow.opacity(0.8)).frame(width: 5, height: 5)
                    Circle().fill(Color.green.opacity(0.8)).frame(width: 5, height: 5)
                }
                Capsule().fill(Color.accentColor.opacity(0.8)).frame(width: size.width * 0.5, height: 4)
                Capsule().fill((dark ? Color.white : Color.black).opacity(0.2)).frame(width: size.width * 0.65, height: 4)
                Capsule().fill((dark ? Color.white : Color.black).opacity(0.2)).frame(width: size.width * 0.4, height: 4)
            }
            .padding(size.height * 0.14)
        }
        .frame(width: size.width, height: size.height)
    }
}
