import AppKit
import Carbon.HIToolbox.Events
import Defaults
@testable import SwitchMate
import SwiftUI
import Testing

struct InteractionModesTests {
    private final class InMemoryDefaults: UserDefaults {
        var storage: [String: Any] = [:]

        override func object(forKey defaultName: String) -> Any? {
            storage[defaultName]
        }

        override func bool(forKey defaultName: String) -> Bool {
            (storage[defaultName] as? Bool) ?? false
        }

        override func set(_ value: Any?, forKey defaultName: String) {
            storage[defaultName] = value
        }

        override func set(_ value: Bool, forKey defaultName: String) {
            storage[defaultName] = value
        }

        override func removeObject(forKey defaultName: String) {
            storage[defaultName] = nil
        }
    }

    // MARK: - Session persistence

    @Test func sessionPersistenceDerivesIndependentlyPerTrigger() {
        // Hybrid: keyboard holds to switch, trackpad stays open, toggle/mouse always stays open.
        #expect(SwitcherSessionPersistence.forKeyboardTrigger(preventSwitcherHide: false) == .holdToSwitch)
        #expect(SwitcherSessionPersistence.forKeyboardTrigger(preventSwitcherHide: true) == .stayOpen)

        #expect(SwitcherSessionPersistence.forTrackpadTrigger(trackpadSwipeStaysOpen: false) == .holdToSwitch)
        #expect(SwitcherSessionPersistence.forTrackpadTrigger(trackpadSwipeStaysOpen: true) == .stayOpen)

        #expect(SwitcherSessionPersistence.forToggleOrScriptTrigger() == .stayOpen)
    }

    @Test func focusSearchOnOpenOnlyAppliesToStayOpenSessions() {
        // Hold-and-release NEVER auto-focuses search, even when focusSearchOnOpen is true.
        for mode in SearchBarDisplayMode.allCases {
            #expect(!SwitcherSessionPersistence.holdToSwitch.shouldAutoFocusSearch(
                focusSearchOnOpen: true,
                displayMode: mode,
                searchFocusRequested: false
            ))
            #expect(!SwitcherSessionPersistence.holdToSwitch.shouldAutoFocusSearch(
                focusSearchOnOpen: true,
                displayMode: mode,
                searchFocusRequested: true
            ))
        }

        // Stay-open respects focusSearchOnOpen and explicit `/` latch requests unless search is off.
        #expect(SwitcherSessionPersistence.stayOpen.shouldAutoFocusSearch(focusSearchOnOpen: true, displayMode: .whenStayingOpen))
        #expect(SwitcherSessionPersistence.stayOpen.shouldAutoFocusSearch(focusSearchOnOpen: true, displayMode: .always))
        #expect(!SwitcherSessionPersistence.stayOpen.shouldAutoFocusSearch(focusSearchOnOpen: true, displayMode: .off))

        #expect(!SwitcherSessionPersistence.stayOpen.shouldAutoFocusSearch(focusSearchOnOpen: false, displayMode: .whenStayingOpen))
        // Pressing `/` before render finishes still focuses search once latched to `.stayOpen`.
        #expect(SwitcherSessionPersistence.stayOpen.shouldAutoFocusSearch(
            focusSearchOnOpen: false,
            displayMode: .whenStayingOpen,
            searchFocusRequested: true
        ))
        #expect(!SwitcherSessionPersistence.stayOpen.shouldAutoFocusSearch(
            focusSearchOnOpen: false,
            displayMode: .off,
            searchFocusRequested: true
        ))
    }

    // MARK: - SearchBarDisplayMode & smart search bar

    @Test func searchBarVisibilityFollowsDisplayModeAndSessionPersistence() {
        // Default: When staying open hides search on quick hold and shows it when staying open.
        #expect(Defaults.Keys.searchBarDisplayMode.defaultValue == .whenStayingOpen)
        #expect(!SearchBarDisplayMode.whenStayingOpen.showsOnOpen(for: .holdToSwitch))
        #expect(SearchBarDisplayMode.whenStayingOpen.showsOnOpen(for: .stayOpen))

        // Always shows on both session types.
        #expect(SearchBarDisplayMode.always.showsOnOpen(for: .holdToSwitch))
        #expect(SearchBarDisplayMode.always.showsOnOpen(for: .stayOpen))

        // Off hides everywhere.
        #expect(!SearchBarDisplayMode.off.showsOnOpen(for: .holdToSwitch))
        #expect(!SearchBarDisplayMode.off.showsOnOpen(for: .stayOpen))
    }

    @Test func triggerHintShowsOnlyInAlwaysModeDuringUnfocusedHoldSessions() {
        #expect(SearchBarDisplayMode.always.showsTriggerHint(for: .holdToSwitch, isFocused: false, hasQuery: false))
        // Focusing (e.g. pressing `/`), latching to `.stayOpen`, or typing hides the hint.
        #expect(!SearchBarDisplayMode.always.showsTriggerHint(for: .holdToSwitch, isFocused: true, hasQuery: false))
        #expect(!SearchBarDisplayMode.always.showsTriggerHint(for: .holdToSwitch, isFocused: false, hasQuery: true))
        #expect(!SearchBarDisplayMode.always.showsTriggerHint(for: .stayOpen, isFocused: false, hasQuery: false))
        // Never shown in `whenStayingOpen` or `off`.
        #expect(!SearchBarDisplayMode.whenStayingOpen.showsTriggerHint(for: .holdToSwitch, isFocused: false, hasQuery: false))
        #expect(!SearchBarDisplayMode.off.showsTriggerHint(for: .holdToSwitch, isFocused: false, hasQuery: false))
    }

    @Test func searchWindowPlaceholderShowsTriggerPromptOnlyWhenHintActive() {
        #expect(SearchWindow.placeholder(launchesApps: true, showsTriggerHint: true, triggerKeyLabel: "/") == String(localized: "Press / to search"))
        #expect(SearchWindow.placeholder(launchesApps: false, showsTriggerHint: true, triggerKeyLabel: "F") == String(localized: "Press F to search"))
        #expect(SearchWindow.placeholder(launchesApps: true, showsTriggerHint: false) == String(localized: "Search windows or apps…"))
        #expect(SearchWindow.placeholder(launchesApps: false, showsTriggerHint: false) == String(localized: "Search windows…"))
    }

    @Test func resolvedSearchModeRespectsLegacyEnableWindowSwitcherSearchBoolean() {
        #expect(SearchBarDisplayMode.resolved(isEnabled: false, mode: .whenStayingOpen) == .off)
        #expect(SearchBarDisplayMode.resolved(isEnabled: false, mode: .always) == .off)
        #expect(SearchBarDisplayMode.resolved(isEnabled: true, mode: .whenStayingOpen) == .whenStayingOpen)
        #expect(SearchBarDisplayMode.resolved(isEnabled: true, mode: .always) == .always)
        #expect(SearchBarDisplayMode.resolved(isEnabled: true, mode: .off) == .off)
    }

    // MARK: - Option / Control diacritic leak guard

    @Test func fallbackSearchTypingBlocksOptionControlAndCommandModifiers() {
        // Plain typing and Shift / Caps Lock are allowed.
        #expect(KeybindHelper.allowsFallbackSearchTyping(flags: []))
        #expect(KeybindHelper.allowsFallbackSearchTyping(flags: [.maskShift]))
        #expect(KeybindHelper.allowsFallbackSearchTyping(flags: [.maskAlphaShift]))

        // Option (`⌥`), Control (`⌃`), and Command (`⌘`) are blocked so holding `⌥` cannot
        // inject diacritics (`ß`, `ƒ`, `ç`) into search or latch the switcher open.
        #expect(!KeybindHelper.allowsFallbackSearchTyping(flags: [.maskAlternate]))
        #expect(!KeybindHelper.allowsFallbackSearchTyping(flags: [.maskControl]))
        #expect(!KeybindHelper.allowsFallbackSearchTyping(flags: [.maskCommand]))
        #expect(!KeybindHelper.allowsFallbackSearchTyping(flags: [.maskAlternate, .maskShift]))
        #expect(!KeybindHelper.allowsFallbackSearchTyping(flags: [.maskControl, .maskAlternate]))
    }

    // MARK: - Trackpad decoupling & upgrade migration

    @Test func freshInstallDefaultsMatchHybridStyle() throws {
        let defaults = InMemoryDefaults()
        let registry = SwitchMateCLIRegistry(defaults: defaults)

        #expect(Defaults.Keys.preventSwitcherHide.defaultValue == false)
        #expect(Defaults.Keys.trackpadSwipeStaysOpen.defaultValue == true)
        #expect(Defaults.Keys.searchBarDisplayMode.defaultValue == .whenStayingOpen)
        #expect(Defaults.Keys.focusSearchOnWindowSwitcherOpen.defaultValue == true)
        #expect(Defaults.Keys.enableTrackpadSwitcherSwipe.defaultValue == true)
        #expect(Defaults.Keys.enableMouseHoverInSwitcher.defaultValue == true)

        #expect(InteractionStyleChips.isApplied(presetNamed: "hybrid", registry: registry))
        #expect(!InteractionStyleChips.isApplied(presetNamed: "classic-keyboard", registry: registry))
        #expect(!InteractionStyleChips.isApplied(presetNamed: "stay-open", registry: registry))
    }

    @Test func migrationPreservesLegacyTrackpadAndSearchOffPreferencesWithoutRegressing() {
        // Fresh install (`launched == false`) is untouched and keeps Hybrid defaults.
        let fresh = InMemoryDefaults()
        InteractionModeMigration.migrateIfNeeded(defaults: fresh)
        #expect(fresh.storage[Defaults.Keys.trackpadSwipeStaysOpen.name] == nil)
        #expect(fresh.storage[Defaults.Keys.searchBarDisplayMode.name] == nil)

        // Existing user who had `preventSwitcherHide == false` keeps lift-to-switch trackpad.
        let legacyHold = InMemoryDefaults()
        legacyHold.set(true, forKey: Defaults.Keys.launched.name)
        legacyHold.set(false, forKey: Defaults.Keys.preventSwitcherHide.name)
        InteractionModeMigration.migrateIfNeeded(defaults: legacyHold)
        #expect(legacyHold.storage[Defaults.Keys.trackpadSwipeStaysOpen.name] as? Bool == false)
        #expect(legacyHold.storage[Defaults.Keys.searchBarDisplayMode.name] == nil)

        // Existing user who had `preventSwitcherHide == true` keeps stay-open trackpad.
        let legacyStayOpen = InMemoryDefaults()
        legacyStayOpen.set(true, forKey: Defaults.Keys.launched.name)
        legacyStayOpen.set(true, forKey: Defaults.Keys.preventSwitcherHide.name)
        InteractionModeMigration.migrateIfNeeded(defaults: legacyStayOpen)
        #expect(legacyStayOpen.storage[Defaults.Keys.trackpadSwipeStaysOpen.name] as? Bool == true)

        // Existing user who turned off search migrates `searchBarDisplayMode` to `.off`.
        let legacySearchOff = InMemoryDefaults()
        legacySearchOff.set(true, forKey: Defaults.Keys.launched.name)
        legacySearchOff.set(false, forKey: Defaults.Keys.enableWindowSwitcherSearch.name)
        InteractionModeMigration.migrateIfNeeded(defaults: legacySearchOff)
        #expect(legacySearchOff.storage[Defaults.Keys.searchBarDisplayMode.name] as? String == SearchBarDisplayMode.off.rawValue)

        // Re-running migration never overwrites an explicitly stored `trackpadSwipeStaysOpen`.
        legacyHold.set(true, forKey: Defaults.Keys.trackpadSwipeStaysOpen.name)
        InteractionModeMigration.migrateIfNeeded(defaults: legacyHold)
        #expect(legacyHold.storage[Defaults.Keys.trackpadSwipeStaysOpen.name] as? Bool == true)
    }

    // MARK: - Interaction Style presets & legacy CLI aliases

    @Test func interactionStylePresetsAreMutuallyExclusiveAndComplete() throws {
        let defaults = InMemoryDefaults()
        let registry = SwitchMateCLIRegistry(defaults: defaults)
        let styles = ["classic-keyboard", "hybrid", "stay-open"]

        for active in styles {
            _ = try registry.applyPreset(name: active)
            for candidate in styles {
                #expect(
                    InteractionStyleChips.isApplied(presetNamed: candidate, registry: registry) == (candidate == active),
                    "After applying \(active), expected \(candidate) active == \(candidate == active)"
                )
            }
        }
    }

    @Test func cliKeepsSearchBarDisplayModeAndLegacyBooleanInSync() throws {
        let defaults = InMemoryDefaults()
        let registry = SwitchMateCLIRegistry(defaults: defaults)

        #expect(try registry.get(key: "searchBarDisplayMode")["currentValue"] as? String == "whenStayingOpen")
        #expect(try registry.get(key: "enableWindowSwitcherSearch")["currentValue"] as? Bool == true)

        // Setting display mode to off updates the legacy boolean.
        _ = try registry.set(key: "searchBarDisplayMode", rawValue: "off")
        #expect(defaults.storage["enableWindowSwitcherSearch"] as? Bool == false)
        #expect(try registry.get(key: "searchBarDisplayMode")["currentValue"] as? String == "off")

        // Setting display mode back to always re-enables the legacy boolean.
        _ = try registry.set(key: "searchBarDisplayMode", rawValue: "always")
        #expect(defaults.storage["enableWindowSwitcherSearch"] as? Bool == true)
        #expect(try registry.get(key: "searchBarDisplayMode")["currentValue"] as? String == "always")

        // Setting legacy boolean to false sets display mode to off.
        _ = try registry.set(key: "enableWindowSwitcherSearch", rawValue: "false")
        #expect(try registry.get(key: "searchBarDisplayMode")["currentValue"] as? String == "off")

        // Setting legacy boolean back to true restores `whenStayingOpen`.
        _ = try registry.set(key: "enableWindowSwitcherSearch", rawValue: "true")
        #expect(try registry.get(key: "searchBarDisplayMode")["currentValue"] as? String == "whenStayingOpen")

        // Resetting `searchBarDisplayMode` after turning it off restores default on both keys.
        _ = try registry.set(key: "searchBarDisplayMode", rawValue: "off")
        _ = try registry.reset(key: "searchBarDisplayMode")
        #expect(try registry.get(key: "searchBarDisplayMode")["currentValue"] as? String == "whenStayingOpen")
        #expect(try registry.get(key: "enableWindowSwitcherSearch")["currentValue"] as? Bool == true)
    }

    @Test func legacyCLIAliasesRemainValidAndSetDecoupledTrackpadKey() throws {
        let defaults = InMemoryDefaults()
        let registry = SwitchMateCLIRegistry(defaults: defaults)

        _ = try registry.applyPreset(name: "trackpad-classic")
        #expect(defaults.storage["trackpadSwipeStaysOpen"] as? Bool == false)
        #expect(defaults.storage["preventSwitcherHide"] as? Bool == false)

        _ = try registry.applyPreset(name: "trackpad-sticky")
        #expect(defaults.storage["trackpadSwipeStaysOpen"] as? Bool == true)
        #expect(defaults.storage["preventSwitcherHide"] as? Bool == true)

        _ = try registry.applyPreset(name: "mouse-1click")
        #expect(defaults.storage["preventSwitcherHide"] as? Bool == true)
        #expect(defaults.storage["pressShortcutAgainToCloseSwitcher"] as? Bool == true)
        #expect(defaults.storage["enableMouseHoverInSwitcher"] as? Bool == true)
    }

    // MARK: - Settings UI helpers & ownership

    @Test func trackpadChooseCaptionReflectsLiftBehavior() {
        let liftCaption = TrackpadMouseSettingsView.chooseCardCaption(staysOpen: false)
        let stayOpenCaption = TrackpadMouseSettingsView.chooseCardCaption(staysOpen: true)
        #expect(liftCaption.localizedCaseInsensitiveContains("lift to switch"))
        #expect(stayOpenCaption.localizedCaseInsensitiveContains("stay open"))
        #expect(stayOpenCaption.localizedCaseInsensitiveContains("slide"))
        #expect(stayOpenCaption.localizedCaseInsensitiveContains("lift to switch"))
    }

    @Test func suggestedToggleShortcutDefaultsToControlOptionTabAndAvoidsMainClash() {
        let altTab = UserKeyBind(keyCode: UInt16(kVK_Tab), modifierFlags: Defaults[.Int64maskAlternate])
        let suggested = ToggleShortcutRecorder.suggestedKeybind(avoiding: altTab)
        #expect(suggested.keyCode == UInt16(kVK_Tab))
        #expect(suggested.modifierFlags == ShortcutModifier.modifierFlags(for: [.control, .option]))
        #expect(ToggleShortcutRecorder.displayLabel(for: suggested) == "⌃⌥ Tab")

        let fallback = ToggleShortcutRecorder.suggestedKeybind(avoiding: suggested)
        #expect(fallback != suggested)
        #expect(fallback.keyCode == UInt16(kVK_Space))
    }

    @Test func redesignedSettingsOwnershipMatchesCatalog() {
        let byID = Dictionary(uniqueKeysWithValues: SettingsSearchCatalog.items.map { ($0.id, $0) })

        // Switcher tab owns Interaction Style, Search Bar, and promoted Focus Search.
        #expect(byID["switcher.interactionStyle"]?.tab == SettingsTab.switcher.rawValue)
        #expect(byID["switcher.interactionStyle"]?.isAdvanced == false)
        #expect(byID["windowSwitcher.focusSearch"]?.tab == SettingsTab.switcher.rawValue)
        #expect(byID["windowSwitcher.focusSearch"]?.section == String(localized: "Search & App Launcher"))
        #expect(byID["windowSwitcher.focusSearch"]?.isAdvanced == false)

        // Keyboard tab owns When you let go, conditional Press again to close, and Stay-Open Toggle Shortcut.
        #expect(byID["windowSwitcher.releaseToSelect"]?.tab == SettingsTab.keyboard.rawValue)
        #expect(byID["keyboard.pressShortcutAgainToClose"]?.tab == SettingsTab.keyboard.rawValue)
        #expect(byID["keyboard.toggleShortcut"]?.tab == SettingsTab.keyboard.rawValue)

        // Trackpad & Mouse tab owns Trackpad lift behavior and simplified Open with Mouse.
        #expect(byID["trackpad.swipeStaysOpen"]?.tab == SettingsTab.trackpad.rawValue)
        #expect(byID["trackpad.mouseTriggerButton"]?.section == String(localized: "Open with Mouse"))
        #expect(byID["trackpad.toggleShortcut"]?.section == String(localized: "Open with Mouse"))
        #expect(byID["trackpad.programmableMouseTip"]?.section == String(localized: "Open with Mouse"))
    }

    @Test @MainActor func switcherStyleStripIsCompactEnoughToKeepLayoutAboveTheFoldAt900x600() {
        // At 900x600 with a 230pt sidebar, the Switcher detail viewport is ~670x548.
        let chipsSize = NSHostingView(rootView: InteractionStyleChips().frame(width: 606)).fittingSize
        let layoutSize = NSHostingView(
            rootView: LayoutCardPicker(
                layout: .constant(.thumbnails),
                hasScreenRecordingPermission: true,
                thumbnailsForcedOff: false,
                onGrantScreenRecording: {},
                onShowThumbnails: {}
            ).frame(width: 606)
        ).fittingSize

        #expect(chipsSize.height <= 90, "Interaction Style strip should stay compact (was \(chipsSize.height)pt)")
        // Section headers, footers, and grouped form padding add ~130pt around the two sections.
        #expect(
            chipsSize.height + layoutSize.height + 130 <= 548,
            "Interaction Style (\(chipsSize.height)pt) + Layout (\(layoutSize.height)pt) should remain visible without scrolling at 900x600"
        )
    }

    // MARK: - Smart initial selection index

    @Test func initialSelectionStartsOnSecondOnlyWhenFirstIsActiveApp() {
        // Same monitor Option+Tab: first card IS the frontmost app -> highlight second card.
        let sameMonitor = PreviewStateCoordinator.initialSelectionIndex(
            visibleIndices: [0, 1, 2],
            firstWindowPID: 42,
            firstWindowIsActiveCandidate: true,
            preferSecondWindow: true,
            frontmostAppPID: 42
        )
        #expect(sameMonitor == 1)

        // Second monitor (e.g. T3 Code active on Display 1, Display 2 shows Spotify/Slack/WhatsApp):
        // first card is NOT the frontmost app -> do NOT skip Spotify!
        let otherMonitor = PreviewStateCoordinator.initialSelectionIndex(
            visibleIndices: [0, 1, 2],
            firstWindowPID: 99,
            firstWindowIsActiveCandidate: true,
            preferSecondWindow: true,
            frontmostAppPID: 42
        )
        #expect(otherMonitor == 0)

        // Stay-Open trackpad swipe (preferSecondWindow = false) -> starts cleanly at first card.
        let stayOpenTrackpad = PreviewStateCoordinator.initialSelectionIndex(
            visibleIndices: [0, 1, 2],
            firstWindowPID: 42,
            firstWindowIsActiveCandidate: true,
            preferSecondWindow: false,
            frontmostAppPID: 42
        )
        #expect(stayOpenTrackpad == 0)

        // Minimized/windowless first card is not an active window -> starts at first card.
        let inactiveFirst = PreviewStateCoordinator.initialSelectionIndex(
            visibleIndices: [0, 1, 2],
            firstWindowPID: 42,
            firstWindowIsActiveCandidate: false,
            preferSecondWindow: true,
            frontmostAppPID: 42
        )
        #expect(inactiveFirst == 0)
    }
}
