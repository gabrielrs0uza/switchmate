import AppKit
import Defaults
import Foundation
@testable import SwitchMate
import SwiftUI
import Testing

struct SwitchMateCLITests {
    private typealias Registry = SwitchMateCLIRegistry

    /// Preferences that live in memory only: nothing is read from or written to disk, and the
    /// app's registered defaults (shared by every `UserDefaults` in the process) can't leak in.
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

    /// Scratch preferences and a context whose side effects are recorded instead of performed,
    /// so nothing here touches the real preferences or the running app.
    private final class Sandbox {
        let defaults = InMemoryDefaults()
        var runningPID: Int32? = 4242
        private(set) var posts: [(name: Notification.Name, object: String?)] = []

        var registry: Registry { Registry(defaults: defaults) }

        /// What was actually written.
        func stored(_ key: String) -> Any? {
            defaults.storage[key]
        }

        var context: SwitchMateCLI.Context {
            SwitchMateCLI.Context(
                registry: registry,
                version: "9.8.7",
                build: "42",
                bundleID: "dev.gabrielrsouza.SwitchMate",
                feedURL: "https://example.com/appcast.xml",
                runningPID: { [unowned self] in runningPID },
                permissions: { appIsRunning in
                    SwitchMateCLI.Permissions(accessibility: true, screenRecording: false, source: appIsRunning ? "app" : "cli")
                },
                post: { [unowned self] name, object in posts.append((name, object)) }
            )
        }

        func run(_ arguments: String...) -> SwitchMateCLI.Output {
            SwitchMateCLI.run(arguments, context: context)
        }

    }

    private static func decode(_ json: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    private static let expectedKeys = [
        "enableWindowSwitcher", "preventSwitcherHide", "enableMouseHoverInSwitcher", "instantWindowSwitcher",
        "enableWindowSwitcherSearch", "searchBarDisplayMode", "showMissionControlButton", "launchAppsFromSearch", "focusSearchOnWindowSwitcherOpen",
        "enableTrackpadSwitcherSwipe", "enableTrackpadSwipeDownToDismiss", "trackpadSwipeUpAgainForMissionControl", "trackpadSwipeStaysOpen",
        "trackpadSwitcherSwipeFingers", "trackpadSwitcherSwipeDirection",
        "trackpadSwitcherSwipeSensitivity", "enableSwitcherHaptics", "switcherHapticsStrength",
        "showWindowsFromCurrentSpaceOnlyInSwitcher", "showWindowsFromCurrentMonitorOnlyInSwitcher", "spaceBadgeDisplayMode",
        "showWindowlessAppsInSwitcher", "includeHiddenWindowsInSwitcher", "useClassicWindowOrdering",
        "windowSwitcherCompactThreshold", "middleClickAction", "pressShortcutAgainToCloseSwitcher",
        "switcherMouseTriggerButton", "showMenuBarIcon",
        // Layout and previews
        "windowSwitcherLayout", "disableImagePreview", "compactListWidth", "previewWidth", "previewHeight", "lockAspectRatio",
        "allowDynamicImageSizing", "showAnimations",
        // Appearance
        "appAppearanceMode", "uniformCardRadius", "previewCornerRadius", "globalPaddingMultiplier",
        "unselectedContentOpacity", "showActiveWindowBorder", "hidePreviewCardBackground", "hideHoverContainerBackground",
        // Colors
        "hoverHighlightColor", "selectionOpacity", "customBackgroundColor", "useOpaquePreviewBackground",
        "dockPreviewBackgroundOpacity",
        // Background and glass
        "dockBackgroundStyle", "dockBackgroundMaterial", "dockLiquidGlassFlavor", "dockGlassRefraction",
        "dockGlassOpacity", "dockGlassBlurRadius", "dockGlassSaturation", "dockGlassVariant",
        "dockBackgroundTintOpacity", "dockBackgroundBorderOpacity", "dockBackgroundBorderWidth",
        "showPreviewShadow", "previewShadowRadius", "previewShadowOpacity",
        // Window buttons, highlight and app icons
        "switcherTrafficLightButtonsVisibility", "switcherEnabledTrafficLightButtons", "switcherUseMonochromeTrafficLights",
        "switcherDisableDockStyleTrafficLights", "trafficLightButtonScale", "windowSwitcherControlPosition",
        "selectionBorderWidth", "switcherAppIconScale", "switcherAppIconSize", "switcherShowAppName",
    ]

    // MARK: Registry schema

    @Test func schemaCoversEverySettingOnce() {
        #expect(Registry.settings.map(\.key) == Self.expectedKeys)
        #expect(Set(Registry.settings.map(\.key)).count == Registry.settings.count)
    }

    @Test func everySettingIsDescribedAndItsDefaultIsValid() throws {
        let registry = Sandbox().registry
        for setting in Registry.settings {
            #expect(!setting.description.isEmpty)
            #expect(try Registry.validate(key: setting.key, rawValue: setting.defaultValue.text).value == setting.defaultValue)

            let info = registry.describe(setting)
            #expect(info["key"] as? String == setting.key)
            #expect(info["type"] as? String == setting.kind.typeName)
            #expect(info["description"] as? String == setting.description)
            #expect(info["defaultValue"] != nil)
            #expect(info["currentValue"] != nil)
            #expect(info["isDefault"] as? Bool == true)
        }
    }

    @Test func schemaCarriesTheConstraintsOfEachType() throws {
        let registry = Sandbox().registry

        let fingers = try registry.get(key: "trackpadSwitcherSwipeFingers")
        #expect(fingers["type"] as? String == "int")
        #expect(fingers["allowedValues"] as? [Int] == [3, 4])
        #expect(fingers["defaultValue"] as? Int == 3)

        let sensitivity = try registry.get(key: "trackpadSwitcherSwipeSensitivity")
        #expect(sensitivity["type"] as? String == "double")
        #expect(sensitivity["min"] as? Double == 0.5)
        #expect(sensitivity["max"] as? Double == 2.0)
        #expect(sensitivity["defaultValue"] as? Double == 1.5)

        let threshold = try registry.get(key: "windowSwitcherCompactThreshold")
        #expect(threshold["min"] as? Int == 0)
        #expect(threshold["max"] as? Int == 50)

        #expect(try registry.get(key: "trackpadSwitcherSwipeDirection")["allowedValues"] as? [String] == ["horizontal", "vertical"])
        #expect(try registry.get(key: "switcherHapticsStrength")["allowedValues"] as? [String] == ["light", "medium", "strong"])
        #expect(try registry.get(key: "middleClickAction")["allowedValues"] as? [String] == WindowAction.allCases.map(\.rawValue))
        #expect(try registry.get(key: "middleClickAction")["defaultValue"] as? String == "close")
        #expect(try registry.get(key: "enableWindowSwitcher")["type"] as? String == "bool")
    }

    @Test func windowButtonsAreASetStoredLikeTheApp() throws {
        let sandbox = Sandbox()
        let registry = sandbox.registry
        let key = "switcherEnabledTrafficLightButtons"

        let info = try registry.get(key: key)
        #expect(info["type"] as? String == "set")
        #expect(info["defaultValue"] as? String == "quit,close,minimize,toggleFullScreen")
        #expect(info["allowedValues"] as? [String] == Registry.windowButtonActions.map(\.rawValue))

        // Written in any order with spaces, stored in drawing order as the raw values `Defaults` reads.
        try registry.set(key: key, rawValue: " minimize , close ")
        #expect(sandbox.stored(key) as? [String] == ["close", "minimize"])
        // A private key name, so the read can't touch the app's own key.
        let probe = Defaults.Key<Set<WindowAction>>("cliTestWindowButtons", default: [], suite: sandbox.defaults)
        sandbox.defaults.set(sandbox.stored(key), forKey: probe.name)
        #expect(Defaults[probe] == [.close, .minimize])
        #expect(registry.currentValue(of: try Registry.setting(for: key)) == .string("close,minimize"))

        try registry.set(key: key, rawValue: "none")
        #expect(sandbox.stored(key) as? [String] == [])
        #expect(registry.currentValue(of: try Registry.setting(for: key)) == .string("none"))

        #expect(throws: Registry.RegistryError.invalidEnumValue(key: key, rawValue: "explode", expected: Registry.windowButtonActions.map(\.rawValue).joined(separator: " | "))) {
            try registry.set(key: key, rawValue: "close,explode")
        }
        #expect(sandbox.stored(key) as? [String] == [], "A rejected list writes nothing")
    }

    @Test func windowButtonVisibilityIncludesHoverOnly() throws {
        let values = try Sandbox().registry.get(key: "switcherTrafficLightButtonsVisibility")["allowedValues"] as? [String]
        #expect(values?.contains("hiddenUntilHover") == true)
    }

    // MARK: Registry get and set

    @Test func setsAndGetsABool() throws {
        let sandbox = Sandbox()
        #expect(try sandbox.registry.get(key: "preventSwitcherHide")["currentValue"] as? Bool == false)

        let updated = try sandbox.registry.set(key: "preventSwitcherHide", rawValue: "true")
        #expect(updated["currentValue"] as? Bool == true)
        #expect(updated["isDefault"] as? Bool == false)
        #expect(sandbox.stored("preventSwitcherHide") as? Bool == true)

        for (rawValue, expected) in [("off", false), ("YES", true), ("0", false), ("1", true), ("False", false)] {
            #expect(try sandbox.registry.set(key: "preventSwitcherHide", rawValue: rawValue)["currentValue"] as? Bool == expected)
        }
    }

    @Test func launchingAppsFromSearchIsOnByDefaultAndCanBeTurnedOff() throws {
        let sandbox = Sandbox()
        let info = try sandbox.registry.get(key: "launchAppsFromSearch")
        #expect(info["type"] as? String == "bool")
        #expect(info["defaultValue"] as? Bool == true)
        #expect(info["currentValue"] as? Bool == true)

        let updated = try sandbox.registry.set(key: "launchAppsFromSearch", rawValue: "off")
        #expect(updated["currentValue"] as? Bool == false)
        #expect(updated["isDefault"] as? Bool == false)
        #expect(sandbox.stored("launchAppsFromSearch") as? Bool == false)
    }

    @Test func setsAndGetsAnInt() throws {
        let sandbox = Sandbox()
        #expect(try sandbox.registry.set(key: "trackpadSwitcherSwipeFingers", rawValue: "4")["currentValue"] as? Int == 4)
        #expect(sandbox.stored("trackpadSwitcherSwipeFingers") as? Int == 4)
        #expect(try sandbox.registry.set(key: "windowSwitcherCompactThreshold", rawValue: "50")["currentValue"] as? Int == 50)
        #expect(try sandbox.registry.get(key: "windowSwitcherCompactThreshold")["currentValue"] as? Int == 50)
    }

    @Test func setsAndGetsADouble() throws {
        let sandbox = Sandbox()
        #expect(try sandbox.registry.set(key: "trackpadSwitcherSwipeSensitivity", rawValue: "0.8")["currentValue"] as? Double == 0.8)
        #expect(sandbox.stored("trackpadSwitcherSwipeSensitivity") as? Double == 0.8)
        // The bounds themselves are valid, and an integer literal is a valid number.
        #expect(try sandbox.registry.set(key: "trackpadSwitcherSwipeSensitivity", rawValue: "0.5")["currentValue"] as? Double == 0.5)
        #expect(try sandbox.registry.set(key: "trackpadSwitcherSwipeSensitivity", rawValue: "2")["currentValue"] as? Double == 2.0)
    }

    @Test func setsAndGetsAnEnumAsItsRawValue() throws {
        let sandbox = Sandbox()
        #expect(try sandbox.registry.set(key: "trackpadSwitcherSwipeDirection", rawValue: "horizontal")["currentValue"] as? String == "horizontal")
        #expect(TrackpadSwipeDirection(rawValue: sandbox.stored("trackpadSwitcherSwipeDirection") as? String ?? "") == .horizontal)

        try sandbox.registry.set(key: "switcherHapticsStrength", rawValue: "strong")
        #expect(SwitcherHapticsStrength(rawValue: sandbox.stored("switcherHapticsStrength") as? String ?? "") == .strong)

        try sandbox.registry.set(key: "middleClickAction", rawValue: "minimize")
        #expect(WindowAction(rawValue: sandbox.stored("middleClickAction") as? String ?? "") == .minimize)
    }

    @Test func storedValuesOfTheWrongTypeReadAsTheDefault() throws {
        let sandbox = Sandbox()
        sandbox.defaults.storage["trackpadSwitcherSwipeDirection"] = "sideways"
        sandbox.defaults.storage["trackpadSwitcherSwipeFingers"] = "many"
        #expect(try sandbox.registry.get(key: "trackpadSwitcherSwipeDirection")["currentValue"] as? String == "vertical")
        #expect(try sandbox.registry.get(key: "trackpadSwitcherSwipeFingers")["currentValue"] as? Int == 3)
    }

    // MARK: Registry validation

    @Test func rejectsUnknownKeys() throws {
        let registry = Sandbox().registry
        #expect(throws: Registry.RegistryError.unknownKey("nope")) { try registry.set(key: "nope", rawValue: "true") }
        #expect(throws: Registry.RegistryError.unknownKey("nope")) { try registry.get(key: "nope") }
        #expect(throws: Registry.RegistryError.unknownKey("nope")) { try registry.reset(key: "nope") }
        // Real app settings that the CLI doesn't expose stay out of reach.
        #expect(throws: Registry.RegistryError.unknownKey("launched")) { try registry.set(key: "launched", rawValue: "false") }
    }

    @Test func rejectsInvalidValuesWithoutWritingThem() throws {
        let sandbox = Sandbox()
        let invalid: [(key: String, rawValue: String, code: String)] = [
            ("enableWindowSwitcher", "maybe", "invalid_type"),
            ("trackpadSwitcherSwipeFingers", "5", "out_of_range"),
            ("trackpadSwitcherSwipeFingers", "2", "out_of_range"),
            ("trackpadSwitcherSwipeFingers", "three", "invalid_type"),
            ("trackpadSwitcherSwipeFingers", "3.5", "invalid_type"),
            ("trackpadSwitcherSwipeSensitivity", "2.1", "out_of_range"),
            ("trackpadSwitcherSwipeSensitivity", "0.49", "out_of_range"),
            ("trackpadSwitcherSwipeSensitivity", "fast", "invalid_type"),
            ("trackpadSwitcherSwipeSensitivity", "nan", "invalid_type"),
            ("windowSwitcherCompactThreshold", "-1", "out_of_range"),
            ("windowSwitcherCompactThreshold", "51", "out_of_range"),
            ("trackpadSwitcherSwipeDirection", "diagonal", "invalid_enum_value"),
            ("switcherHapticsStrength", "Strong", "invalid_enum_value"),
            ("middleClickAction", "explode", "invalid_enum_value"),
            ("windowSwitcherLayout", "grid", "invalid_enum_value"),
            ("windowSwitcherLayout", "AppIcons", "invalid_enum_value"),
            ("previewCornerRadius", "41", "out_of_range"),
            ("previewCornerRadius", "-1", "out_of_range"),
            ("previewWidth", "99", "out_of_range"),
            ("previewWidth", "wide", "invalid_type"),
            ("dockGlassOpacity", "1.5", "out_of_range"),
            ("dockGlassVariant", "21", "out_of_range"),
            ("hoverHighlightColor", "blue", "invalid_type"),
            ("hoverHighlightColor", "#12345", "invalid_type"),
            ("hoverHighlightColor", "#GGGGGG", "invalid_type"),
            ("customBackgroundColor", "rgb(1,2,3)", "invalid_type"),
        ]
        for (key, rawValue, code) in invalid {
            do {
                try sandbox.registry.set(key: key, rawValue: rawValue)
                Issue.record("\(key) accepted '\(rawValue)'")
            } catch let error as Registry.RegistryError {
                #expect(error.code == code, "\(key)=\(rawValue)")
                #expect(error.message.contains(key))
                #expect(error.message.contains(rawValue))
            }
            #expect(sandbox.stored(key) == nil)
        }
    }

    @Test func resetRestoresOneSettingOrAllOfThem() throws {
        let sandbox = Sandbox()
        try sandbox.registry.set(key: "trackpadSwitcherSwipeFingers", rawValue: "4")
        try sandbox.registry.set(key: "switcherHapticsStrength", rawValue: "light")
        sandbox.defaults.storage["launched"] = true

        let single = try sandbox.registry.reset(key: "trackpadSwitcherSwipeFingers")
        #expect(single.count == 1)
        #expect(single.first?["currentValue"] as? Int == 3)
        #expect(try sandbox.registry.get(key: "switcherHapticsStrength")["currentValue"] as? String == "light")

        #expect(try sandbox.registry.reset().count == Registry.settings.count)
        #expect(sandbox.registry.list().allSatisfy { $0["isDefault"] as? Bool == true })
        // Settings outside the schema are left alone.
        #expect(sandbox.stored("launched") as? Bool == true)
    }

    // MARK: Layout, appearance and colors

    @Test func layoutAndAppearanceSettingsCarryTheirConstraints() throws {
        let registry = Sandbox().registry

        let layout = try registry.get(key: "windowSwitcherLayout")
        #expect(layout["type"] as? String == "enum")
        #expect(layout["allowedValues"] as? [String] == ["thumbnails", "compactList", "appIcons"])
        #expect(layout["defaultValue"] as? String == "thumbnails")

        let radius = try registry.get(key: "previewCornerRadius")
        #expect(radius["type"] as? String == "double")
        #expect(radius["min"] as? Double == 0)
        #expect(radius["max"] as? Double == 40)
        #expect(radius["defaultValue"] as? Double == 20)

        let width = try registry.get(key: "previewWidth")
        #expect(width["min"] as? Double == 100)
        #expect(width["max"] as? Double == 600)
        #expect(width["defaultValue"] as? Double == 300)

        #expect(try registry.get(key: "disableImagePreview")["type"] as? String == "bool")
        #expect(try registry.get(key: "showAnimations")["defaultValue"] as? Bool == true)
        #expect(try registry.get(key: "dockBackgroundStyle")["allowedValues"] as? [String] == ["liquidGlass", "frostedMaterial", "clear"])
        #expect(try registry.get(key: "appAppearanceMode")["allowedValues"] as? [String] == ["system", "light", "dark"])

        let color = try registry.get(key: "hoverHighlightColor")
        #expect(color["type"] as? String == "color")
        #expect(color["defaultValue"] is NSNull)
        #expect(color["currentValue"] is NSNull)
        #expect(color["format"] as? String == "#RRGGBB | #RRGGBBAA | none")
        #expect(color["isDefault"] as? Bool == true)
    }

    @Test func setsTheSwitcherLayout() throws {
        let sandbox = Sandbox()
        for layout in WindowSwitcherLayout.allCases {
            #expect(try sandbox.registry.set(key: "windowSwitcherLayout", rawValue: layout.rawValue)["currentValue"] as? String == layout.rawValue)
            #expect(WindowSwitcherLayout(rawValue: sandbox.stored("windowSwitcherLayout") as? String ?? "") == layout)
        }
    }

    @Test func setsColorsAsHexAndStoresThemTheWayTheAppReadsThem() throws {
        let sandbox = Sandbox()

        let updated = try sandbox.registry.set(key: "hoverHighlightColor", rawValue: "#FFD426")
        #expect(updated["currentValue"] as? String == "#FFD426")
        #expect(updated["isDefault"] as? Bool == false)
        // Stored through Defaults' own Color bridge, so `Defaults[.hoverHighlightColor]` reads it back.
        let stored = try #require(Color.bridge.deserialize(sandbox.stored("hoverHighlightColor")))
        #expect(Registry.hex(stored) == "#FFD426")

        let inputs: [(rawValue: String, expected: String)] = [
            ("#3b82f6", "#3B82F6"),
            ("3B82F6", "#3B82F6"),
            ("#fff", "#FFFFFF"),
            (" #1E1E1E ", "#1E1E1E"),
            ("#3B82F680", "#3B82F680"),
            ("#3B82F6FF", "#3B82F6"),
        ]
        for (rawValue, expected) in inputs {
            #expect(try sandbox.registry.set(key: "customBackgroundColor", rawValue: rawValue)["currentValue"] as? String == expected, "\(rawValue)")
            #expect(try sandbox.registry.get(key: "customBackgroundColor")["currentValue"] as? String == expected)
        }

        let cleared = try sandbox.registry.set(key: "customBackgroundColor", rawValue: "none")
        #expect(cleared["currentValue"] is NSNull)
        #expect(cleared["isDefault"] as? Bool == true)
        #expect(sandbox.stored("customBackgroundColor") == nil)

        try sandbox.registry.reset(key: "hoverHighlightColor")
        #expect(sandbox.stored("hoverHighlightColor") == nil)
    }

    @Test func readsColorsPickedInSettingsInAnyColorSpace() throws {
        let sandbox = Sandbox()
        let picked = Color(nsColor: NSColor(srgbRed: 0.231, green: 0.510, blue: 0.965, alpha: 1).usingColorSpace(.displayP3)!)
        sandbox.defaults.storage["hoverHighlightColor"] = Color.bridge.serialize(picked)
        #expect(try sandbox.registry.get(key: "hoverHighlightColor")["currentValue"] as? String == "#3B82F6")

        sandbox.defaults.storage["hoverHighlightColor"] = "not a color"
        #expect(try sandbox.registry.get(key: "hoverHighlightColor")["currentValue"] is NSNull)
    }

    @Test func thePreviewSizeKeepsItsAspectRatioWhileLocked() throws {
        let sandbox = Sandbox()
        try sandbox.registry.set(key: "previewWidth", rawValue: "400")
        #expect(try sandbox.registry.get(key: "previewHeight")["currentValue"] as? Double == 250)

        try sandbox.registry.set(key: "previewHeight", rawValue: "200")
        #expect(try sandbox.registry.get(key: "previewWidth")["currentValue"] as? Double == 320)

        try sandbox.registry.set(key: "lockAspectRatio", rawValue: "false")
        try sandbox.registry.set(key: "previewWidth", rawValue: "500")
        #expect(try sandbox.registry.get(key: "previewHeight")["currentValue"] as? Double == 200)
    }

    @Test func colorCommandsPrintHexAndNoneAndListAsJSON() throws {
        let sandbox = Sandbox()
        #expect(sandbox.run("config", "get", "hoverHighlightColor").stdout == "none")
        #expect(sandbox.run("config", "set", "hoverHighlightColor", "#3B82F6") == SwitchMateCLI.Output(stdout: "hoverHighlightColor = #3B82F6"))
        #expect(sandbox.run("config", "set", "windowSwitcherLayout", "appIcons") == SwitchMateCLI.Output(stdout: "windowSwitcherLayout = appIcons"))
        #expect(sandbox.run("config", "reset", "hoverHighlightColor").stdout == "hoverHighlightColor = none (default)")

        let rejected = sandbox.run("config", "set", "hoverHighlightColor", "teal")
        #expect(rejected.exitCode == 1)
        #expect(rejected.stderr.contains("expected a hex color"))

        let list = try Self.decode(sandbox.run("config", "list", "--json").stdout)
        let settings = try #require(list["settings"] as? [[String: Any]])
        let color = try #require(settings.first { $0["key"] as? String == "customBackgroundColor" })
        #expect(color["defaultValue"] is NSNull)
        #expect(color["type"] as? String == "color")
        #expect(sandbox.run("config", "list").stdout.contains("#RRGGBB | #RRGGBBAA | none"))
        #expect(sandbox.run("help").stdout.contains("windowSwitcherLayout appIcons"))
    }

    // MARK: Presets

    @Test func presetsAreNamedDescribedAndValid() throws {
        #expect(Registry.presets.map(\.name) == [
            "classic-keyboard", "hybrid", "stay-open",
            "trackpad-sticky", "trackpad-classic", "mouse-1click",
        ])
        for preset in Registry.presets {
            #expect(!preset.description.isEmpty)
            #expect(!preset.values.isEmpty)
            for (key, rawValue) in preset.values {
                _ = try Registry.validate(key: key, rawValue: rawValue)
            }
        }
    }

    @Test func applyingAPresetWritesEveryValue() throws {
        let sandbox = Sandbox()
        sandbox.defaults.storage["enableTrackpadSwitcherSwipe"] = false
        sandbox.defaults.storage["trackpadSwitcherSwipeFingers"] = 4

        let applied = try sandbox.registry.applyPreset(name: "trackpad-sticky")
        #expect(applied.count == 7)
        #expect(sandbox.stored("enableTrackpadSwitcherSwipe") as? Bool == true)
        #expect(sandbox.stored("enableTrackpadSwipeDownToDismiss") as? Bool == true)
        #expect(sandbox.stored("trackpadSwitcherSwipeFingers") as? Int == 3)
        #expect(sandbox.stored("trackpadSwitcherSwipeDirection") as? String == "vertical")
        #expect(sandbox.stored("trackpadSwipeStaysOpen") as? Bool == true)
        #expect(sandbox.stored("preventSwitcherHide") as? Bool == true)

        try sandbox.registry.applyPreset(name: "trackpad-classic")
        #expect(sandbox.stored("trackpadSwipeStaysOpen") as? Bool == false)
        #expect(sandbox.stored("preventSwitcherHide") as? Bool == false)

        try sandbox.registry.applyPreset(name: "mouse-1click")
        #expect(sandbox.stored("preventSwitcherHide") as? Bool == true)
        #expect(sandbox.stored("enableMouseHoverInSwitcher") as? Bool == true)
        #expect(sandbox.stored("pressShortcutAgainToCloseSwitcher") as? Bool == true)

        try sandbox.registry.applyPreset(name: "classic-keyboard")
        #expect(sandbox.stored("preventSwitcherHide") as? Bool == false)
        #expect(sandbox.stored("enableTrackpadSwitcherSwipe") as? Bool == false)
        #expect(sandbox.stored("enableMouseHoverInSwitcher") as? Bool == false)
        #expect(sandbox.stored("focusSearchOnWindowSwitcherOpen") as? Bool == false)

        try sandbox.registry.applyPreset(name: "hybrid")
        #expect(sandbox.stored("preventSwitcherHide") as? Bool == false)
        #expect(sandbox.stored("trackpadSwipeStaysOpen") as? Bool == true)
        #expect(sandbox.stored("searchBarDisplayMode") as? String == "whenStayingOpen")
        #expect(sandbox.stored("focusSearchOnWindowSwitcherOpen") as? Bool == true)

        try sandbox.registry.applyPreset(name: "stay-open")
        #expect(sandbox.stored("preventSwitcherHide") as? Bool == true)
        #expect(sandbox.stored("pressShortcutAgainToCloseSwitcher") as? Bool == true)
        #expect(sandbox.stored("trackpadSwipeStaysOpen") as? Bool == true)
    }

    @Test func aPresetWithAnInvalidValueAppliesNothing() throws {
        let sandbox = Sandbox()
        let broken = Registry.Preset(name: "broken", description: "", values: [
            ("preventSwitcherHide", "true"),
            ("trackpadSwitcherSwipeFingers", "9"),
        ])
        #expect(throws: Registry.RegistryError.self) { try sandbox.registry.apply(broken) }
        #expect(sandbox.stored("preventSwitcherHide") == nil)
        #expect(throws: Registry.RegistryError.unknownPreset("nope")) { try sandbox.registry.applyPreset(name: "nope") }
    }

    // MARK: Command line

    @Test func wordsAndExplicitCLIFlagsEnterCLIMode() {
        for command in ["status", "config", "preset", "show", "hide", "help", "--help", "-h", "--version", "-v"] {
            #expect(SwitchMateCLI.isCLIInvocation([command]), "\(command)")
        }
        #expect(SwitchMateCLI.isCLIInvocation(["config", "list", "--json"]))

        #expect(!SwitchMateCLI.isCLIInvocation([]))
        #expect(!SwitchMateCLI.isCLIInvocation(["-psn_0_12345"]))
        #expect(!SwitchMateCLI.isCLIInvocation(["-NSDocumentRevisionsDebugMode", "YES"]))
        #expect(!SwitchMateCLI.isCLIInvocation(["-XCTest", "All", "status"]))
        #expect(!SwitchMateCLI.isCLIInvocation(["--json", "status"]))
        #expect(SwitchMateCLI.isCLIInvocation(["frobnicate"]))
    }

    @Test func theAppBundleIsFoundThroughASymlinkToItsExecutable() throws {
        let executable = try #require(Bundle.main.executableURL)
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("switchmate-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: executable)
        defer { try? FileManager.default.removeItem(at: link) }

        #expect(SwitchMateCLI.appBundle(executableURL: link)?.bundleIdentifier == Bundle.main.bundleIdentifier)
        #expect(SwitchMateCLI.appBundle(executableURL: executable)?.bundleIdentifier == Bundle.main.bundleIdentifier)
        #expect(SwitchMateCLI.appBundle(executableURL: URL(fileURLWithPath: "/usr/bin/true")) == nil)
        #expect(SwitchMateCLI.appBundle(executableURL: nil) == nil)
    }

    @Test func helpAndVersion() throws {
        let sandbox = Sandbox()
        for flag in ["help", "--help", "-h"] {
            let output = sandbox.run(flag)
            #expect(output.exitCode == 0)
            #expect(output.stdout.contains("switchmate config set <key> <value>") || output.stdout.contains("config set <key> <value>"))
        }
        #expect(sandbox.run("--version") == SwitchMateCLI.Output(stdout: "switchmate 9.8.7 (42)"))
        #expect(sandbox.run("-v").stdout == "switchmate 9.8.7 (42)")
        #expect(sandbox.posts.isEmpty)
    }

    @Test func statusReportsTheAppAndItsPermissions() throws {
        let sandbox = Sandbox()
        let status = try Self.decode(sandbox.run("status", "--json").stdout)
        #expect(status["version"] as? String == "9.8.7")
        #expect(status["build"] as? String == "42")
        #expect(status["bundleId"] as? String == "dev.gabrielrsouza.SwitchMate")
        #expect(status["running"] as? Bool == true)
        #expect(status["pid"] as? Int == 4242)
        #expect(status["accessibility"] as? Bool == true)
        #expect(status["screenRecording"] as? Bool == false)
        #expect(status["permissionsSource"] as? String == "app")
        #expect(status["feedURL"] as? String == "https://example.com/appcast.xml")
        #expect(sandbox.run("status").stdout.contains("yes (pid 4242)"))

        sandbox.runningPID = nil
        let stopped = try Self.decode(sandbox.run("status", "--json").stdout)
        #expect(stopped["running"] as? Bool == false)
        #expect(stopped["pid"] is NSNull)
        #expect(stopped["permissionsSource"] as? String == "cli")
        #expect(sandbox.run("status").stdout.contains("Running:           no"))
    }

    @Test func configCommandsReadWriteAndNotifyTheApp() throws {
        let sandbox = Sandbox()

        let list = try Self.decode(sandbox.run("config", "list", "--json").stdout)
        #expect((list["settings"] as? [[String: Any]])?.compactMap { $0["key"] as? String } == Self.expectedKeys)
        #expect(sandbox.run("config", "list").stdout.split(separator: "\n").count == Self.expectedKeys.count + 1)
        #expect(sandbox.run("config", "get", "trackpadSwitcherSwipeFingers") == SwitchMateCLI.Output(stdout: "3"))
        #expect(sandbox.run("config", "get", "enableWindowSwitcher").stdout == "true")
        #expect(sandbox.posts.isEmpty)

        #expect(sandbox.run("config", "set", "trackpadSwitcherSwipeFingers", "4") == SwitchMateCLI.Output(stdout: "trackpadSwitcherSwipeFingers = 4"))
        #expect(sandbox.posts.count == 1)
        #expect(sandbox.posts.last?.name == SwitchMateCLI.settingsDidChangeNotification)
        #expect(sandbox.posts.last?.object == nil)

        let set = try Self.decode(sandbox.run("config", "set", "enableSwitcherHaptics", "false", "--json").stdout)
        #expect(set["ok"] as? Bool == true)
        #expect((set["setting"] as? [String: Any])?["currentValue"] as? Bool == false)
        let got = try Self.decode(sandbox.run("config", "get", "trackpadSwitcherSwipeFingers", "--json").stdout)
        #expect(got["currentValue"] as? Int == 4)

        #expect(sandbox.run("config", "reset", "trackpadSwitcherSwipeFingers").stdout == "trackpadSwitcherSwipeFingers = 3 (default)")
        #expect(sandbox.run("config", "reset").stdout == "Reset \(Self.expectedKeys.count) settings to their defaults.")
        #expect(sandbox.stored("enableSwitcherHaptics") == nil)
        #expect(sandbox.posts.count == 4)
    }

    @Test func invalidConfigCommandsFailWithoutNotifying() throws {
        let sandbox = Sandbox()

        let outOfRange = sandbox.run("config", "set", "trackpadSwitcherSwipeSensitivity", "9")
        #expect(outOfRange.exitCode == 1)
        #expect(outOfRange.stdout.isEmpty)
        #expect(outOfRange.stderr.contains("out of range"))

        let unknown = try Self.decode(sandbox.run("config", "get", "nope", "--json").stdout)
        #expect(unknown["ok"] as? Bool == false)
        #expect((unknown["error"] as? [String: Any])?["code"] as? String == "unknown_key")
        #expect(sandbox.run("config", "get", "nope", "--json").exitCode == 1)

        #expect(sandbox.run("config", "set", "enableWindowSwitcher").exitCode == 2)
        #expect(sandbox.run("config", "frobnicate").exitCode == 2)
        #expect(sandbox.run("status", "extra").exitCode == 2)
        #expect(sandbox.run("preset", "apply").exitCode == 2)
        #expect(sandbox.run("preset", "apply", "nope").exitCode == 1)
        #expect(sandbox.posts.isEmpty)
    }

    @Test func presetCommandsListAndApply() throws {
        let sandbox = Sandbox()
        let list = try Self.decode(sandbox.run("preset", "list", "--json").stdout)
        let presets = try #require(list["presets"] as? [[String: Any]])
        #expect(presets.compactMap { $0["name"] as? String } == [
            "classic-keyboard", "hybrid", "stay-open",
            "trackpad-sticky", "trackpad-classic", "mouse-1click",
        ])
        let hybrid = try #require(presets.first { $0["name"] as? String == "hybrid" })
        #expect((hybrid["settings"] as? [String: String])?["trackpadSwipeStaysOpen"] == "true")
        #expect((hybrid["settings"] as? [String: String])?["preventSwitcherHide"] == "false")
        #expect(sandbox.run("preset", "list").stdout.contains("mouse-1click"))

        let applied = try Self.decode(sandbox.run("preset", "apply", "mouse-1click", "--json").stdout)
        #expect(applied["ok"] as? Bool == true)
        #expect(applied["preset"] as? String == "mouse-1click")
        #expect(sandbox.stored("preventSwitcherHide") as? Bool == true)
        #expect(sandbox.posts.map(\.name) == [SwitchMateCLI.settingsDidChangeNotification])
        #expect(sandbox.run("preset", "apply", "trackpad-classic").stdout.hasPrefix("Applied preset 'trackpad-classic':"))
        #expect(sandbox.run("preset", "apply", "classic-keyboard").stdout.hasPrefix("Applied preset 'classic-keyboard':"))
    }

    @Test func showAndHideAreSentToTheRunningApp() throws {
        let sandbox = Sandbox()
        #expect(sandbox.run("show") == SwitchMateCLI.Output(stdout: "Sent 'show' to SwitchMate (pid 4242)."))
        #expect(sandbox.run("hide", "--json").exitCode == 0)
        #expect(sandbox.posts.map(\.name) == [SwitchMateCLI.commandNotification, SwitchMateCLI.commandNotification])
        #expect(sandbox.posts.map(\.object) == ["show", "hide"])

        // A disabled switcher can't be shown, but it can still be told to hide.
        sandbox.defaults.storage["enableWindowSwitcher"] = false
        #expect(sandbox.run("show").exitCode == 1)
        #expect(sandbox.run("hide").exitCode == 0)
        #expect(sandbox.posts.count == 3)

        sandbox.runningPID = nil
        let notRunning = try Self.decode(sandbox.run("hide", "--json").stdout)
        #expect((notRunning["error"] as? [String: Any])?["code"] as? String == "not_running")
        #expect(sandbox.posts.count == 3)
    }

    @Test func permissionsReplyRoundTrips() {
        #expect(SwitchMateCLI.decodePermissionsReply(#"{"accessibility":true,"screenRecording":false}"#)
            == SwitchMateCLI.Permissions(accessibility: true, screenRecording: false, source: "app"))
        #expect(SwitchMateCLI.decodePermissionsReply(nil) == nil)
        #expect(SwitchMateCLI.decodePermissionsReply("granted") == nil)
        #expect(SwitchMateCLI.decodePermissionsReply(#"{"accessibility":true}"#) == nil)
    }
}
