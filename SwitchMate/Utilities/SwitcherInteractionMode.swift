import Defaults
import Foundation

/// Whether a switcher session closes when its trigger is released or stays open until the user
/// picks a window or dismisses it.
enum SwitcherSessionPersistence: Equatable {
    /// Keyboard hold-and-release (`⌥ + Tab`), or Trackpad swipe-and-lift.
    case holdToSwitch
    /// Stay-open keyboard, stay-open trackpad swipe, toggle shortcut, mouse button, menu bar/CLI,
    /// or a hold session latched open by pressing `/`.
    case stayOpen

    static func forKeyboardTrigger(preventSwitcherHide: Bool) -> SwitcherSessionPersistence {
        preventSwitcherHide ? .stayOpen : .holdToSwitch
    }

    static func forTrackpadTrigger(trackpadSwipeStaysOpen: Bool) -> SwitcherSessionPersistence {
        trackpadSwipeStaysOpen ? .stayOpen : .holdToSwitch
    }

    static func forToggleOrScriptTrigger() -> SwitcherSessionPersistence {
        .stayOpen
    }

    /// Whether the search bar should take keyboard focus automatically when the panel renders.
    /// Strictly scoped to `.stayOpen` sessions so `focusSearchOnWindowSwitcherOpen` never silently
    /// breaks hold-and-release switching.
    func shouldAutoFocusSearch(
        focusSearchOnOpen: Bool,
        displayMode: SearchBarDisplayMode,
        searchFocusRequested: Bool = false
    ) -> Bool {
        guard displayMode.isEnabled else { return false }
        guard self == .stayOpen else { return false }
        return focusSearchOnOpen || searchFocusRequested
    }
}

/// Controls when the switcher shows its search bar.
enum SearchBarDisplayMode: String, CaseIterable, Defaults.Serializable, Identifiable {
    /// Hidden during quick hold-and-release (press `/` to reveal and latch open);
    /// shown automatically whenever SwitchMate stays open.
    case whenStayingOpen
    /// Shown on every invocation; displays a quiet `/` hint during hold-and-release.
    case always
    /// Search bar and type-to-search disabled.
    case off

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .whenStayingOpen:
            String(localized: "When staying open", comment: "Search bar display mode option")
        case .always:
            String(localized: "Always", comment: "Search bar display mode option")
        case .off:
            String(localized: "Off", comment: "Search bar display mode option")
        }
    }

    var localizedDescription: String {
        switch self {
        case .whenStayingOpen:
            String(localized: "Hidden during quick hold-and-release (press / to open search). Appears automatically whenever SwitchMate stays open.", comment: "Search bar display mode description")
        case .always:
            String(localized: "Always shown above the switcher. While holding the shortcut, press / to focus search and keep SwitchMate open.", comment: "Search bar display mode description")
        case .off:
            String(localized: "Hides the search bar and turns off type-to-search.", comment: "Search bar display mode description")
        }
    }

    /// Combines the legacy `enableWindowSwitcherSearch` boolean with `searchBarDisplayMode` so
    /// existing installs with search disabled stay off without losing backwards compatibility.
    static func resolved(isEnabled: Bool, mode: SearchBarDisplayMode) -> SearchBarDisplayMode {
        guard isEnabled else { return .off }
        return mode
    }

    static var current: SearchBarDisplayMode {
        resolved(
            isEnabled: Defaults[.enableWindowSwitcherSearch],
            mode: Defaults[.searchBarDisplayMode]
        )
    }

    var isEnabled: Bool {
        self != .off
    }

    /// Whether the search bar should appear automatically when a session opens.
    func showsOnOpen(for persistence: SwitcherSessionPersistence) -> Bool {
        switch self {
        case .whenStayingOpen:
            persistence == .stayOpen
        case .always:
            true
        case .off:
            false
        }
    }

    /// Whether the search bar should display the quiet `/` trigger hint instead of a live prompt.
    func showsTriggerHint(for persistence: SwitcherSessionPersistence, isFocused: Bool, hasQuery: Bool) -> Bool {
        self == .always && persistence == .holdToSwitch && !isFocused && !hasQuery
    }
}

/// Controls when Desktop / Full Screen badges appear on switcher window cards.
enum SpaceBadgeDisplayMode: String, CaseIterable, Defaults.Serializable, Identifiable {
    /// Never show Desktop or Full Screen badges.
    case off
    /// Badge only windows that are NOT on a currently visible Space (hidden Desktops & off-screen Full Screen).
    case otherDesktops
    /// Badge every window on any display that has more than one Space.
    case allDesktops

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .off:
            String(localized: "Off", comment: "Desktop badge display mode option")
        case .otherDesktops:
            String(localized: "Other Desktops", comment: "Desktop badge display mode option")
        case .allDesktops:
            String(localized: "All Desktops", comment: "Desktop badge display mode option")
        }
    }

    var localizedDescription: String {
        switch self {
        case .off:
            String(localized: "Never show Desktop or Full Screen badges on window previews.", comment: "Desktop badge display mode description")
        case .otherDesktops:
            String(localized: "Only labels windows on hidden Desktops or off-screen Full Screen Spaces. Windows already visible stay clean.", comment: "Desktop badge display mode description")
        case .allDesktops:
            String(localized: "Labels every window on displays that have more than one Desktop or Full Screen Space.", comment: "Desktop badge display mode description")
        }
    }

    /// Resolves the effective badge display mode, falling back cleanly to the legacy
    /// `showSpaceNumber` boolean when `spaceBadgeDisplayMode` has not been stored yet.
    static func resolved(storedModeRaw: String?, legacyShowSpaceNumber: Bool?) -> SpaceBadgeDisplayMode {
        if let storedModeRaw, let parsed = SpaceBadgeDisplayMode(rawValue: storedModeRaw) {
            return parsed
        }
        if let legacyShowSpaceNumber {
            return legacyShowSpaceNumber ? .allDesktops : .off
        }
        return .otherDesktops
    }

    static func current(defaults: UserDefaults = .standard) -> SpaceBadgeDisplayMode {
        resolved(
            storedModeRaw: defaults.object(forKey: Defaults.Keys.spaceBadgeDisplayMode.name) as? String,
            legacyShowSpaceNumber: defaults.object(forKey: Defaults.Keys.showSpaceNumber.name) as? Bool
        )
    }
}

/// Ephemeral per-session Space filter applied inside the open switcher.
enum SwitcherSpaceFilter: Equatable {
    case allSpaces
    case currentSpace
}

/// Decides whether SwitchMate may open on an empty Desktop when `Current Space Only` matches 0 windows.
struct SwitcherEmptyDesktopDecision: Equatable {
    let shouldOpen: Bool
    let effectivePersistence: SwitcherSessionPersistence
    let isEmptyDesktopPresentation: Bool

    static func resolve(
        visibleWindowCount: Int,
        totalWindowCount: Int,
        isCurrentSpaceFilterActive: Bool,
        requestedPersistence: SwitcherSessionPersistence
    ) -> SwitcherEmptyDesktopDecision {
        if visibleWindowCount > 0 {
            return SwitcherEmptyDesktopDecision(
                shouldOpen: true,
                effectivePersistence: requestedPersistence,
                isEmptyDesktopPresentation: false
            )
        }
        if isCurrentSpaceFilterActive {
            return SwitcherEmptyDesktopDecision(
                shouldOpen: true,
                effectivePersistence: .stayOpen,
                isEmptyDesktopPresentation: true
            )
        }
        _ = totalWindowCount
        return SwitcherEmptyDesktopDecision(
            shouldOpen: false,
            effectivePersistence: requestedPersistence,
            isEmptyDesktopPresentation: false
        )
    }
}

/// One-time upgrade migrations for existing SwitchMate installations.
enum InteractionModeMigration {
    /// Preserves existing users' trackpad lift behavior, search-off preference, and legacy
    /// `showSpaceNumber` choice when upgrading from older builds.
    static func migrateIfNeeded(defaults: UserDefaults = .standard) {
        guard defaults.bool(forKey: Defaults.Keys.launched.name) else { return }

        let trackpadKey = Defaults.Keys.trackpadSwipeStaysOpen.name
        if defaults.object(forKey: trackpadKey) == nil {
            let legacyStaysOpen = defaults.bool(forKey: Defaults.Keys.preventSwitcherHide.name)
            defaults.set(legacyStaysOpen, forKey: trackpadKey)
        }

        let searchModeKey = Defaults.Keys.searchBarDisplayMode.name
        let searchEnabledKey = Defaults.Keys.enableWindowSwitcherSearch.name
        if defaults.object(forKey: searchModeKey) == nil,
           defaults.object(forKey: searchEnabledKey) != nil,
           !defaults.bool(forKey: searchEnabledKey)
        {
            defaults.set(SearchBarDisplayMode.off.rawValue, forKey: searchModeKey)
        }

        let spaceBadgeModeKey = Defaults.Keys.spaceBadgeDisplayMode.name
        let legacyShowSpaceKey = Defaults.Keys.showSpaceNumber.name
        if defaults.object(forKey: spaceBadgeModeKey) == nil,
           let legacyShowSpace = defaults.object(forKey: legacyShowSpaceKey) as? Bool
        {
            let migrated: SpaceBadgeDisplayMode = legacyShowSpace ? .allDesktops : .off
            defaults.set(migrated.rawValue, forKey: spaceBadgeModeKey)
        }
    }
}
