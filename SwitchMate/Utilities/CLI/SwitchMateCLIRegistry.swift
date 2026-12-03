import AppKit
import Defaults
import SwiftUI

/// The settings `switchmate` can read and change: one declarative schema,
/// validated writes and named presets. Key names and defaults come from the app's own
/// `Defaults` keys, so the two can't drift apart.
struct SwitchMateCLIRegistry {
    static let suiteName = "dev.gabrielrsouza.SwitchMate"

    /// The app's preferences, also when the binary is reached through a symlink or a copy
    /// whose bundle can't be resolved.
    static var appDefaults: UserDefaults {
        // Points scripts and smoke tests at a scratch domain instead of the real preferences.
        if let scratch = ProcessInfo.processInfo.environment["SWITCHMATE_DEFAULTS_SUITE"], !scratch.isEmpty,
           let defaults = UserDefaults(suiteName: scratch)
        {
            return defaults
        }
        if Bundle.main.bundleIdentifier == suiteName { return .standard }
        return UserDefaults(suiteName: suiteName) ?? .standard
    }

    enum Value: Equatable {
        case bool(Bool)
        case int(Int)
        case double(Double)
        /// Enum raw values, and colors as `#RRGGBB` or `#RRGGBBAA`.
        case string(String)
        /// No value: an optional setting such as a color that falls back to the system's own.
        case null

        /// JSON representation.
        var object: Any {
            switch self {
            case let .bool(value): value
            case let .int(value): value
            case let .double(value): value
            case let .string(value): value
            case .null: NSNull()
            }
        }

        var text: String {
            switch self {
            case let .bool(value): String(value)
            case let .int(value): String(value)
            case let .double(value): String(value)
            case let .string(value): value
            case .null: "none"
            }
        }
    }

    enum Kind: Equatable {
        case bool
        case intChoice([Int])
        case intRange(ClosedRange<Int>)
        case double(ClosedRange<Double>)
        case choice([String])
        /// An optional color, written as hex. `none` restores the system color.
        case color
        /// Any number of the listed values, written comma-separated; `none` is the empty set.
        case choiceSet([String])

        var typeName: String {
            switch self {
            case .bool: "bool"
            case .intChoice, .intRange: "int"
            case .double: "double"
            case .choice: "enum"
            case .color: "color"
            case .choiceSet: "set"
            }
        }

        /// Short human-readable constraint, used in tables and error messages.
        var constraint: String {
            switch self {
            case .bool: "true | false"
            case let .intChoice(values): values.map(String.init).joined(separator: " | ")
            case let .intRange(range): "\(range.lowerBound) ... \(range.upperBound)"
            case let .double(range): "\(range.lowerBound) ... \(range.upperBound)"
            case let .choice(values): values.joined(separator: " | ")
            case .color: "#RRGGBB | #RRGGBBAA | none"
            case let .choiceSet(values): "comma-separated list of " + values.joined(separator: ", ") + ", or none"
            }
        }
    }

    struct Setting: Equatable {
        let key: String
        let kind: Kind
        let defaultValue: Value
        let description: String
    }

    struct Preset {
        let name: String
        let description: String
        /// Key and raw value pairs, validated like any other write.
        let values: [(key: String, rawValue: String)]
    }

    enum RegistryError: Error, Equatable {
        case unknownKey(String)
        case invalidType(key: String, rawValue: String, expected: String)
        case outOfRange(key: String, rawValue: String, expected: String)
        case invalidEnumValue(key: String, rawValue: String, expected: String)
        case unknownPreset(String)

        var code: String {
            switch self {
            case .unknownKey: "unknown_key"
            case .invalidType: "invalid_type"
            case .outOfRange: "out_of_range"
            case .invalidEnumValue: "invalid_enum_value"
            case .unknownPreset: "unknown_preset"
            }
        }

        var message: String {
            switch self {
            case let .unknownKey(key):
                "Unknown setting '\(key)'. Run `switchmate config list` to see the available keys."
            case let .invalidType(key, rawValue, expected):
                "Invalid value '\(rawValue)' for \(key): expected \(expected)."
            case let .outOfRange(key, rawValue, expected):
                "Value '\(rawValue)' is out of range for \(key): expected \(expected)."
            case let .invalidEnumValue(key, rawValue, expected):
                "Invalid value '\(rawValue)' for \(key): expected one of \(expected)."
            case let .unknownPreset(name):
                "Unknown preset '\(name)'. Available presets: \(SwitchMateCLIRegistry.presets.map(\.name).joined(separator: ", "))."
            }
        }
    }

    let defaults: UserDefaults

    init(defaults: UserDefaults = SwitchMateCLIRegistry.appDefaults) {
        self.defaults = defaults
    }

    // MARK: - Schema

    static let settings: [Setting] = [
        bool(.enableWindowSwitcher, "Turn the window switcher on or off."),
        bool(.preventSwitcherHide, "Keep the switcher open after releasing the keyboard shortcut, until a window is picked or it is dismissed."),
        bool(.enableMouseHoverInSwitcher, "Select and scroll to windows when hovering with the mouse."),
        bool(.instantWindowSwitcher, "Show the switcher instantly instead of after a short delay."),
        bool(.enableWindowSwitcherSearch, "Show the search bar and enable type-to-search inside the switcher."),
        choice(.searchBarDisplayMode, "When to show the switcher search bar: whenStayingOpen (hidden during quick hold-and-release; press / to open), always, or off."),
        bool(.showMissionControlButton, "Show a Mission Control button in the switcher's floating top bar (⌘↑ also opens Mission Control anytime)."),
        bool(.launchAppsFromSearch, "Also list installed apps that aren't open while searching in the switcher, and launch the one you pick."),
        bool(.focusSearchOnWindowSwitcherOpen, "Automatically focus the search bar when the switcher opens in a stay-open session. Never affects hold-and-release."),
        bool(.enableTrackpadSwitcherSwipe, "Open the switcher with a trackpad swipe."),
        bool(.enableTrackpadSwipeDownToDismiss, "Close the switcher without switching windows with a three-finger swipe down."),
        bool(.trackpadSwipeUpAgainForMissionControl, "While SwitchMate is already open, a second quick three-finger swipe up dismisses SwitchMate and opens Mission Control."),
        bool(.trackpadSwipeStaysOpen, "Keep the switcher open after lifting your fingers from a trackpad swipe, until a window is picked or it is dismissed."),
        Setting(
            key: Defaults.Keys.trackpadSwitcherSwipeFingers.name,
            kind: .intChoice([3, 4]),
            defaultValue: .int(Defaults.Keys.trackpadSwitcherSwipeFingers.defaultValue),
            description: "Number of fingers for the swipe that opens the switcher."
        ),
        choice(.trackpadSwitcherSwipeDirection, "Swipe direction that opens the switcher: vertical opens with a swipe up, horizontal with a swipe to either side."),
        Setting(
            key: Defaults.Keys.trackpadSwitcherSwipeSensitivity.name,
            kind: .double(Double(TrackpadSwipeDetector.sensitivityRange.lowerBound) ... Double(TrackpadSwipeDetector.sensitivityRange.upperBound)),
            defaultValue: .double(Double(Defaults.Keys.trackpadSwitcherSwipeSensitivity.defaultValue)),
            description: "Swipe sensitivity. Higher values open the switcher and change the selection with shorter swipes."
        ),
        bool(.enableSwitcherHaptics, "Play trackpad haptic feedback when the switcher opens, steps and closes."),
        choice(.switcherHapticsStrength, "Strength of the trackpad haptic feedback."),
        bool(.showWindowsFromCurrentSpaceOnlyInSwitcher, "Only show windows from the current Space."),
        bool(.showWindowsFromCurrentMonitorOnlyInSwitcher, "Only show windows from the current monitor."),
        choice(.spaceBadgeDisplayMode, "When to show Desktop and Full Screen badges on switcher windows: off, otherDesktops (only windows on other Spaces), or allDesktops (all Spaces on displays with more than one Space)."),
        bool(.showWindowlessAppsInSwitcher, "Show running apps that have no open windows."),
        bool(.includeHiddenWindowsInSwitcher, "Include hidden and minimized windows."),
        bool(.useClassicWindowOrdering, "Highlight the second window instead of the first when the switcher opens."),
        Setting(
            key: Defaults.Keys.windowSwitcherCompactThreshold.name,
            kind: .intRange(0 ... 50),
            defaultValue: .int(Defaults.Keys.windowSwitcherCompactThreshold.defaultValue),
            description: "Switch to the compact list when the switcher shows this many windows or more. 0 disables it."
        ),
        choice(.middleClickAction, "What a middle click on a window in the switcher does."),
        bool(.pressShortcutAgainToCloseSwitcher, "While the switcher stays open after release (preventSwitcherHide), pressing the main shortcut again closes it without switching, so a mouse button mapped to the shortcut opens and closes it like Mission Control."),
        choice(.switcherMouseTriggerButton, "A mouse button that opens the switcher (kept open) and closes it on the next press: none, middle, button4 (Back) or button5 (Forward). The button stops reaching other apps while it is set."),
        bool(.showMenuBarIcon, "Show the SwitchMate icon in the menu bar."),

        // Layout and previews
        choice(.windowSwitcherLayout, "How the switcher draws windows: thumbnails (window pictures, needs Screen Recording), compactList (rows with icon and title) or appIcons (large app icons with the title underneath)."),
        bool(.disableImagePreview, "Always show the compact list instead of thumbnails in the thumbnails layout."),
        double(.compactListWidth, 240 ... 800, "Row width of the compactList layout in points."),
        double(.previewWidth, 100 ... 600, "Thumbnail width in points. While lockAspectRatio is on, previewHeight follows at 16:10."),
        double(.previewHeight, 60 ... 400, "Thumbnail height in points. While lockAspectRatio is on, previewWidth follows at 16:10."),
        bool(.lockAspectRatio, "Keep thumbnails at 16:10 when their width or height changes."),
        bool(.allowDynamicImageSizing, "Size each thumbnail to its window's proportions instead of a fixed box."),
        bool(.showAnimations, "Animate the switcher and its cards."),

        // Appearance
        choice(.appAppearanceMode, "Light or dark appearance for SwitchMate, or follow the system."),
        bool(.uniformCardRadius, "Round the corners of cards and thumbnails."),
        double(.previewCornerRadius, 0 ... 40, "Corner radius of cards and thumbnails in points, used while uniformCardRadius is on."),
        double(.globalPaddingMultiplier, 0.5 ... 2.0, "Scale of the spacing around and between cards in the current layout. Each layout keeps its own."),
        double(.unselectedContentOpacity, 0 ... 1, "Opacity of the cards that are not selected."),
        bool(.showActiveWindowBorder, "Outline the currently focused window with the accent color."),
        bool(.hidePreviewCardBackground, "Remove the background panel behind each card."),
        bool(.hideHoverContainerBackground, "Remove the panel background behind the whole switcher."),

        // Colors
        color(.hoverHighlightColor, "Highlight color of the selected card as hex, for example #3B82F6. none uses the system accent color."),
        double(.selectionOpacity, 0 ... 1, "Opacity of the selected card's highlight fill."),
        color(.customBackgroundColor, "Solid switcher background color as hex, for example #1E1E1E. none restores the blurred or opaque background."),
        bool(.useOpaquePreviewBackground, "Use a solid, opaque switcher background instead of a blurred one."),
        double(.dockPreviewBackgroundOpacity, 0 ... 1, "Opacity of the blurred switcher background."),

        // Background and glass
        choice(.dockBackgroundStyle, "Switcher background: liquidGlass (macOS 26 and later), frostedMaterial or clear."),
        choice(.dockBackgroundMaterial, "Thickness of the frostedMaterial background."),
        choice(.dockLiquidGlassFlavor, "Liquid Glass variant, from the clearest to the most opaque."),
        bool(.dockGlassRefraction, "Bend the background at the edges of the Liquid Glass and add a bright rim."),
        double(.dockGlassOpacity, 0 ... 1, "Opacity of the glass background."),
        double(.dockGlassBlurRadius, 0 ... 80, "Blur radius of the glass background in points."),
        double(.dockGlassSaturation, 0 ... 2, "Color saturation of the glass background."),
        Setting(
            key: Defaults.Keys.dockGlassVariant.name,
            kind: .intRange(0 ... 20),
            defaultValue: .int(Defaults.Keys.dockGlassVariant.defaultValue),
            description: "Glass variant used by the legacy glass renderer."
        ),
        double(.dockBackgroundTintOpacity, 0 ... 1, "Strength of the tint over the glass background."),
        double(.dockBackgroundBorderOpacity, 0 ... 1, "Opacity of the switcher's border."),
        double(.dockBackgroundBorderWidth, 0 ... 4, "Width of the switcher's border in points."),
        bool(.showPreviewShadow, "Cast a soft shadow around the switcher panel."),
        double(.previewShadowRadius, 2 ... 10, "Size of the switcher's shadow in points."),
        double(.previewShadowOpacity, 0.05 ... 1, "Opacity of the switcher's shadow."),

        // Window buttons, highlight and app icons
        choice(.switcherTrafficLightButtonsVisibility, "When each card shows its window buttons: alwaysVisible, fullOpacityOnPreviewHover (faint until the card is hovered or selected), dimmedOnPreviewHover (faint until the buttons are pointed at), hiddenUntilHover (hidden until the card is hovered or selected) or never."),
        Setting(
            key: Defaults.Keys.switcherEnabledTrafficLightButtons.name,
            kind: .choiceSet(windowButtonActions.map(\.rawValue)),
            defaultValue: .string(canonicalList(Defaults.Keys.switcherEnabledTrafficLightButtons.defaultValue.map(\.rawValue), allowed: windowButtonActions.map(\.rawValue))),
            description: "Window buttons shown on each card, for example close,minimize. none shows no buttons."
        ),
        bool(.switcherUseMonochromeTrafficLights, "Draw the window buttons in gray instead of their colors."),
        bool(.switcherDisableDockStyleTrafficLights, "Draw the window buttons without the bubble behind them."),
        double(.trafficLightButtonScale, 0.5 ... 2, "Size of the window buttons, 1 is the standard size."),
        choice(.windowSwitcherControlPosition, "Where the window buttons and title sit on a Thumbnails card."),
        double(.selectionBorderWidth, 0 ... 6, "Width of the ring around the selected card in points. 0 leaves only the highlight fill."),
        double(.switcherAppIconScale, 0.5 ... 2, "Size of the app icon in the current layout, 1 is the standard size. Each layout keeps its own."),
        double(.switcherAppIconSize, 0 ... 64, "Exact app icon size in the Thumbnails header in points, from 16. 0 sizes it automatically with switcherAppIconScale."),
        bool(.switcherShowAppName, "Show the app's name next to its icon in Thumbnails and under it in App Icons. false leaves just the icon."),
    ]

    /// The window buttons a card can show, in the order they are drawn.
    static let windowButtonActions: [WindowAction] = [.quit, .close, .minimize, .toggleFullScreen, .maximize, .bringToCurrentSpace, .openNewWindow]

    /// A list as text in the order of `allowed`, or `none`.
    static func canonicalList(_ values: some Sequence<String>, allowed: [String]) -> String {
        let set = Set(values)
        let ordered = allowed.filter(set.contains)
        return ordered.isEmpty ? "none" : ordered.joined(separator: ",")
    }

    /// Settings → Appearance keeps thumbnails at this ratio while lockAspectRatio is on.
    static let lockedAspectRatio = 16.0 / 10.0

    static let presets: [Preset] = [
        Preset(
            name: "classic-keyboard",
            description: "Hold ⌥ Tab and release to switch. Minimal and fast, with trackpad swipe and mouse hover off.",
            values: [
                ("enableWindowSwitcher", "true"),
                ("preventSwitcherHide", "false"),
                ("pressShortcutAgainToCloseSwitcher", "false"),
                ("enableTrackpadSwitcherSwipe", "false"),
                ("enableTrackpadSwipeDownToDismiss", "false"),
                ("enableWindowSwitcherSearch", "true"),
                ("searchBarDisplayMode", "whenStayingOpen"),
                ("focusSearchOnWindowSwitcherOpen", "false"),
                ("enableMouseHoverInSwitcher", "false"),
            ]
        ),
        Preset(
            name: "hybrid",
            description: "Fast hold-and-release ⌥ Tab on keyboard; trackpad swipe or mouse click stays open with Search ready.",
            values: [
                ("enableWindowSwitcher", "true"),
                ("preventSwitcherHide", "false"),
                ("pressShortcutAgainToCloseSwitcher", "false"),
                ("enableTrackpadSwitcherSwipe", "true"),
                ("enableTrackpadSwipeDownToDismiss", "true"),
                ("trackpadSwitcherSwipeFingers", "3"),
                ("trackpadSwitcherSwipeDirection", "vertical"),
                ("trackpadSwipeStaysOpen", "true"),
                ("enableWindowSwitcherSearch", "true"),
                ("searchBarDisplayMode", "whenStayingOpen"),
                ("focusSearchOnWindowSwitcherOpen", "true"),
                ("enableMouseHoverInSwitcher", "true"),
            ]
        ),
        Preset(
            name: "stay-open",
            description: "Tap once to open, type to filter windows or launch apps, or click to pick. Pressing the shortcut again closes it.",
            values: [
                ("enableWindowSwitcher", "true"),
                ("preventSwitcherHide", "true"),
                ("pressShortcutAgainToCloseSwitcher", "true"),
                ("enableTrackpadSwitcherSwipe", "true"),
                ("enableTrackpadSwipeDownToDismiss", "true"),
                ("trackpadSwitcherSwipeFingers", "3"),
                ("trackpadSwitcherSwipeDirection", "vertical"),
                ("trackpadSwipeStaysOpen", "true"),
                ("enableWindowSwitcherSearch", "true"),
                ("searchBarDisplayMode", "whenStayingOpen"),
                ("focusSearchOnWindowSwitcherOpen", "true"),
                ("enableMouseHoverInSwitcher", "true"),
            ]
        ),
        // Legacy aliases preserved for backwards compatibility with existing scripts and dotfiles.
        Preset(
            name: "trackpad-sticky",
            description: "Three-finger swipe up opens the switcher and it stays open until you click a window or swipe down.",
            values: trackpadPresetValues(sticky: true)
        ),
        Preset(
            name: "trackpad-classic",
            description: "Three-finger swipe up opens the switcher; slide to choose and lift your fingers to switch.",
            values: trackpadPresetValues(sticky: false)
        ),
        Preset(
            name: "mouse-1click",
            description: "One press of a mouse button mapped to the shortcut opens the switcher and keeps it open; hover and click to pick a window, or press the button again to close it.",
            values: [
                ("enableWindowSwitcher", "true"),
                ("preventSwitcherHide", "true"),
                ("enableMouseHoverInSwitcher", "true"),
                ("pressShortcutAgainToCloseSwitcher", "true"),
            ]
        ),
    ]

    private static func trackpadPresetValues(sticky: Bool) -> [(key: String, rawValue: String)] {
        [
            ("enableWindowSwitcher", "true"),
            ("enableTrackpadSwitcherSwipe", "true"),
            ("enableTrackpadSwipeDownToDismiss", "true"),
            ("trackpadSwitcherSwipeFingers", "3"),
            ("trackpadSwitcherSwipeDirection", "vertical"),
            ("trackpadSwipeStaysOpen", String(sticky)),
            ("preventSwitcherHide", String(sticky)),
        ]
    }

    private static func bool(_ key: Defaults.Key<Bool>, _ description: String) -> Setting {
        Setting(key: key.name, kind: .bool, defaultValue: .bool(key.defaultValue), description: description)
    }

    private static func double(_ key: Defaults.Key<CGFloat>, _ range: ClosedRange<Double>, _ description: String) -> Setting {
        Setting(key: key.name, kind: .double(range), defaultValue: .double(Double(key.defaultValue)), description: description)
    }

    private static func color(_ key: Defaults.Key<Color?>, _ description: String) -> Setting {
        Setting(key: key.name, kind: .color, defaultValue: .null, description: description)
    }

    private static func choice<T>(_ key: Defaults.Key<T>, _ description: String) -> Setting
        where T: RawRepresentable & CaseIterable, T.RawValue == String
    {
        Setting(
            key: key.name,
            kind: .choice(T.allCases.map(\.rawValue)),
            defaultValue: .string(key.defaultValue.rawValue),
            description: description
        )
    }

    // MARK: - Reading

    static func setting(for key: String) throws -> Setting {
        guard let setting = settings.first(where: { $0.key == key }) else {
            throw RegistryError.unknownKey(key)
        }
        return setting
    }

    /// The stored value, or the default when nothing valid is stored (which is what the app uses).
    func currentValue(of setting: Setting) -> Value {
        if setting.key == Defaults.Keys.searchBarDisplayMode.name,
           let enabled = defaults.object(forKey: Defaults.Keys.enableWindowSwitcherSearch.name) as? Bool,
           !enabled
        {
            return .string(SearchBarDisplayMode.off.rawValue)
        }
        if setting.key == Defaults.Keys.spaceBadgeDisplayMode.name,
           defaults.object(forKey: Defaults.Keys.spaceBadgeDisplayMode.name) == nil,
           let legacyShowSpace = defaults.object(forKey: Defaults.Keys.showSpaceNumber.name) as? Bool
        {
            return .string((legacyShowSpace ? SpaceBadgeDisplayMode.allDesktops : .off).rawValue)
        }
        guard let stored = defaults.object(forKey: setting.key) else { return setting.defaultValue }
        switch setting.kind {
        case .bool:
            return (stored as? Bool).map(Value.bool) ?? setting.defaultValue
        case .intChoice, .intRange:
            return (stored as? Int).map(Value.int) ?? setting.defaultValue
        case .double:
            return (stored as? Double).map(Value.double) ?? setting.defaultValue
        case let .choice(allowed):
            guard let string = stored as? String, allowed.contains(string) else { return setting.defaultValue }
            return .string(string)
        case .color:
            return Color.bridge.deserialize(stored).flatMap(Self.hex).map(Value.string) ?? setting.defaultValue
        case let .choiceSet(allowed):
            guard let strings = stored as? [String] else { return setting.defaultValue }
            return .string(Self.canonicalList(strings, allowed: allowed))
        }
    }

    func get(key: String) throws -> [String: Any] {
        try describe(Self.setting(for: key))
    }

    func list() -> [[String: Any]] {
        Self.settings.map(describe)
    }

    /// Everything known about one setting, ready for JSON.
    func describe(_ setting: Setting) -> [String: Any] {
        let current = currentValue(of: setting)
        var info: [String: Any] = [
            "key": setting.key,
            "type": setting.kind.typeName,
            "description": setting.description,
            "defaultValue": setting.defaultValue.object,
            "currentValue": current.object,
            "isDefault": current == setting.defaultValue,
        ]
        switch setting.kind {
        case .bool:
            break
        case let .intChoice(values):
            info["allowedValues"] = values
        case let .intRange(range):
            info["min"] = range.lowerBound
            info["max"] = range.upperBound
        case let .double(range):
            info["min"] = range.lowerBound
            info["max"] = range.upperBound
        case let .choice(values):
            info["allowedValues"] = values
        case .color:
            info["format"] = setting.kind.constraint
        case let .choiceSet(values):
            info["allowedValues"] = values
        }
        return info
    }

    static func describe(_ preset: Preset) -> [String: Any] {
        [
            "name": preset.name,
            "description": preset.description,
            "settings": Dictionary(uniqueKeysWithValues: preset.values.map { ($0.key, $0.rawValue) }),
        ]
    }

    // MARK: - Writing

    /// Checks `rawValue` against the setting's type and constraints without writing anything.
    static func validate(key: String, rawValue: String) throws -> (setting: Setting, value: Value) {
        let setting = try setting(for: key)
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let expected = setting.kind.constraint

        switch setting.kind {
        case .bool:
            switch trimmed.lowercased() {
            case "true", "yes", "on", "1": return (setting, .bool(true))
            case "false", "no", "off", "0": return (setting, .bool(false))
            default: throw RegistryError.invalidType(key: key, rawValue: rawValue, expected: expected)
            }
        case let .intChoice(values):
            guard let number = Int(trimmed) else {
                throw RegistryError.invalidType(key: key, rawValue: rawValue, expected: "an integer (\(expected))")
            }
            guard values.contains(number) else {
                throw RegistryError.outOfRange(key: key, rawValue: rawValue, expected: expected)
            }
            return (setting, .int(number))
        case let .intRange(range):
            guard let number = Int(trimmed) else {
                throw RegistryError.invalidType(key: key, rawValue: rawValue, expected: "an integer (\(expected))")
            }
            guard range.contains(number) else {
                throw RegistryError.outOfRange(key: key, rawValue: rawValue, expected: expected)
            }
            return (setting, .int(number))
        case let .double(range):
            guard let number = Double(trimmed), number.isFinite else {
                throw RegistryError.invalidType(key: key, rawValue: rawValue, expected: "a number (\(expected))")
            }
            guard range.contains(number) else {
                throw RegistryError.outOfRange(key: key, rawValue: rawValue, expected: expected)
            }
            return (setting, .double(number))
        case let .choice(values):
            guard values.contains(trimmed) else {
                throw RegistryError.invalidEnumValue(key: key, rawValue: rawValue, expected: expected)
            }
            return (setting, .string(trimmed))
        case .color:
            if ["none", "default", "system"].contains(trimmed.lowercased()) { return (setting, .null) }
            guard let hex = normalizedHex(trimmed) else {
                throw RegistryError.invalidType(key: key, rawValue: rawValue, expected: "a hex color (\(expected))")
            }
            return (setting, .string(hex))
        case let .choiceSet(allowed):
            if ["none", ""].contains(trimmed.lowercased()) { return (setting, .string("none")) }
            let items = trimmed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if let invalid = items.first(where: { !allowed.contains($0) }) {
                throw RegistryError.invalidEnumValue(key: key, rawValue: invalid, expected: allowed.joined(separator: " | "))
            }
            return (setting, .string(Self.canonicalList(items, allowed: allowed)))
        }
    }

    @discardableResult
    func set(key: String, rawValue: String) throws -> [String: Any] {
        let (setting, value) = try Self.validate(key: key, rawValue: rawValue)
        write(value, for: setting)
        return describe(setting)
    }

    /// Stores a validated value the way the app's `Defaults` key reads it.
    private func write(_ value: Value, for setting: Setting) {
        switch (setting.kind, value) {
        case (_, .null):
            defaults.removeObject(forKey: setting.key)
        case let (.color, .string(hex)):
            guard let color = Self.color(hex: hex), let stored = Color.bridge.serialize(color) else { return }
            defaults.set(stored, forKey: setting.key)
        case let (.choiceSet, .string(list)):
            // Stored the way `Defaults` stores a set of string enums: an array of raw values.
            defaults.set(list == "none" ? [String]() : list.split(separator: ",").map(String.init), forKey: setting.key)
        default:
            defaults.set(value.object, forKey: setting.key)
        }
        keepAspectRatio(after: setting, value: value)
        syncSearchSettings(after: setting, value: value)
        syncSpaceBadgeSettings(after: setting, value: value)
    }

    /// Keeps legacy `showSpaceNumber` boolean synchronized when `spaceBadgeDisplayMode` changes.
    private func syncSpaceBadgeSettings(after setting: Setting, value: Value) {
        if setting.key == Defaults.Keys.spaceBadgeDisplayMode.name, case let .string(raw) = value {
            defaults.set(raw != SpaceBadgeDisplayMode.off.rawValue, forKey: Defaults.Keys.showSpaceNumber.name)
        }
    }

    /// Keeps `searchBarDisplayMode` and the legacy `enableWindowSwitcherSearch` boolean in sync
    /// regardless of which key was written.
    private func syncSearchSettings(after setting: Setting, value: Value) {
        switch (setting.key, value) {
        case let (Defaults.Keys.searchBarDisplayMode.name, .string(raw)):
            defaults.set(raw != SearchBarDisplayMode.off.rawValue, forKey: Defaults.Keys.enableWindowSwitcherSearch.name)
        case let (Defaults.Keys.enableWindowSwitcherSearch.name, .bool(enabled)):
            if !enabled {
                defaults.set(SearchBarDisplayMode.off.rawValue, forKey: Defaults.Keys.searchBarDisplayMode.name)
            } else if defaults.object(forKey: Defaults.Keys.searchBarDisplayMode.name) as? String == SearchBarDisplayMode.off.rawValue {
                defaults.set(SearchBarDisplayMode.whenStayingOpen.rawValue, forKey: Defaults.Keys.searchBarDisplayMode.name)
            }
        default:
            break
        }
    }

    /// Mirrors Settings → Appearance: with the aspect ratio locked, changing the thumbnail width
    /// also changes its height, and the other way around.
    private func keepAspectRatio(after setting: Setting, value: Value) {
        guard case let .double(number) = value,
              let lock = Self.settings.first(where: { $0.key == Defaults.Keys.lockAspectRatio.name }),
              currentValue(of: lock) == .bool(true)
        else { return }
        switch setting.key {
        case Defaults.Keys.previewWidth.name:
            defaults.set(number / Self.lockedAspectRatio, forKey: Defaults.Keys.previewHeight.name)
        case Defaults.Keys.previewHeight.name:
            defaults.set(number * Self.lockedAspectRatio, forKey: Defaults.Keys.previewWidth.name)
        default:
            break
        }
    }

    // MARK: - Colors

    /// `#RGB`, `#RRGGBB` or `#RRGGBBAA`, with or without `#`, as uppercase `#RRGGBB`, or
    /// `#RRGGBBAA` when the color isn't opaque. Nil when it isn't a hex color.
    static func normalizedHex(_ text: String) -> String? {
        var digits = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard digits.allSatisfy(\.isHexDigit) else { return nil }
        switch digits.count {
        case 3: digits = digits.map { "\($0)\($0)" }.joined()
        case 6: break
        case 8 where digits.uppercased().hasSuffix("FF"): digits = String(digits.prefix(6))
        case 8: break
        default: return nil
        }
        return "#" + digits.uppercased()
    }

    /// The sRGB color of a normalized hex string.
    static func color(hex: String) -> Color? {
        guard let normalized = normalizedHex(hex), let value = UInt64(normalized.dropFirst(), radix: 16) else { return nil }
        let hasAlpha = normalized.count == 9
        let rgb = hasAlpha ? value >> 8 : value
        func channel(_ shift: UInt64) -> Double { Double((rgb >> shift) & 0xFF) / 255 }
        return Color(
            .sRGB,
            red: channel(16),
            green: channel(8),
            blue: channel(0),
            opacity: hasAlpha ? Double(value & 0xFF) / 255 : 1
        )
    }

    /// A color as normalized hex in sRGB, whatever color space it was stored in.
    static func hex(_ color: Color) -> String? {
        guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ component: CGFloat) -> String {
            String(format: "%02X", Int((min(max(component, 0), 1) * 255).rounded()))
        }
        let alpha = srgb.alphaComponent < 1 ? byte(srgb.alphaComponent) : ""
        return normalizedHex("#" + byte(srgb.redComponent) + byte(srgb.greenComponent) + byte(srgb.blueComponent) + alpha)
    }

    /// Restores one setting to its default, or every setting when `key` is nil.
    @discardableResult
    func reset(key: String? = nil) throws -> [[String: Any]] {
        let targets = try key.map { try [Self.setting(for: $0)] } ?? Self.settings
        for setting in targets {
            defaults.removeObject(forKey: setting.key)
            if key != nil, setting.key == Defaults.Keys.searchBarDisplayMode.name,
               defaults.object(forKey: Defaults.Keys.enableWindowSwitcherSearch.name) as? Bool == false
            {
                defaults.removeObject(forKey: Defaults.Keys.enableWindowSwitcherSearch.name)
            } else if key != nil, setting.key == Defaults.Keys.enableWindowSwitcherSearch.name,
                      defaults.object(forKey: Defaults.Keys.searchBarDisplayMode.name) as? String == SearchBarDisplayMode.off.rawValue
            {
                defaults.removeObject(forKey: Defaults.Keys.searchBarDisplayMode.name)
            } else if key != nil, setting.key == Defaults.Keys.spaceBadgeDisplayMode.name {
                defaults.removeObject(forKey: Defaults.Keys.showSpaceNumber.name)
            }
        }
        return targets.map(describe)
    }

    /// Applies every value of a preset, or none of them if any value fails validation.
    @discardableResult
    func applyPreset(name: String) throws -> [[String: Any]] {
        guard let preset = Self.presets.first(where: { $0.name == name }) else {
            throw RegistryError.unknownPreset(name)
        }
        return try apply(preset)
    }

    @discardableResult
    func apply(_ preset: Preset) throws -> [[String: Any]] {
        let validated = try preset.values.map { try Self.validate(key: $0.key, rawValue: $0.rawValue) }
        for (setting, value) in validated {
            write(value, for: setting)
        }
        return validated.map { describe($0.setting) }
    }
}
