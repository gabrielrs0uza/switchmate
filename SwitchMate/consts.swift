import Carbon.HIToolbox.Events
import Cocoa
import Defaults
import Foundation
import SwiftUI

let optimisticScreenSizeWidth = NSScreen.main!.frame.width
let optimisticScreenSizeHeight = NSScreen.main!.frame.height

let roughHeightCap = optimisticScreenSizeHeight / 3
let roughWidthCap = optimisticScreenSizeWidth / 3

let finderAppIdentifier = "com.apple.finder"

extension Defaults.Keys {
    static let previewWidth = Key<CGFloat>("previewWidth", default: 300)
    static let previewHeight = Key<CGFloat>("previewHeight", default: 187.5)
    static let lockAspectRatio = Key<Bool>("lockAspectRatio", default: true)
    static let globalPaddingMultiplier = Key<CGFloat>("globalPaddingMultiplier", default: 0.7)
    static let preventSwitcherHide = Key<Bool>("preventSwitcherHide", default: false)
    static let requireShiftTabToGoBack = Key<Bool>("requireShiftTabToGoBack", default: false)
    static let switcherBackwardKeyCode = Key<UInt16>("switcherBackwardKeyCode", default: 56)

    static let screenCaptureCacheLifespan = Key<CGFloat>("screenCaptureCacheLifespan", default: 30)
    static let windowProcessingDebounceInterval = Key<CGFloat>("windowProcessingDebounceInterval", default: 0.3)
    static let windowPreviewImageScale = Key<CGFloat>("windowPreviewImageScale", default: 1)
    static let windowImageCaptureQuality = Key<WindowImageCaptureQuality>("windowImageCaptureQuality", default: .nominal)

    static let enableLivePreview = Key<Bool>("enableLivePreview", default: false)
    static let enableLivePreviewForWindowSwitcher = Key<Bool>("enableLivePreviewForWindowSwitcher", default: false)
    static let windowSwitcherLivePreviewQuality = Key<LivePreviewQuality>("windowSwitcherLivePreviewQuality", default: .low)
    static let windowSwitcherLivePreviewFrameRate = Key<LivePreviewFrameRate>("windowSwitcherLivePreviewFrameRate", default: .fps10)
    static let windowSwitcherLivePreviewScope = Key<WindowSwitcherLivePreviewScope>("windowSwitcherLivePreviewScope", default: .selectedAppWindows)
    static let livePreviewStreamKeepAlive = Key<Int>("livePreviewStreamKeepAlive", default: 0)

    static let uniformCardRadius = Key<Bool>("uniformCardRadius", default: true)
    static let previewCornerRadius = Key<CGFloat>("previewCornerRadius", default: 20)
    static let allowDynamicImageSizing = Key<Bool>("allowDynamicImageSizing", default: false)

    static let disableDockStyleTrafficLights = Key<Bool>("disableDockStyleTrafficLights", default: false)
    static let disableDockStyleTitles = Key<Bool>("disableDockStyleTitles", default: false)

    static let persistedWindowOrder = Key<[WindowOrderPersistence.PersistedWindowEntry]>("persistedWindowOrder", default: [])
    static let showAnimations = Key<Bool>("showAnimations", default: true)
    static let gradientColorPalette = Key<GradientColorPaletteSettings>("gradientColorPalette", default: .init())
    static let enableWindowSwitcher = Key<Bool>("enableWindowSwitcher", default: true)
    static let instantWindowSwitcher = Key<Bool>("instantWindowSwitcher", default: false)
    static let showWindowsFromCurrentSpaceOnlyInSwitcher = Key<Bool>("showWindowsFromCurrentSpaceOnlyInSwitcher", default: false)
    static let showWindowsFromCurrentMonitorOnlyInSwitcher = Key<Bool>("showWindowsFromCurrentMonitorOnlyInSwitcher", default: false)
    static let windowSwitcherSortOrder = Key<WindowPreviewSortOrder>("windowSwitcherSortOrder", default: .recentlyUsed)
    static let sortMinimizedToEnd = Key<Bool>("sortMinimizedToEnd", default: false)
    static let enableMouseHoverInSwitcher = Key<Bool>("enableMouseHoverInSwitcher", default: true)
    static let mouseHoverAutoScrollSpeed = Key<CGFloat>("mouseHoverAutoScrollSpeed", default: 4.0)
    static let enableVimMotions = Key<Bool>("enableVimMotions", default: false)
    static let passArrowsThroughToSystem = Key<Bool>("passArrowsThroughToSystem", default: false)
    static let enableWindowSwitcherSearch = Key<Bool>("enableWindowSwitcherSearch", default: true)
    static let searchBarDisplayMode = Key<SearchBarDisplayMode>("searchBarDisplayMode", default: .whenStayingOpen)
    static let showMissionControlButton = Key<Bool>("showMissionControlButton", default: true)
    static let launchAppsFromSearch = Key<Bool>("launchAppsFromSearch", default: true)
    /// Apps launched from switcher search: launch key → [launch count, last launch time].
    static let installedAppLaunchHistory = Key<[String: [Double]]>("installedAppLaunchHistory", default: [:])
    static let focusSearchOnWindowSwitcherOpen = Key<Bool>("focusSearchOnWindowSwitcherOpen", default: true)
    static let searchTriggerKey = Key<UInt16>("searchTriggerKey", default: UInt16(kVK_ANSI_Slash))
    static let compactModeTitleFormat = Key<CompactModeTitleFormat>("compactModeTitleFormat", default: .appNameAndTitle)
    static let compactModeItemSize = Key<CompactModeItemSize>("compactModeItemSize", default: .medium)
    /// Row width of the List layout. Rows shown in place of a missing thumbnail keep the thumbnail width.
    static let compactListWidth = Key<CGFloat>("compactListWidth", default: 300)
    static let compactModeHideTrafficLights = Key<Bool>("compactModeHideTrafficLights", default: false)
    static let showWindowlessAppQuitButton = Key<Bool>("showWindowlessAppQuitButton", default: true)

    static let windowSwitcherLayout = Key<WindowSwitcherLayout>("windowSwitcherLayout", default: .thumbnails)
    // Per-feature compact mode thresholds (0 = disabled, 1+ = enable when window count >= threshold)
    static let windowSwitcherCompactThreshold = Key<Int>("windowSwitcherCompactThreshold", default: 0)
    static let searchFuzziness = Key<Int>("searchFuzziness", default: 3)
    static let useClassicWindowOrdering = Key<Bool>("useClassicWindowOrdering", default: true)
    static let includeHiddenWindowsInSwitcher = Key<Bool>("includeHiddenWindowsInSwitcher", default: true)
    static let showWindowlessAppsInSwitcher = Key<Bool>("showWindowlessAppsInSwitcher", default: true)
    static let openNewWindowForWindowlessApps = Key<Bool>("openNewWindowForWindowlessApps", default: false)
    static let collapseNativeTabsIntoSingleWindow = Key<Bool>("collapseNativeTabsIntoSingleWindow", default: false)
    static let showMenuBarIcon = Key<Bool>("showMenuBarIcon", default: true)
    static let showSettingsDescriptions = Key<Bool>("showSettingsDescriptions", default: true)
    static let raisedWindowLevel = Key<Bool>("raisedWindowLevel", default: true)
    static let launched = Key<Bool>("launched", default: false)
    static let reopenSettingsAfterRestart = Key<Bool>("reopenSettingsAfterRestart", default: false)
    static let disableMinWindowSizeFilter = Key<Bool>("disableMinWindowSizeFilter", default: false)
    static let Int64maskCommand = Key<Int>("Int64maskCommand", default: 1_048_840)
    static let Int64maskControl = Key<Int>("Int64maskControl", default: 262_401)
    static let Int64maskAlternate = Key<Int>("Int64maskAlternate", default: 524_576)
    static let UserKeybind = Key<UserKeyBind>("UserKeybind", default: UserKeyBind(keyCode: 48, modifierFlags: Defaults[.Int64maskAlternate]))

    static let selectionOpacity = Key<CGFloat>("selectionOpacity", default: 0.4)
    static let unselectedContentOpacity = Key<CGFloat>("unselectedContentOpacity", default: 0.75)
    static let hoverHighlightColor = Key<Color?>("hoverHighlightColor", default: nil)
    static let dockPreviewBackgroundOpacity = Key<CGFloat>("dockPreviewBackgroundOpacity", default: 1.0)
    static let hidePreviewCardBackground = Key<Bool>("hidePreviewCardBackground", default: false)
    static let hideHoverContainerBackground = Key<Bool>("hideHoverContainerBackground", default: false)
    static let showPreviewShadow = Key<Bool>("showPreviewShadow", default: false)
    static let previewShadowRadius = Key<CGFloat>("previewShadowRadius", default: 8)
    static let previewShadowOpacity = Key<CGFloat>("previewShadowOpacity", default: 0.2)
    static let useOpaquePreviewBackground = Key<Bool>("useOpaquePreviewBackground", default: false)
    static let customBackgroundColor = Key<Color?>("customBackgroundColor", default: nil)
    static let appAppearanceMode = Key<AppAppearanceMode>("appAppearanceMode", default: .system)
    static let showActiveWindowBorder = Key<Bool>("showActiveWindowBorder", default: false)

    // MARK: - Glass Effect

    static let dockBackgroundStyle = Key<DockBackgroundStyle>("dockBackgroundStyle", default: .liquidGlass)
    static let dockLiquidGlassFlavor = Key<DockLiquidGlassFlavor>("dockLiquidGlassFlavor", default: .cartouchePopover)
    static let dockGlassRefraction = Key<Bool>("dockGlassRefraction", default: true)
    static let dockGlassOpacity = Key<CGFloat>("dockGlassOpacity", default: 0.95)
    static let dockGlassBlurRadius = Key<CGFloat>("dockGlassBlurRadius", default: 0)
    static let dockGlassSaturation = Key<CGFloat>("dockGlassSaturation", default: 1.8)
    static let dockGlassVariant = Key<Int>("dockGlassVariant", default: 4)
    static let dockBackgroundTintOpacity = Key<CGFloat>("dockBackgroundTintOpacity", default: 0.18)
    static let dockBackgroundBorderOpacity = Key<CGFloat>("dockBackgroundBorderOpacity", default: 0.15)
    static let dockBackgroundBorderWidth = Key<CGFloat>("dockBackgroundBorderWidth", default: 1)
    static let dockBackgroundMaterial = Key<DockBackgroundMaterial>("dockBackgroundMaterial", default: .ultraThin)

    // MARK: - Preview Card Appearance Settings

    static let showWindowTitle = Key<Bool>("showWindowTitle", default: true)
    static let windowTitleVisibility = Key<WindowTitleVisibility>("windowTitleVisibility", default: .alwaysVisible)
    static let titleOverflowStyle = Key<TitleOverflowStyle>("titleOverflowStyle", default: .truncateMiddle)
    static let windowTitleFontSize = Key<WindowTitleFontSize>("windowTitleFontSize", default: .system)
    static let enabledTrafficLightButtons = Key<Set<WindowAction>>("enabledTrafficLightButtons", default: [.quit, .close, .minimize, .toggleFullScreen])
    static let useMonochromeTrafficLights = Key<Bool>("useMonochromeTrafficLights", default: false)
    static let trafficLightButtonScale = Key<CGFloat>("trafficLightButtonScale", default: 1.0)
    static let showMinimizedHiddenLabels = Key<Bool>("showMinimizedHiddenLabels", default: true)
    static let showSpaceNumber = Key<Bool>("showSpaceNumber", default: false)
    static let spaceBadgeDisplayMode = Key<SpaceBadgeDisplayMode>("spaceBadgeDisplayMode", default: .otherDesktops)

    // MARK: - Window Switcher Appearance Settings

    static let switcherShowAppHeader = Key<Bool>("switcherShowAppHeader", default: true)
    static let switcherShowWindowTitle = Key<Bool>("switcherShowWindowTitle", default: true)
    /// The app's name next to its icon (Thumbnails) or under it (App Icons). Off leaves just the icon.
    static let switcherShowAppName = Key<Bool>("switcherShowAppName", default: true)
    static let switcherWindowTitleVisibility = Key<WindowTitleVisibility>("switcherWindowTitleVisibility", default: .alwaysVisible)
    static let switcherAppIconSize = Key<CGFloat>("switcherAppIconSize", default: 0)
    /// Scales the app icon in every layout: the Thumbnails header (unless `switcherAppIconSize`
    /// sets an exact size), the Compact List rows and the App Icons cards.
    static let switcherAppIconScale = Key<CGFloat>("switcherAppIconScale", default: 1.0)
    /// Saved Density and App icon size of each layout, keyed by layout. See `LayoutSizeProfiles`.
    static let layoutPaddingMultipliers = Key<[String: Double]>("layoutPaddingMultipliers", default: [:])
    static let layoutAppIconScales = Key<[String: Double]>("layoutAppIconScales", default: [:])
    /// Width of the ring around the selected card. 0 leaves only the highlight fill.
    static let selectionBorderWidth = Key<CGFloat>("selectionBorderWidth", default: 2.5)
    static let switcherTrafficLightButtonsVisibility = Key<TrafficLightButtonsVisibility>("switcherTrafficLightButtonsVisibility", default: .dimmedOnPreviewHover)
    static let switcherEnabledTrafficLightButtons = Key<Set<WindowAction>>("switcherEnabledTrafficLightButtons", default: [.quit, .close, .minimize, .toggleFullScreen])
    static let switcherUseMonochromeTrafficLights = Key<Bool>("switcherUseMonochromeTrafficLights", default: false)
    static let switcherUseEmbeddedDockPreviewElements = Key<Bool>("switcherUseEmbeddedDockPreviewElements", default: false)
    static let switcherDisableDockStyleTrafficLights = Key<Bool>("switcherDisableDockStyleTrafficLights", default: false)

    // MARK: - Window Switcher Layout

    static let switcherMaxRows = Key<Int>("switcherMaxRows", default: 8) // For window switcher
    static let switcherIgnoreScreenLimit = Key<Bool>("switcherIgnoreScreenLimit", default: false)
    static let windowSwitcherScrollDirection = Key<WindowSwitcherScrollDirection>("windowSwitcherScrollDirection", default: .vertical)

    static let windowSwitcherPlacementStrategy = Key<WindowSwitcherPlacementStrategy>("windowSwitcherPlacementStrategy", default: .screenWithMouse)
    static let windowSwitcherControlPosition = Key<WindowSwitcherControlPosition>("windowSwitcherControlPosition", default: .topTrailing)
    static let windowSwitcherHorizontalOffsetPercent = Key<CGFloat>("windowSwitcherHorizontalOffsetPercent", default: 0)
    static let windowSwitcherVerticalOffsetPercent = Key<CGFloat>("windowSwitcherVerticalOffsetPercent", default: 0)
    static let windowSwitcherAnchorToTop = Key<Bool>("windowSwitcherAnchorToTop", default: false)
    static let enableShiftWindowSwitcherPlacement = Key<Bool>("enableShiftWindowSwitcherPlacement", default: false)
    static let pinnedScreenIdentifier = Key<String>("pinnedScreenIdentifier", default: NSScreen.main?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? String ?? "")

    // MARK: - Mouse Follows Focus

    static let mouseFollowsFocusMode = Key<MouseFollowsFocusMode>("mouseFollowsFocusMode", default: .never)

    // MARK: - Window Switcher Filters

    static let limitSwitcherToFrontmostApp = Key<Bool>("limitSwitcherToFrontmostApp", default: false)
    static let fullscreenAppBlacklist = Key<[String]>("fullscreenAppBlacklist", default: [])

    // MARK: - Filters

    static let appNameFilters = Key<[String]>("appNameFilters", default: [])
    static let windowTitleFilters = Key<[String]>("windowTitleFilters", default: [])
    static let groupedAppsInSwitcher = Key<[String]>("groupedAppsInSwitcher", default: [])
    static let customAppDirectories = Key<[String]>("customAppDirectories", default: [])
    static let disableImagePreview = Key<Bool>("disableImagePreview", default: false)
    static let lastKnownScreenRecordingPermission = Key<Bool>("lastKnownScreenRecordingPermission", default: false)
    static let debugMode = Key<Bool>("debugMode", default: false)

    // MARK: - Trackpad Gestures

    // Swipes that open, step through and dismiss the window switcher from anywhere
    static let enableTrackpadSwitcherSwipe = Key<Bool>("enableTrackpadSwitcherSwipe", default: true)
    static let trackpadSwitcherSwipeFingers = Key<Int>("trackpadSwitcherSwipeFingers", default: 3)
    static let trackpadSwitcherSwipeDirection = Key<TrackpadSwipeDirection>("trackpadSwitcherSwipeDirection", default: .vertical)
    static let trackpadSwitcherSwipeSensitivity = Key<CGFloat>("trackpadSwitcherSwipeSensitivity", default: 1.5)
    static let enableTrackpadSwipeDownToDismiss = Key<Bool>("enableTrackpadSwipeDownToDismiss", default: true)
    /// While SwitchMate is already open, a second quick 3-finger swipe up dismisses SwitchMate
    /// and opens macOS Mission Control.
    static let trackpadSwipeUpAgainForMissionControl = Key<Bool>("trackpadSwipeUpAgainForMissionControl", default: true)
    /// Keep the switcher open after lifting fingers from an opening trackpad swipe.
    /// Independent from `preventSwitcherHide`, which controls keyboard shortcut release.
    static let trackpadSwipeStaysOpen = Key<Bool>("trackpadSwipeStaysOpen", default: true)

    // MARK: - Haptic Feedback

    static let enableSwitcherHaptics = Key<Bool>("enableSwitcherHaptics", default: true)
    static let switcherHapticsStrength = Key<SwitcherHapticsStrength>("switcherHapticsStrength", default: .medium)

    // MARK: - Middle Click Action

    static let middleClickAction = Key<WindowAction>("middleClickAction", default: .close)

    // MARK: - One-press toggle (programmable mice, Stream Deck)

    /// While the switcher stays open after release, pressing the main shortcut again closes it.
    static let pressShortcutAgainToCloseSwitcher = Key<Bool>("pressShortcutAgainToCloseSwitcher", default: false)
    /// A shortcut whose first press opens the switcher (kept open) and second press closes it.
    static let switcherToggleKeybind = Key<UserKeyBind?>("switcherToggleKeybind", default: nil)
    /// A mouse button that opens and closes the switcher by itself.
    static let switcherMouseTriggerButton = Key<SwitcherMouseTriggerButton>("switcherMouseTriggerButton", default: .none)

    // MARK: - Window Preview Keyboard Shortcuts

    static let cmdShortcut1Key = Key<UInt16>("cmdShortcut1Key", default: UInt16(kVK_ANSI_W))
    static let cmdShortcut1Action = Key<WindowAction>("cmdShortcut1Action", default: .close)

    static let cmdShortcut2Key = Key<UInt16>("cmdShortcut2Key", default: UInt16(kVK_ANSI_M))
    static let cmdShortcut2Action = Key<WindowAction>("cmdShortcut2Action", default: .minimize)

    static let cmdShortcut3Key = Key<UInt16>("cmdShortcut3Key", default: UInt16(kVK_ANSI_Q))
    static let cmdShortcut3Action = Key<WindowAction>("cmdShortcut3Action", default: .quit)

    // MARK: - Window Switcher Selection Key

    static let windowSwitcherSelectionKeyCode = Key<UInt16>("windowSwitcherSelectionKeyCode", default: UInt16(kVK_Return))

    // MARK: - Alternate Window Switcher Keybind (modifier 0 = same as primary keybind)

    static let alternateKeybindKey = Key<UInt16>("alternateKeybindKey", default: 0)
    static let alternateKeybindModifierFlags = Key<Int>("alternateKeybindModifierFlags", default: 0)
    static let alternateKeybindMode = Key<SwitcherInvocationMode>("alternateKeybindMode", default: .activeAppOnly)
    static let additionalAlternateKeybinds = Key<[AlternateKeybind]>("additionalAlternateKeybinds", default: [])
}

// MARK: Display Configurations

enum WindowImageCaptureQuality: String, CaseIterable, Defaults.Serializable {
    case nominal
    case best

    var localizedName: String {
        switch self {
        case .nominal:
            String(localized: "Improved performance (nominal)", comment: "Window image capture quality option")
        case .best:
            String(localized: "Best quality (full resolution)", comment: "Window image capture quality option")
        }
    }
}

enum AppNameStyle: String, CaseIterable, Defaults.Serializable {
    case `default`
    case shadowed
    case popover

    var localizedName: String {
        switch self {
        case .default:
            String(localized: "Default", comment: "Preview title style option")
        case .shadowed:
            String(localized: "Shadowed", comment: "Preview title style option")
        case .popover:
            String(localized: "Popover", comment: "Preview title style option")
        }
    }
}

enum WindowTitleVisibility: String, CaseIterable, Defaults.Serializable {
    case whenHoveringPreview
    case alwaysVisible

    var localizedName: String {
        switch self {
        case .whenHoveringPreview:
            String(localized: "When hovering over the preview", comment: "Window title visibility option")
        case .alwaysVisible:
            String(localized: "Always visible", comment: "Window title visibility option")
        }
    }
}

enum TitleOverflowStyle: String, CaseIterable, Defaults.Serializable {
    case truncateTail
    case truncateMiddle
    case truncateHead
    case marquee

    var localizedName: String {
        switch self {
        case .truncateTail:
            String(localized: "Truncate end", comment: "Title overflow style option")
        case .truncateMiddle:
            String(localized: "Truncate middle", comment: "Title overflow style option")
        case .truncateHead:
            String(localized: "Truncate start", comment: "Title overflow style option")
        case .marquee:
            String(localized: "Marquee (scrolling)", comment: "Title overflow style option")
        }
    }
}

enum TrafficLightButtonsVisibility: String, CaseIterable, Defaults.Serializable {
    case never
    case dimmedOnPreviewHover
    case fullOpacityOnPreviewHover
    case alwaysVisible
    /// Fully hidden until the window is hovered or selected.
    case hiddenUntilHover

    var localizedName: String {
        switch self {
        case .never:
            String(localized: "Never visible", comment: "Traffic light buttons visibility option")
        case .dimmedOnPreviewHover:
            String(localized: "On window hover; Dimmed until button hover", comment: "Traffic light buttons visibility option")
        case .fullOpacityOnPreviewHover:
            String(localized: "On window hover; Full opacity", comment: "Traffic light buttons visibility option")
        case .alwaysVisible:
            String(localized: "Always visible; Full opacity", comment: "Traffic light buttons visibility option")
        case .hiddenUntilHover:
            String(localized: "Only on window hover", comment: "Traffic light buttons visibility option")
        }
    }

    /// Short chip title, ordered from most to least visible in `chipOrder`.
    var shortName: String {
        switch self {
        case .alwaysVisible: String(localized: "Always", comment: "Window buttons visibility chip")
        case .fullOpacityOnPreviewHover: String(localized: "Faint", comment: "Window buttons visibility chip")
        case .dimmedOnPreviewHover: String(localized: "Dimmed", comment: "Window buttons visibility chip")
        case .hiddenUntilHover: String(localized: "On Hover", comment: "Window buttons visibility chip")
        case .never: String(localized: "Never", comment: "Window buttons visibility chip")
        }
    }

    var localizedDescription: String {
        switch self {
        case .alwaysVisible:
            String(localized: "Buttons are always shown on every window.", comment: "Window buttons visibility description")
        case .fullOpacityOnPreviewHover:
            String(localized: "Buttons stay faint and light up when you hover or select a window.", comment: "Window buttons visibility description")
        case .dimmedOnPreviewHover:
            String(localized: "Buttons stay faint until you point at the buttons themselves.", comment: "Window buttons visibility description")
        case .hiddenUntilHover:
            String(localized: "Buttons are hidden and appear only on the window you hover or select.", comment: "Window buttons visibility description")
        case .never:
            String(localized: "Windows show no buttons.", comment: "Window buttons visibility description")
        }
    }

    static let chipOrder: [TrafficLightButtonsVisibility] = [.alwaysVisible, .fullOpacityOnPreviewHover, .dimmedOnPreviewHover, .hiddenUntilHover, .never]

    /// Opacity of the buttons on a card. `isCardActive` is a hovered or selected card; the
    /// settings preview can't be pointed at, so there a dimmed card's buttons count as pointed at
    /// once the card is active.
    func buttonOpacity(isCardActive: Bool, isPointingAtButtons: Bool, isMockPreview: Bool) -> Double {
        switch self {
        case .alwaysVisible: 1
        case .fullOpacityOnPreviewHover: isCardActive ? 1 : 0.25
        case .dimmedOnPreviewHover: isCardActive && (isPointingAtButtons || isMockPreview) ? 1 : 0.25
        case .hiddenUntilHover: isCardActive ? 1 : 0
        case .never: 0
        }
    }
}

enum WindowSwitcherPlacementStrategy: String, CaseIterable, Defaults.Serializable {
    case screenWithMouse
    case screenWithLastActiveWindow
    case pinnedToScreen

    var localizedName: String {
        switch self {
        case .screenWithMouse:
            String(localized: "Screen with mouse", comment: "Window switcher placement option")
        case .screenWithLastActiveWindow:
            String(localized: "Screen with last active window", comment: "Window switcher placement option")
        case .pinnedToScreen:
            String(localized: "Pinned to screen", comment: "Window switcher placement option")
        }
    }
}

enum MouseFollowsFocusMode: String, CaseIterable, Defaults.Serializable {
    case never
    case always
    case differentDisplayOnly

    var localizedName: String {
        switch self {
        case .never:
            String(localized: "Never", comment: "Mouse follows focus mode option")
        case .always:
            String(localized: "Always", comment: "Mouse follows focus mode option")
        case .differentDisplayOnly:
            String(localized: "Only when switching displays", comment: "Mouse follows focus mode option")
        }
    }
}

enum WindowSwitcherControlPosition: String, CaseIterable, Defaults.Serializable {
    case topLeading
    case topTrailing
    case bottomLeading
    case bottomTrailing
    case centeredTitleTopControlsBottom
    case centeredControlsTopTitleBottom
    case diagonalTopLeftBottomRight
    case diagonalTopRightBottomLeft
    case diagonalBottomLeftTopRight
    case diagonalBottomRightTopLeft
    case parallelTopLeftBottomLeft
    case parallelTopRightBottomRight
    case parallelBottomLeftTopLeft
    case parallelBottomRightTopRight

    var localizedName: String {
        switch self {
        case .topLeading:
            String(localized: "At top - Title on left, controls on right")
        case .topTrailing:
            String(localized: "At top - Controls on left, title on right")
        case .bottomLeading:
            String(localized: "At bottom - Title on left, controls on right")
        case .bottomTrailing:
            String(localized: "At bottom - Controls on left, title on right")
        case .centeredTitleTopControlsBottom:
            String(localized: "Centered - Title top, controls bottom")
        case .centeredControlsTopTitleBottom:
            String(localized: "Centered - Controls top, title bottom")
        case .diagonalTopLeftBottomRight:
            String(localized: "Diagonal - Title top left, controls bottom right")
        case .diagonalTopRightBottomLeft:
            String(localized: "Diagonal - Title top right, controls bottom left")
        case .diagonalBottomLeftTopRight:
            String(localized: "Diagonal - Title bottom left, controls top right")
        case .diagonalBottomRightTopLeft:
            String(localized: "Diagonal - Title bottom right, controls top left")
        case .parallelTopLeftBottomLeft:
            String(localized: "Parallel - Title top left, controls bottom left")
        case .parallelTopRightBottomRight:
            String(localized: "Parallel - Title top right, controls bottom right")
        case .parallelBottomLeftTopLeft:
            String(localized: "Parallel - Title bottom left, controls top left")
        case .parallelBottomRightTopRight:
            String(localized: "Parallel - Title bottom right, controls top right")
        }
    }

    var showsOnTop: Bool {
        switch self {
        case .topLeading, .topTrailing,
             .centeredTitleTopControlsBottom, .centeredControlsTopTitleBottom,
             .diagonalTopLeftBottomRight, .diagonalTopRightBottomLeft,
             .diagonalBottomLeftTopRight, .diagonalBottomRightTopLeft,
             .parallelTopLeftBottomLeft, .parallelTopRightBottomRight,
             .parallelBottomLeftTopLeft, .parallelBottomRightTopRight:
            true
        case .bottomLeading, .bottomTrailing:
            false
        }
    }

    var showsOnBottom: Bool {
        switch self {
        case .bottomLeading, .bottomTrailing,
             .centeredTitleTopControlsBottom, .centeredControlsTopTitleBottom,
             .diagonalTopLeftBottomRight, .diagonalTopRightBottomLeft,
             .diagonalBottomLeftTopRight, .diagonalBottomRightTopLeft,
             .parallelTopLeftBottomLeft, .parallelTopRightBottomRight,
             .parallelBottomLeftTopLeft, .parallelBottomRightTopRight:
            true
        case .topLeading, .topTrailing:
            false
        }
    }

    /// Total height added by toolbar row(s) for this position (~38px per row)
    var toolbarHeightOffset: CGFloat {
        let rowHeight: CGFloat = 38
        var offset: CGFloat = 0
        if showsOnTop { offset += rowHeight }
        if showsOnBottom { offset += rowHeight }
        return offset
    }

    var isCentered: Bool {
        switch self {
        case .centeredTitleTopControlsBottom, .centeredControlsTopTitleBottom:
            true
        default:
            false
        }
    }

    var topConfiguration: (isLeadingControls: Bool, showTitle: Bool, showControls: Bool) {
        switch self {
        case .topLeading, .bottomLeading:
            (false, true, true)
        case .topTrailing, .bottomTrailing:
            (true, true, true)
        case .centeredTitleTopControlsBottom:
            (false, true, false)
        case .centeredControlsTopTitleBottom:
            (false, false, true)
        case .diagonalTopLeftBottomRight, .parallelTopLeftBottomLeft:
            (false, true, false)
        case .diagonalTopRightBottomLeft, .parallelTopRightBottomRight:
            (true, true, false)
        case .diagonalBottomLeftTopRight, .parallelBottomRightTopRight:
            (false, false, true)
        case .diagonalBottomRightTopLeft, .parallelBottomLeftTopLeft:
            (true, false, true)
        }
    }

    var bottomConfiguration: (isLeadingControls: Bool, showTitle: Bool, showControls: Bool) {
        switch self {
        case .topLeading, .bottomLeading:
            (false, true, true)
        case .topTrailing, .bottomTrailing:
            (true, true, true)
        case .centeredTitleTopControlsBottom:
            (false, false, true)
        case .centeredControlsTopTitleBottom:
            (false, true, false)
        case .diagonalTopLeftBottomRight:
            (false, false, true)
        case .diagonalTopRightBottomLeft:
            (true, false, true)
        case .diagonalBottomLeftTopRight:
            (false, true, false)
        case .diagonalBottomRightTopLeft:
            (true, true, false)
        case .parallelTopLeftBottomLeft:
            (true, false, true) // controls on left
        case .parallelTopRightBottomRight:
            (false, false, true) // controls on right
        case .parallelBottomLeftTopLeft:
            (false, true, false) // title on left
        case .parallelBottomRightTopRight:
            (true, true, false) // title on right
        }
    }
}

// MARK: Action Configurations

enum SwitcherHapticsStrength: String, CaseIterable, Defaults.Serializable {
    case light
    case medium
    case strong

    var localizedName: String {
        switch self {
        case .light: String(localized: "Light")
        case .medium: String(localized: "Medium")
        case .strong: String(localized: "Strong")
        }
    }
}

enum TrackpadSwipeDirection: String, CaseIterable, Defaults.Serializable {
    case horizontal
    case vertical

    var localizedName: String {
        switch self {
        case .horizontal:
            String(localized: "Left or right", comment: "Trackpad swipe direction option")
        case .vertical:
            String(localized: "Up or down", comment: "Trackpad swipe direction option")
        }
    }
}

enum WindowSwitcherScrollDirection: String, CaseIterable, Defaults.Serializable {
    case horizontal
    case vertical

    var localizedName: String {
        switch self {
        case .horizontal:
            String(localized: "Horizontal", comment: "Scroll direction option")
        case .vertical:
            String(localized: "Vertical", comment: "Scroll direction option")
        }
    }
}

/// How the window switcher draws its entries.
enum WindowSwitcherLayout: String, CaseIterable, Defaults.Serializable, Identifiable {
    /// Window thumbnails (live or static). Falls back to the compact list when previews can't be shown.
    case thumbnails
    /// Rows with the app icon and window title.
    case compactList
    /// Large app icons with the window title underneath. Needs no Screen Recording permission.
    case appIcons

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .thumbnails:
            String(localized: "Thumbnails", comment: "Window switcher layout option")
        case .compactList:
            String(localized: "Compact List", comment: "Window switcher layout option")
        case .appIcons:
            String(localized: "App Icons", comment: "Window switcher layout option")
        }
    }

    /// Size of one card in the App Icons layout. It is also the grid cell that keyboard
    /// navigation and row chunking use, so both agree on the number of columns.
    static var appIconCardSize: CGSize {
        appIconCardSize(
            iconScale: Defaults[.switcherAppIconScale],
            showsLabels: appIconCardShowsLabels(
                showAppName: Defaults[.switcherShowAppName],
                showWindowTitle: Defaults[.switcherShowWindowTitle]
            )
        )
    }

    /// A card grows with its icon so the title keeps the same room. Without labels (app name and
    /// subtitle both off) the card drops the label rows and is just the icon.
    static func appIconCardSize(iconScale: CGFloat, showsLabels: Bool = true) -> CGSize {
        let extra = appIconSize(iconScale: iconScale) - baseAppIconSize
        return CGSize(width: 132 + extra, height: (showsLabels ? 148 : 112) + extra)
    }

    /// App Icons cards have text under the icon unless both the app name and the subtitle are off.
    static func appIconCardShowsLabels(showAppName: Bool, showWindowTitle: Bool) -> Bool {
        showAppName || showWindowTitle
    }

    static func appIconSize(iconScale: CGFloat) -> CGFloat {
        (baseAppIconSize * min(max(iconScale, 0.5), 2)).rounded()
    }

    private static let baseAppIconSize: CGFloat = 72
    /// Gap between App Icons cards, in both directions.
    static let appIconCardSpacing: CGFloat = 10

    /// The layout the switcher actually draws. Thumbnails fall back to the compact list when
    /// window images are turned off or can't be captured, or when the window count reaches the
    /// compact threshold (0 disables it). The other layouts never need window images.
    func resolved(
        disableImagePreview: Bool,
        hasScreenRecordingPermission: Bool,
        compactThreshold: Int,
        windowCount: Int
    ) -> WindowSwitcherLayout {
        guard self == .thumbnails else { return self }
        if disableImagePreview || !hasScreenRecordingPermission { return .compactList }
        if compactThreshold > 0, windowCount >= compactThreshold { return .compactList }
        return .thumbnails
    }

    /// `resolved` with the current settings.
    static func current(hasScreenRecordingPermission: Bool, windowCount: Int) -> WindowSwitcherLayout {
        Defaults[.windowSwitcherLayout].resolved(
            disableImagePreview: Defaults[.disableImagePreview],
            hasScreenRecordingPermission: hasScreenRecordingPermission,
            compactThreshold: Defaults[.windowSwitcherCompactThreshold],
            windowCount: windowCount
        )
    }
}

enum WindowPreviewSortOrder: String, CaseIterable, Defaults.Serializable, Identifiable {
    case recentlyUsed
    case creationOrder
    case screenPosition
    case alphabeticalByTitle
    case alphabeticalByAppName

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .recentlyUsed:
            String(localized: "Recently used", comment: "Window preview sort order option")
        case .creationOrder:
            String(localized: "Creation order (fixed)", comment: "Window preview sort order option")
        case .screenPosition:
            String(localized: "Screen position (left to right)", comment: "Window preview sort order option")
        case .alphabeticalByTitle:
            String(localized: "Alphabetical by title", comment: "Window preview sort order option")
        case .alphabeticalByAppName:
            String(localized: "Grouped by app name", comment: "Window preview sort order option")
        }
    }
}

enum SwitcherInvocationMode: String, CaseIterable, Codable, Defaults.Serializable, Defaults.PreferRawRepresentable, Identifiable {
    case allWindows
    case activeAppOnly
    case currentSpaceOnly
    case activeAppCurrentSpace

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .allWindows:
            String(localized: "All Windows", comment: "Switcher invocation mode")
        case .activeAppOnly:
            String(localized: "Active App Only", comment: "Switcher invocation mode")
        case .currentSpaceOnly:
            String(localized: "Current Space Only", comment: "Switcher invocation mode")
        case .activeAppCurrentSpace:
            String(localized: "Active App + Current Space", comment: "Switcher invocation mode")
        }
    }

    var localizedDescription: String {
        switch self {
        case .allWindows:
            String(localized: "Uses your default window switcher settings", comment: "Switcher invocation mode description")
        case .activeAppOnly:
            String(localized: "Shows only windows from the frontmost application", comment: "Switcher invocation mode description")
        case .currentSpaceOnly:
            String(localized: "Shows only windows from the current Space", comment: "Switcher invocation mode description")
        case .activeAppCurrentSpace:
            String(localized: "Shows only windows from the frontmost app in the current Space", comment: "Switcher invocation mode description")
        }
    }
}

enum LivePreviewQuality: String, CaseIterable, Defaults.Serializable, Identifiable {
    case thumbnail
    case low
    case standard
    case high
    case retina
    case native

    var id: String { rawValue }

    var scaleFactor: Int {
        switch self {
        case .thumbnail: 1
        case .low: 1
        case .standard: 1
        case .high: 1
        case .retina: 2
        case .native: 2
        }
    }

    var useFullResolution: Bool {
        switch self {
        case .thumbnail, .low: false
        case .standard, .high, .retina, .native: true
        }
    }

    var maxDimension: Int {
        switch self {
        case .thumbnail: 320
        case .low: 480
        case .standard: 640
        case .high: 960
        case .retina: 1280
        case .native: 0 // No limit
        }
    }

    var localizedName: String {
        switch self {
        case .thumbnail:
            String(localized: "Thumbnail (320px)")
        case .low:
            String(localized: "Low (480px)")
        case .standard:
            String(localized: "Standard (640px)")
        case .high:
            String(localized: "High (960px)")
        case .retina:
            String(localized: "Retina (1280px)")
        case .native:
            String(localized: "Native (Best)")
        }
    }
}

enum LivePreviewFrameRate: String, CaseIterable, Defaults.Serializable, Identifiable {
    case fps5
    case fps10
    case fps15
    case fps24
    case fps30
    case fps60
    case fps120

    var id: String { rawValue }

    var frameRate: Int32 {
        switch self {
        case .fps5: 5
        case .fps10: 10
        case .fps15: 15
        case .fps24: 24
        case .fps30: 30
        case .fps60: 60
        case .fps120: 120
        }
    }

    var localizedName: String {
        switch self {
        case .fps5:
            String(localized: "5 FPS")
        case .fps10:
            String(localized: "10 FPS")
        case .fps15:
            String(localized: "15 FPS")
        case .fps24:
            String(localized: "24 FPS")
        case .fps30:
            String(localized: "30 FPS")
        case .fps60:
            String(localized: "60 FPS")
        case .fps120:
            String(localized: "120 FPS (ProMotion)")
        }
    }
}

enum CompactModeTitleFormat: String, CaseIterable, Defaults.Serializable, Identifiable {
    case appNameAndTitle // App name on top, window title below
    case titleOnly // Window title only (or app name if no title)
    case appNameOnly // App name only

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .appNameAndTitle:
            String(localized: "App Name + Window Title")
        case .titleOnly:
            String(localized: "Window Title Only")
        case .appNameOnly:
            String(localized: "App Name Only")
        }
    }
}

enum WindowTitleFontSize: Int, CaseIterable, Defaults.Serializable, Identifiable {
    case system = 0
    case caption2 = 1
    case caption = 2
    case footnote = 3
    case subheadline = 4
    case body = 5
    case headline = 6
    case title3 = 7
    case title2 = 8
    case title = 9

    var id: Int { rawValue }

    var localizedName: String {
        switch self {
        case .system:
            String(localized: "System Default", comment: "Window title font size option")
        case .caption2:
            String(localized: "Caption 2", comment: "Window title font size option")
        case .caption:
            String(localized: "Caption", comment: "Window title font size option")
        case .footnote:
            String(localized: "Footnote", comment: "Window title font size option")
        case .subheadline:
            String(localized: "Subheadline", comment: "Window title font size option")
        case .body:
            String(localized: "Body", comment: "Window title font size option")
        case .headline:
            String(localized: "Headline", comment: "Window title font size option")
        case .title3:
            String(localized: "Title 3", comment: "Window title font size option")
        case .title2:
            String(localized: "Title 2", comment: "Window title font size option")
        case .title:
            String(localized: "Title", comment: "Window title font size option")
        }
    }

    var font: Font {
        switch self {
        case .system: .subheadline
        case .caption2: .caption2
        case .caption: .caption
        case .footnote: .footnote
        case .subheadline: .subheadline
        case .body: .body
        case .headline: .headline
        case .title3: .title3
        case .title2: .title2
        case .title: .title
        }
    }
}

enum CompactModeItemSize: Int, CaseIterable, Defaults.Serializable, Identifiable {
    case xSmall = 0
    case small = 1
    case medium = 2
    case large = 3
    case xLarge = 4
    case xxLarge = 5
    case xxxLarge = 6

    var id: Int { rawValue }

    var localizedName: String {
        switch self {
        case .xSmall:
            String(localized: "X-Small", comment: "Compact mode item size option")
        case .small:
            String(localized: "Small", comment: "Compact mode item size option")
        case .medium:
            String(localized: "Medium", comment: "Compact mode item size option")
        case .large:
            String(localized: "Large", comment: "Compact mode item size option")
        case .xLarge:
            String(localized: "X-Large", comment: "Compact mode item size option")
        case .xxLarge:
            String(localized: "2X-Large", comment: "Compact mode item size option")
        case .xxxLarge:
            String(localized: "3X-Large", comment: "Compact mode item size option")
        }
    }

    var primaryFont: Font {
        switch self {
        case .xSmall: .caption.weight(.medium)
        case .small: .callout.weight(.medium)
        case .medium: .system(size: 13, weight: .medium)
        case .large: .body.weight(.medium)
        case .xLarge: .title3.weight(.medium)
        case .xxLarge: .title2.weight(.medium)
        case .xxxLarge: .title.weight(.medium)
        }
    }

    var secondaryFont: Font {
        switch self {
        case .xSmall: .caption2
        case .small: .caption
        case .medium: .system(size: 11)
        case .large: .callout
        case .xLarge: .body
        case .xxLarge: .headline
        case .xxxLarge: .title3
        }
    }

    var iconSize: CGFloat {
        switch self {
        case .xSmall: 24
        case .small: 28
        case .medium: 32
        case .large: 36
        case .xLarge: 40
        case .xxLarge: 48
        case .xxxLarge: 56
        }
    }

    var rowHeight: CGFloat {
        switch self {
        case .xSmall: 36
        case .small: 40
        case .medium: 48
        case .large: 52
        case .xLarge: 56
        case .xxLarge: 64
        case .xxxLarge: 72
        }
    }
}

enum AppAppearanceMode: String, CaseIterable, Defaults.Serializable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .system:
            String(localized: "System", comment: "App appearance mode option")
        case .light:
            String(localized: "Light", comment: "App appearance mode option")
        case .dark:
            String(localized: "Dark", comment: "App appearance mode option")
        }
    }
}

/// Window Switcher live preview scope - determines which windows get live preview
enum WindowSwitcherLivePreviewScope: String, CaseIterable, Defaults.Serializable, Identifiable {
    case selectedWindowOnly
    case selectedAppWindows
    case allWindows

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .selectedWindowOnly:
            String(localized: "Selected Window Only")
        case .selectedAppWindows:
            String(localized: "Selected App's Windows")
        case .allWindows:
            String(localized: "All Windows")
        }
    }

    var localizedDescription: String {
        switch self {
        case .selectedWindowOnly:
            String(localized: "Only the currently selected window gets live preview")
        case .selectedAppWindows:
            String(localized: "All windows from the selected app get live preview")
        case .allWindows:
            String(localized: "All windows get live preview (may cause lag with many windows)")
        }
    }
}

// MARK: - Switcher Background

enum DockBackgroundMaterial: String, CaseIterable, Defaults.Serializable {
    case ultraThin, thin, regular, thick, ultraThick

    var displayName: String {
        switch self {
        case .ultraThin:
            String(localized: "Ultra Thin", comment: "Dock background material thickness option")
        case .thin:
            String(localized: "Thin", comment: "Dock background material thickness option")
        case .regular:
            String(localized: "Regular", comment: "Dock background material thickness option")
        case .thick:
            String(localized: "Thick", comment: "Dock background material thickness option")
        case .ultraThick:
            String(localized: "Ultra Thick", comment: "Dock background material thickness option")
        }
    }

    var swiftUIMaterial: Material {
        switch self {
        case .ultraThin: .ultraThinMaterial
        case .thin: .thinMaterial
        case .regular: .regularMaterial
        case .thick: .thickMaterial
        case .ultraThick: .ultraThickMaterial
        }
    }
}

enum DockBackgroundStyle: String, CaseIterable, Defaults.Serializable {
    case liquidGlass
    case frostedMaterial
    case clear

    var displayName: String {
        switch self {
        case .liquidGlass:
            String(localized: "Liquid Glass", comment: "Dock background style option")
        case .frostedMaterial:
            String(localized: "Frosted", comment: "Dock background style option")
        case .clear:
            String(localized: "Clear", comment: "Dock background style option")
        }
    }

    @available(macOS 26.0, *)
    static var allAvailable: [DockBackgroundStyle] { allCases }

    static var preTahoe: [DockBackgroundStyle] { [.frostedMaterial, .clear] }
}

enum DockLiquidGlassFlavor: String, CaseIterable, Defaults.Serializable {
    case dock
    case controlCenter
    case notificationCenter
    case regular
    case sidebar
    case widgets
    case appIcons
    case avPlayer
    case monogram
    case loupe
    case keyboard
    case clearGlass
    case siriSnippet
    case camera
    case cartouchePopover
    case siri
    case menu
}
