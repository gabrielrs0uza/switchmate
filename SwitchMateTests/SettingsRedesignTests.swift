import AppKit
import Defaults
@testable import SwitchMate
import SwiftUI
import Testing

struct SettingsRedesignTests {
    // MARK: Tabs

    @Test func legacyTabNamesOpenTheirNewHome() {
        #expect(SettingsTab(legacyRawValue: "WindowSwitcher") == .switcher)
        #expect(SettingsTab(legacyRawValue: "Filters") == .switcher)
        #expect(SettingsTab(legacyRawValue: "Gestures") == .trackpad)
        #expect(SettingsTab(legacyRawValue: "Keybinds") == .keyboard)
        #expect(SettingsTab(legacyRawValue: "Advanced") == .general)
        #expect(SettingsTab(legacyRawValue: "Support") == .general)
        #expect(SettingsTab(legacyRawValue: "Nope") == nil)
        for tab in SettingsTab.allCases {
            #expect(SettingsTab(legacyRawValue: tab.rawValue) == tab)
        }
    }

    @Test func thereAreFiveTabsWithSwitcherFirst() {
        #expect(SettingsTab.allCases == [.switcher, .appearance, .keyboard, .trackpad, .general])
        #expect(SettingsSidebarRow.tab(movingBy: 1, from: .switcher) == .appearance)
        #expect(SettingsSidebarRow.tab(movingBy: -1, from: .switcher) == nil)
    }

    // MARK: Search catalog

    @Test func everyCatalogItemPointsAtACurrentTab() {
        let tabs = Set(SettingsTab.allCases.map(\.rawValue))
        for item in SettingsSearchCatalog.items {
            #expect(tabs.contains(item.tab), "\(item.id) points at unknown tab \(item.tab)")
        }
    }

    @Test func catalogIdsAreUnique() {
        let ids = SettingsSearchCatalog.items.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func everyPaneHasAdvancedTargetsInItsOwnTab() {
        for tab in SettingsTab.allCases {
            let targets = SettingsAdvancedGroup<EmptyView>.containedTargets(for: tab)
            #expect(!targets.isEmpty, "\(tab) has an Advanced group with nothing searchable in it")
            for id in targets {
                let item = SettingsSearchCatalog.items.first { $0.id == id }
                #expect(item?.tab == tab.rawValue)
                #expect(item?.isAdvanced == true)
            }
        }
    }

    @Test func catalogNeverMentionsTheUpstreamProject() {
        for item in SettingsSearchCatalog.items {
            let text = ([item.title, item.description, item.section] + item.keywords).joined(separator: " ")
            #expect(!text.localizedCaseInsensitiveContains("dockdoor"), "\(item.id) mentions the upstream project")
        }
    }

    // MARK: Background choice

    @Test func backgroundChoiceFollowsBlurViewPrecedence() {
        #expect(SwitcherBackgroundChoice.current(style: .liquidGlass, useOpaqueBackground: false, customBackgroundColor: nil) == .liquidGlass)
        #expect(SwitcherBackgroundChoice.current(style: .frostedMaterial, useOpaqueBackground: false, customBackgroundColor: nil) == .frosted)
        #expect(SwitcherBackgroundChoice.current(style: .clear, useOpaqueBackground: false, customBackgroundColor: nil) == .clear)
        // Solid wins over the style, and a custom color wins over everything.
        #expect(SwitcherBackgroundChoice.current(style: .liquidGlass, useOpaqueBackground: true, customBackgroundColor: nil) == .solid)
        #expect(SwitcherBackgroundChoice.current(style: .clear, useOpaqueBackground: true, customBackgroundColor: .red) == .custom)
    }

    @Test func choosingABackgroundRoundTrips() {
        for choice in SwitcherBackgroundChoice.allCases {
            var style = DockBackgroundStyle.frostedMaterial
            var opaque = true
            var custom: Color? = .blue
            if choice == .custom || choice == .solid {
                // Leave the starting state "glass" so the write has something to override.
                style = .liquidGlass
                opaque = false
                custom = nil
            }
            choice.apply(style: &style, useOpaqueBackground: &opaque, customBackgroundColor: &custom)
            #expect(SwitcherBackgroundChoice.current(style: style, useOpaqueBackground: opaque, customBackgroundColor: custom) == choice)
        }
    }

    @Test func solidAndCustomKeepTheStyleForLater() {
        var style = DockBackgroundStyle.liquidGlass
        var opaque = false
        var custom: Color?
        SwitcherBackgroundChoice.solid.apply(style: &style, useOpaqueBackground: &opaque, customBackgroundColor: &custom)
        #expect(style == .liquidGlass)
        SwitcherBackgroundChoice.liquidGlass.apply(style: &style, useOpaqueBackground: &opaque, customBackgroundColor: &custom)
        #expect(!opaque && custom == nil && style == .liquidGlass)

        custom = .orange
        SwitcherBackgroundChoice.custom.apply(style: &style, useOpaqueBackground: &opaque, customBackgroundColor: &custom)
        #expect(custom == .orange, "Choosing Custom keeps an existing custom color")
    }

    @Test func choosingASwatchClearsOverridesThatHideEveryBackground() {
        var hidden = true
        var opacity: CGFloat = 0.2
        SwitcherBackgroundChoice.clearOverrides(hideBackground: &hidden, backgroundOpacity: &opacity)
        #expect(!hidden)
        #expect(opacity == 1)
    }

    @Test func customStartsWithAColorThatIsNotSolid() throws {
        let custom = try #require(NSColor(SwitcherBackgroundChoice.defaultCustomColor).usingColorSpace(.sRGB))
        let solid = try #require(NSColor.windowBackgroundColor.usingColorSpace(.sRGB))
        let distance = abs(custom.redComponent - solid.redComponent) + abs(custom.greenComponent - solid.greenComponent)
            + abs(custom.blueComponent - solid.blueComponent)
        #expect(distance > 0.05, "Custom would look exactly like Solid")

        var style = DockBackgroundStyle.liquidGlass
        var opaque = false
        var color: Color?
        SwitcherBackgroundChoice.custom.apply(style: &style, useOpaqueBackground: &opaque, customBackgroundColor: &color)
        #expect(color == SwitcherBackgroundChoice.defaultCustomColor)
    }

    // MARK: Liquid Glass

    @Test func clarityStepsAreDistinctAndOrdered() {
        guard #available(macOS 26.0, *) else { return }
        let scale = LiquidGlass.clarityScale
        #expect(Set(scale).count == scale.count)
        #expect(scale.first == .monogram && scale.last == .siriSnippet)
        #expect(Set(LiquidGlass.availableFlavors).isSubset(of: Set(scale)))
        guard LiquidGlass.usesModernPipeline else { return }
        #expect(LiquidGlass.availableFlavors.count > 1)
        // Flavors saved by older builds land on their nearest step, so the slider shows what is drawn.
        for flavor in DockLiquidGlassFlavor.allCases {
            #expect(LiquidGlass.availableFlavors.indices.contains(LiquidGlass.sliderIndex(for: flavor)))
        }
        #expect(LiquidGlass.availableFlavors[LiquidGlass.sliderIndex(for: .regular)] == .cartouchePopover)
        #expect(LiquidGlass.availableFlavors[LiquidGlass.sliderIndex(for: .avPlayer)] == .clearGlass)
    }

    @Test @MainActor func refractionChangesTheGlassWhereItCan() {
        guard #available(macOS 26.0, *), LiquidGlass.usesModernPipeline else { return }
        #expect(LiquidGlass.supportsRefractionControl)
        #expect(!LiquidGlass.refractionAdjustable(for: .monogram), "The clearest step is all lens")
        for flavor in LiquidGlass.availableFlavors where flavor != .monogram {
            #expect(LiquidGlass.refractionAdjustable(for: flavor))
            #expect(LiquidGlass.glass(for: flavor, refraction: true) != nil)
            #expect(LiquidGlass.glass(for: flavor, refraction: false) != nil)
        }
    }

    @Test func refractionOffDropsTheLegacyRim() {
        func appearance(style: DockBackgroundStyle, refraction: Bool) -> BackgroundAppearance {
            BackgroundAppearance(
                style: style, material: .ultraThin, glassFlavor: .cartouchePopover, glassRefraction: refraction,
                glassOpacity: 1, glassBlurRadius: 0, glassSaturation: 1, glassVariant: 4, tintOpacity: 0.2,
                borderOpacity: 0.15, borderWidth: 1, useOpaqueBackground: false, customBackgroundColor: nil
            )
        }
        #expect(appearance(style: .liquidGlass, refraction: true).rimOpacity == 0.15)
        #expect(appearance(style: .liquidGlass, refraction: false).rimOpacity == 0)
        #expect(appearance(style: .frostedMaterial, refraction: false).rimOpacity == 0.15, "Refraction only affects glass")
    }

    // MARK: Window buttons and icons

    @Test func onHoverOnlyHidesButtonsUntilTheCardIsActive() {
        let hover = TrafficLightButtonsVisibility.hiddenUntilHover
        #expect(hover.buttonOpacity(isCardActive: false, isPointingAtButtons: false, isMockPreview: false) == 0)
        #expect(hover.buttonOpacity(isCardActive: false, isPointingAtButtons: false, isMockPreview: true) == 0, "The preview shows it too")
        #expect(hover.buttonOpacity(isCardActive: true, isPointingAtButtons: false, isMockPreview: false) == 1)

        let dimmed = TrafficLightButtonsVisibility.dimmedOnPreviewHover
        #expect(dimmed.buttonOpacity(isCardActive: true, isPointingAtButtons: false, isMockPreview: false) == 0.25)
        #expect(dimmed.buttonOpacity(isCardActive: true, isPointingAtButtons: true, isMockPreview: false) == 1)
        #expect(dimmed.buttonOpacity(isCardActive: false, isPointingAtButtons: false, isMockPreview: true) == 0.25,
                "The preview dims cards that aren't selected instead of lighting every one")
        #expect(TrafficLightButtonsVisibility.never.buttonOpacity(isCardActive: true, isPointingAtButtons: true, isMockPreview: true) == 0)
        #expect(Set(TrafficLightButtonsVisibility.chipOrder) == Set(TrafficLightButtonsVisibility.allCases))
    }

    @Test func appIconCardsGrowWithTheirIcon() {
        #expect(WindowSwitcherLayout.appIconCardSize(iconScale: 1) == CGSize(width: 132, height: 148))
        #expect(WindowSwitcherLayout.appIconSize(iconScale: 1.5) == 108)
        #expect(WindowSwitcherLayout.appIconCardSize(iconScale: 1.5) == CGSize(width: 168, height: 184))
        #expect(WindowSwitcherLayout.appIconSize(iconScale: 9) == 144, "Scale is clamped")
    }

    @Test func iconOnlyAppIconCardsDropTheirLabelRows() {
        #expect(WindowSwitcherLayout.appIconCardShowsLabels(showAppName: true, showWindowTitle: false))
        #expect(WindowSwitcherLayout.appIconCardShowsLabels(showAppName: false, showWindowTitle: true))
        #expect(!WindowSwitcherLayout.appIconCardShowsLabels(showAppName: false, showWindowTitle: false))
        #expect(WindowSwitcherLayout.appIconCardSize(iconScale: 1, showsLabels: false) == CGSize(width: 132, height: 112))
        #expect(WindowSwitcherLayout.appIconCardSize(iconScale: 1.5, showsLabels: false) == CGSize(width: 168, height: 148))
    }

    @Test func appNameSettingIsOnByDefaultAndSearchable() {
        #expect(Defaults.Keys.switcherShowAppName.defaultValue == true)
        let item = SettingsSearchCatalog.items.first { $0.id == "appearance.switcherShowAppName" }
        #expect(item?.tab == SettingsTab.appearance.rawValue)
        #expect(item?.section == String(localized: "Window Details"))
        for query in ["app name", "icon only", "hide name", "no name", "sem nome"] {
            #expect(item?.keywords.contains { $0.localizedCaseInsensitiveContains(query) } == true, "\(query)")
        }
    }

    // MARK: Quick setup

    /// Preferences that live in memory only, so nothing is written to disk.
    private final class InMemoryDefaults: UserDefaults {
        var storage: [String: Any] = [:]

        override func object(forKey defaultName: String) -> Any? {
            storage[defaultName]
        }

        override func set(_ value: Any?, forKey defaultName: String) {
            storage[defaultName] = value
        }

        override func removeObject(forKey defaultName: String) {
            storage[defaultName] = nil
        }
    }

    @Test func quickSetupChipsUseRealPresets() {
        let names = Set(SwitchMateCLIRegistry.presets.map(\.name))
        #expect(InteractionStyleChips.items.map(\.presetName) == ["classic-keyboard", "hybrid", "stay-open"])
        for item in InteractionStyleChips.items {
            #expect(names.contains(item.presetName))
        }
    }

    @Test func aPresetIsActiveOnlyAfterItWasApplied() throws {
        let defaults = InMemoryDefaults()
        let registry = SwitchMateCLIRegistry(defaults: defaults)
        let classic = try #require(SwitchMateCLIRegistry.presets.first { $0.name == "classic-keyboard" })
        let hybrid = try #require(SwitchMateCLIRegistry.presets.first { $0.name == "hybrid" })
        let stayOpen = try #require(SwitchMateCLIRegistry.presets.first { $0.name == "stay-open" })

        // Hybrid matches the app's defaults, so a fresh install shows it as active.
        #expect(InteractionStyleChips.isApplied(hybrid, registry: registry))
        #expect(!InteractionStyleChips.isApplied(classic, registry: registry))
        #expect(!InteractionStyleChips.isApplied(stayOpen, registry: registry))

        // Four fingers is none of the curated styles.
        defaults.set(4, forKey: "trackpadSwitcherSwipeFingers")
        #expect(!InteractionStyleChips.isApplied(hybrid, registry: registry))
        #expect(!InteractionStyleChips.isApplied(stayOpen, registry: registry))

        _ = try registry.applyPreset(name: "classic-keyboard")
        #expect(InteractionStyleChips.isApplied(classic, registry: registry))
        #expect(!InteractionStyleChips.isApplied(hybrid, registry: registry))

        _ = try registry.applyPreset(name: "stay-open")
        #expect(InteractionStyleChips.isApplied(stayOpen, registry: registry))
        #expect(!InteractionStyleChips.isApplied(classic, registry: registry))
        #expect(!InteractionStyleChips.isApplied(hybrid, registry: registry))
    }
}

// MARK: - Hit areas and hover layout

/// Mounts real views in a window and reads their geometry back through accessibility, which
/// reports each button's hit shape. Nothing here writes preferences.
@MainActor
@Suite(.serialized)
struct SettingsHitAreaTests {
    private struct Element {
        let label: String
        let role: String
        let frame: NSRect
        let inPinnedHeader: Bool
    }

    private static func string(_ object: NSObject, _ selector: String) -> String {
        let sel = NSSelectorFromString(selector)
        guard object.responds(to: sel) else { return "" }
        return (object.perform(sel)?.takeUnretainedValue() as? String) ?? ""
    }

    private static func collect(_ node: Any, inPinnedHeader: Bool, into elements: inout [Element], depth: Int = 0) {
        guard depth < 40, let object = node as? NSObject else { return }
        let role = string(object, "accessibilityRole")
        let label = string(object, "accessibilityLabel")
        let frame = (object as? NSAccessibilityElementProtocol)?.accessibilityFrame() ?? .zero
        // Everything outside the form's scroll area belongs to the pinned header.
        let header = inPinnedHeader && role != NSAccessibility.Role.scrollArea.rawValue
        if !label.isEmpty { elements.append(Element(label: label, role: role, frame: frame, inPinnedHeader: header)) }
        let childrenSelector = NSSelectorFromString("accessibilityChildren")
        guard object.responds(to: childrenSelector),
              let children = object.perform(childrenSelector)?.takeUnretainedValue() as? [Any] else { return }
        for child in children {
            collect(child, inPinnedHeader: header, into: &elements, depth: depth + 1)
        }
    }

    private func mountAppearanceTab() async throws -> (window: NSWindow, elements: [Element], formTop: CGFloat) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 900),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: AppearanceSettingsView())
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .seconds(1))

        let root = try #require(window.contentView)
        var elements: [Element] = []
        Self.collect(root, inPinnedHeader: true, into: &elements)
        let directScrollArea = root.subviews.first { $0.accessibilityRole() == .scrollArea }
        let nestedScrollArea = root.subviews.flatMap(\.subviews).first { $0.accessibilityRole() == .scrollArea }
        let scrollArea = try #require(directScrollArea ?? nestedScrollArea)
        let formTop = scrollArea.accessibilityFrame().maxY
        return (window, elements, formTop)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CI"] == nil))
    func backgroundSwatchesHitOnlyTheirOwnTile() async throws {
        let (window, elements, formTop) = try await mountAppearanceTab()
        defer { window.close() }

        let names = SwitcherBackgroundChoice.available.map(\.localizedName)
        let swatches = names.compactMap { name in
            elements.first { $0.label == name && $0.role == NSAccessibility.Role.button.rawValue && !$0.inPinnedHeader }
        }
        #expect(swatches.count == names.count, "Every background swatch is a button")

        for swatch in swatches {
            // The tile is 76pt wide; the filled wallpaper inside it used to widen the button to 92pt.
            #expect(swatch.frame.width <= 76.5, "\(swatch.label) hit area is \(swatch.frame.width)pt wide")
            #expect(swatch.frame.maxY <= formTop + 0.5, "\(swatch.label) sits under the pinned header")
        }
        for (left, right) in zip(swatches, swatches.dropFirst()) {
            #expect(left.frame.maxX <= right.frame.minX + 0.5, "\(left.label) overlaps \(right.label)")
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CI"] == nil))
    func pinnedHeaderButtonsStayInsideTheHeader() async throws {
        let (window, elements, formTop) = try await mountAppearanceTab()
        defer { window.close() }

        let headerButtons = elements.filter { $0.inPinnedHeader && $0.role == NSAccessibility.Role.button.rawValue }
        for name in ["Thumbnails", "List", "Icons"] {
            #expect(headerButtons.contains { $0.label == name }, "Layout chip \(name) is in the header")
        }
        for button in headerButtons {
            #expect(button.frame.minY >= formTop - 0.5, "\(button.label) reaches into the form")
        }
    }

    // MARK: Switcher card headers

    private func fittingWidth(_ view: some View) -> CGFloat {
        NSHostingView(rootView: view).fittingSize.width
    }

    @Test func cardHeaderSpansExactlyThePicture() {
        let longTitle = String(repeating: "A very long window title ", count: 8)
        let header = HStack(spacing: 4) {
            Color.red.frame(width: 60, height: 12)
            Spacer(minLength: 8)
            Text(verbatim: longTitle).lineLimit(1)
        }

        // Without it the header lays out at its full natural width and overflows the card.
        #expect(fittingWidth(header.fixedSize()) > 400)
        #expect(fittingWidth(CardHeaderWidth(width: 200) { header }.fixedSize()) == 200)
        // A short header still spans the card, so its parts sit in the card's corners.
        let short = HStack { Color.red.frame(width: 50, height: 12); Spacer(minLength: 8) }
        #expect(fittingWidth(CardHeaderWidth(width: 200) { short }.fixedSize()) == 200)
        // Fixed parts that cannot shrink win over the picture width instead of overflowing.
        let wide = HStack { Color.red.frame(width: 260, height: 12) }
        #expect(fittingWidth(CardHeaderWidth(width: 200) { wide }.fixedSize()) == 260)
    }

    @Test func headerWidthMath() {
        #expect(CardHeaderWidth.width(ideal: 500, minimum: 80, target: 200, proposed: nil) == 200)
        #expect(CardHeaderWidth.width(ideal: 120, minimum: 80, target: 200, proposed: nil) == 200)
        #expect(CardHeaderWidth.width(ideal: 500, minimum: 260, target: 200, proposed: nil) == 260)
        #expect(CardHeaderWidth.width(ideal: 500, minimum: 80, target: nil, proposed: 300) == 300)
        #expect(CardHeaderWidth.width(ideal: 500, minimum: 80, target: 0, proposed: nil) == 500)
    }

    @Test func windowButtonsKeepTheirSizeWhenTheyAppearOnHover() {
        let appearance = BackgroundAppearance.resolve()
        for mode in TrafficLightButtonsVisibility.allCases where mode != .never {
            for pill in [true, false] {
                func size(hovered: Bool) -> CGSize {
                    NSHostingView(rootView: TrafficLightButtons(
                        displayMode: mode,
                        hoveringOverParentWindow: hovered,
                        onWindowAction: { _ in },
                        pillStyling: pill,
                        mockPreviewActive: false,
                        enabledButtons: [.quit, .close, .minimize, .toggleFullScreen],
                        useMonochrome: false,
                        buttonScale: 1.5,
                        backgroundAppearance: appearance
                    )).fittingSize
                }
                #expect(size(hovered: false) == size(hovered: true), "\(mode) with bubble \(pill) changes size on hover")
            }
        }
    }
}

// MARK: - Per-layout sizes

struct LayoutSizeProfilesTests {
    private typealias Sizes = LayoutSizeProfiles.Sizes

    @Test func firstRunGivesEveryLayoutTheCurrentSizes() {
        var store = LayoutSizeProfiles.Store(paddingMultipliers: [:], appIconScales: [:])
        store.seedMissing(with: Sizes(paddingMultiplier: 0.7, appIconScale: 1.25))
        for layout in WindowSwitcherLayout.allCases {
            #expect(store.sizes(for: layout) == Sizes(paddingMultiplier: 0.7, appIconScale: 1.25))
        }
    }

    @Test func seedingKeepsSizesAlreadySaved() {
        var store = LayoutSizeProfiles.Store(paddingMultipliers: [:], appIconScales: [:])
        store.save(Sizes(paddingMultiplier: 1.4, appIconScale: 0.8), for: .compactList)
        store.seedMissing(with: Sizes(paddingMultiplier: 0.7, appIconScale: 1))
        #expect(store.sizes(for: .compactList) == Sizes(paddingMultiplier: 1.4, appIconScale: 0.8))
        #expect(store.sizes(for: .thumbnails) == Sizes(paddingMultiplier: 0.7, appIconScale: 1))
    }

    @Test func changingOneLayoutLeavesTheOthersAlone() {
        var store = LayoutSizeProfiles.Store(paddingMultipliers: [:], appIconScales: [:])
        store.seedMissing(with: Sizes(paddingMultiplier: 0.7, appIconScale: 1))
        store.save(Sizes(paddingMultiplier: 0.5, appIconScale: 1.5), for: .compactList)
        #expect(store.sizes(for: .compactList) == Sizes(paddingMultiplier: 0.5, appIconScale: 1.5))
        #expect(store.sizes(for: .thumbnails) == Sizes(paddingMultiplier: 0.7, appIconScale: 1))
        #expect(store.sizes(for: .appIcons) == Sizes(paddingMultiplier: 0.7, appIconScale: 1))
    }

    @Test func aLayoutWithHalfItsSizesSavedCountsAsUnsaved() {
        let store = LayoutSizeProfiles.Store(paddingMultipliers: ["appIcons": 1], appIconScales: [:])
        #expect(store.sizes(for: .appIcons) == nil)
    }
}
