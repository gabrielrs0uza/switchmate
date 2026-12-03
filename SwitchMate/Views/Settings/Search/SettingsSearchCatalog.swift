import Foundation

enum SettingsSearchCatalog {
    static let items: [SettingsSearchItem] = generalItems + windowSwitcherItems + gestureItems
        + appearanceItems + glassItems + keybindItems + filtersItems + advancedItems + supportItems + visualItems

    // MARK: - Visual controls added with the five-tab layout

    private static let visualItems: [SettingsSearchItem] = [
        SettingsSearchItem(
            id: "appearance.thumbnailSize",
            title: String(localized: "Thumbnail size"),
            description: String(localized: "Small, medium, large or extra large window thumbnails. Fine-tune width and height in Advanced."),
            keywords: ["size", "small", "medium", "large", "big", "thumbnail", "preview", "width"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Size"),
            icon: "rectangle.expand.vertical"
        ),
        SettingsSearchItem(
            id: "appearance.density",
            title: String(localized: "Density"),
            description: String(localized: "How much space the switcher leaves around and between windows."),
            keywords: ["spacing", "padding", "compact", "comfortable", "spacious", "density", "gap"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Size"),
            icon: "square.grid.3x3"
        ),
        SettingsSearchItem(
            id: "switcher.interactionStyle",
            title: String(localized: "Interaction style"),
            description: String(localized: "Apply a ready-made setup across Keyboard, Trackpad, and Search: Classic Keyboard, Hybrid, or Stay Open & Search."),
            keywords: ["style", "mode", "preset", "classic", "keyboard", "hybrid", "stay open", "launcher", "quick setup", "setup"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Interaction Style"),
            icon: "wand.and.stars"
        ),
        SettingsSearchItem(
            id: "trackpad.swipeStaysOpen",
            title: String(localized: "When you lift fingers"),
            description: String(localized: "Choose whether lifting your fingers after a trackpad swipe switches immediately or keeps SwitchMate open with Search."),
            keywords: ["trackpad", "lift", "fingers", "stay open", "sticky", "release", "switch", "swipe"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Trackpad Gestures"),
            icon: "hand.point.up"
        ),
        SettingsSearchItem(
            id: "trackpad.mouseTriggerButton",
            title: String(localized: "Direct mouse button"),
            description: String(localized: "Open SwitchMate with the middle, Back or Forward mouse button and close it with the next click."),
            keywords: ["mouse", "button", "direct", "middle click", "middle", "back", "forward", "button 4", "button 5", "toggle", "open", "close", "mission control", "mx master", "logitech", "trigger"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Open with Mouse"),
            icon: "computermouse"
        ),
        SettingsSearchItem(
            id: "trackpad.toggleShortcut",
            title: String(localized: "Toggle shortcut (programmable mouse)"),
            description: String(localized: "1st press opens SwitchMate and keeps it open with Search; 2nd press closes it."),
            keywords: ["toggle", "shortcut", "keybind", "hotkey", "open", "close", "mouse", "mx master", "logitech", "logi options", "stream deck", "mission control", "programmable"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Open with Mouse"),
            icon: "command"
        ),
        SettingsSearchItem(
            id: "trackpad.programmableMouseTip",
            title: String(localized: "Programmable mouse setup"),
            description: String(localized: "Bind any mouse button to the Toggle shortcut in Logi Options+ or your mouse app: 1 click opens with Search, 2nd click closes."),
            keywords: ["mouse", "mx master", "logitech", "logi options", "razer", "stream deck", "programmable", "configurable", "gaming mouse", "button", "mission control", "toggle", "close"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Open with Mouse"),
            icon: "computermouse.fill"
        ),
        SettingsSearchItem(
            id: "keyboard.toggleShortcut",
            title: String(localized: "Stay-open toggle shortcut"),
            description: String(localized: "1st press opens SwitchMate and keeps it open with Search; 2nd press closes it. Independent from your main shortcut."),
            keywords: ["toggle", "shortcut", "keybind", "hotkey", "open", "close", "stay open", "launcher", "mouse", "mx master", "logitech", "stream deck", "mission control"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Stay-Open Toggle Shortcut"),
            icon: "command"
        ),
        SettingsSearchItem(
            id: "keyboard.pressShortcutAgainToClose",
            title: String(localized: "Press shortcut again to close"),
            description: String(localized: "While the keyboard shortcut stays open, pressing it again closes SwitchMate, like Mission Control."),
            keywords: ["close", "dismiss", "toggle", "press again", "second press", "shortcut", "alt tab", "mission control", "mouse", "mx master", "logitech", "sticky", "stay open"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Switcher Shortcut"),
            icon: "arrow.uturn.backward"
        ),
        SettingsSearchItem(
            id: "trackpad.hoverAutoScrollSpeed",
            title: String(localized: "Hover auto-scroll speed"),
            description: String(localized: "How fast the switcher scrolls while the pointer rests near its edge."),
            keywords: ["scroll", "hover", "mouse", "speed", "edge"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Advanced · Mouse"),
            icon: "arrow.left.and.right",
            isAdvanced: true
        ),
    ]

    // MARK: - General

    private static let generalItems: [SettingsSearchItem] = [
        SettingsSearchItem(
            id: "general.launchAtLogin",
            title: String(localized: "Launch SwitchMate at login"),
            keywords: ["startup", "boot", "open", "auto"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Startup"),
            icon: "power"
        ),
        SettingsSearchItem(
            id: "general.menuBarIcon",
            title: String(localized: "Show menu bar icon"),
            keywords: ["status", "tray", "menu"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Startup"),
            icon: "menubar.rectangle"
        ),
        SettingsSearchItem(
            id: "general.reduceMotion",
            title: String(localized: "Reduce motion"),
            keywords: ["animation", "animations", "motion", "accessibility"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Startup"),
            icon: "figure.roll"
        ),
        SettingsSearchItem(
            id: "general.showSettingDescriptions",
            title: String(localized: "Show setting descriptions"),
            description: String(localized: "Explain what each setting does underneath its row."),
            keywords: ["captions", "descriptions", "explanations", "hide", "simple"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · App"),
            icon: "text.bubble",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "general.sortMinimized",
            title: String(localized: "Sort minimized/hidden windows to end"),
            description: String(localized: "Minimized and hidden windows appear after all visible windows in the switcher."),
            keywords: ["sort", "minimized", "hidden", "order"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Windows"),
            icon: "arrow.down.to.line",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "general.exportSettings",
            title: String(localized: "Export Settings…"),
            description: String(localized: "Settings are saved as a JSON file you can keep in iCloud Drive or a dotfiles repository. Importing replaces your current settings and restarts SwitchMate."),
            keywords: ["backup", "export", "save", "json", "sync", "dotfiles", "icloud"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Backup"),
            icon: "square.and.arrow.up"
        ),
        SettingsSearchItem(
            id: "general.importSettings",
            title: String(localized: "Import Settings…"),
            keywords: ["backup", "import", "restore", "load", "json", "migrate", "transfer"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Backup"),
            icon: "square.and.arrow.down"
        ),
    ]

    // MARK: - Window Switcher

    private static let windowSwitcherItems: [SettingsSearchItem] = [
        SettingsSearchItem(
            id: "windowSwitcher.enable",
            title: String(localized: "Window switcher on"),
            description: String(localized: "The Window Switcher (often Alt/Cmd-Tab) lets you quickly cycle between open app windows with a keyboard shortcut."),
            keywords: ["switcher", "alt tab", "window"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · App"),
            icon: "uiwindow.split.2x1",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "windowSwitcher.instant",
            title: String(localized: "Show the switcher instantly"),
            description: String(localized: "May feel snappier but can cause flickering if you quickly release the key."),
            keywords: ["instant", "fast", "speed", "flicker"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Behavior"),
            icon: "bolt",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "windowSwitcher.releaseToSelect",
            title: String(localized: "When you let go (switch on release or stay open)"),
            description: String(localized: "Choose whether releasing the keyboard shortcut switches immediately or keeps SwitchMate open until you pick."),
            keywords: ["release", "select", "key", "lift", "sticky", "stay open", "let go", "keyboard"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Switcher Shortcut"),
            icon: "hand.raised"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.startOnSecond",
            title: String(localized: "Start on the second window"),
            description: String(localized: "Highlight the second window instead of the first when opening."),
            keywords: ["second", "start", "classic", "ordering"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Show Windows From"),
            icon: "2.circle"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.mouseFollowsFocus",
            title: String(localized: "Mouse follows focus", comment: "Mouse follows focus setting label"),
            description: String(localized: "Move the cursor to the center of the selected window."),
            keywords: ["mouse", "cursor", "warp", "teleport", "focus"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Behavior"),
            icon: "computermouse",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "windowSwitcher.currentSpaceOnly",
            title: String(localized: "Spaces: all or current Space"),
            description: String(localized: "Only display windows that are in the current virtual desktop/Space."),
            keywords: ["space", "desktop", "virtual", "spaces"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Show Windows From"),
            icon: "rectangle.on.rectangle"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.currentMonitorOnly",
            title: String(localized: "Displays: all or display with pointer"),
            description: String(localized: "Only display windows that are on the same display as the mouse cursor."),
            keywords: ["monitor", "display", "screen", "pointer", "cursor"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Show Windows From"),
            icon: "display"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.limitToFrontmost",
            title: String(localized: "Apps: all or active app only"),
            description: String(localized: "Only show windows from the currently active/frontmost application."),
            keywords: ["frontmost", "active", "limit", "current", "app"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Show Windows From"),
            icon: "app.dashed"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.includeHidden",
            title: String(localized: "Include hidden and minimized windows"),
            keywords: ["hidden", "minimized", "include"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Show Windows From"),
            icon: "eye.slash"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.showWindowless",
            title: String(localized: "Show running apps with no open windows"),
            description: String(localized: "Regular apps without any windows will appear as icon-only entries at the end."),
            keywords: ["windowless", "running", "empty", "icon"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Windows"),
            icon: "macwindow.badge.plus",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "windowSwitcher.collapseNativeTabs",
            title: String(localized: "Collapse native tabs into a single window"),
            description: String(localized: "Show one entry for apps that use native macOS window tabs (e.g. Ghostty, Finder, Terminal) instead of one entry per tab."),
            keywords: ["tab", "tabs", "native", "collapse", "ghostty", "finder", "terminal"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Windows"),
            icon: "square.on.square",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "windowSwitcher.enableSearch",
            title: String(localized: "Search bar"),
            description: String(localized: "Show the search bar when staying open, always, or turn it off."),
            keywords: ["search", "find", "filter", "type", "bar", "field", "hide", "remove", "when staying open", "always", "off"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Search & App Launcher"),
            icon: "magnifyingglass"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.launchApps",
            title: String(localized: "Launch apps from search"),
            description: String(localized: "Typing also finds installed apps that aren't open. Pick one and press Return to launch it."),
            keywords: ["launch", "open", "apps", "applications", "installed", "spotlight", "launcher", "search", "run"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Search & App Launcher"),
            icon: "arrow.up.forward.app"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.focusSearch",
            title: String(localized: "Focus search when staying open"),
            description: String(localized: "Places the cursor in the search bar automatically when SwitchMate stays open. Never affects hold-and-release."),
            keywords: ["focus", "search", "auto", "bar", "stay open"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Search & App Launcher"),
            icon: "text.cursor"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.showMissionControlButton",
            title: String(localized: "Show Mission Control button"),
            description: String(localized: "Adds a quick Mission Control button beside the top bar (also available anytime via ⌘↑)."),
            keywords: ["mission control", "desktops", "spaces", "expose", "button", "top bar", "search bar", "cmd up"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Search & App Launcher"),
            icon: "rectangle.3.group"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.mouseHover",
            title: String(localized: "Select by hovering"),
            description: String(localized: "Select and scroll to windows when hovering with mouse."),
            keywords: ["mouse", "hover", "select"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Mouse"),
            icon: "cursorarrow"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.sortOrder",
            title: String(localized: "Window sort order"),
            keywords: ["sort", "order", "arrange"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Order"),
            icon: "arrow.up.arrow.down",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "windowSwitcher.groupByApp",
            title: String(localized: "Group windows by app"),
            description: String(localized: "Selected apps show only their most recent window. All windows shown in active-app-only mode."),
            keywords: ["group", "app", "bundle"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Order"),
            icon: "square.stack",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "windowSwitcher.placement",
            title: String(localized: "Show on screen"),
            keywords: ["placement", "screen", "position", "where"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Show On"),
            icon: "rectangle.center.inset.filled"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.offsetPosition",
            title: String(localized: "Offset position"),
            keywords: ["offset", "shift", "move", "position"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Placement"),
            icon: "arrow.up.left.and.arrow.down.right",
            isAdvanced: true
        ),
    ]

    // MARK: - Gestures

    private static let gestureItems: [SettingsSearchItem] = [
        SettingsSearchItem(
            id: "gestures.trackpadSwitcherSwipe",
            title: String(localized: "Open the switcher with a trackpad swipe"),
            description: String(localized: "Swipe to open the switcher. Keep your fingers down and slide left or right to select a window, then lift to switch."),
            keywords: ["trackpad", "swipe", "three finger", "four finger", "gesture", "switcher", "alt tab"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Trackpad Gestures"),
            icon: "hand.draw"
        ),
        SettingsSearchItem(
            id: "gestures.trackpadSwitcherSwipeFingers",
            title: String(localized: "Swipe fingers (3 or 4)"),
            keywords: ["trackpad", "fingers", "three", "four", "swipe", "gesture", "three finger", "four finger"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Trackpad Gestures"),
            icon: "hand.raised"
        ),
        SettingsSearchItem(
            id: "gestures.trackpadSwitcherSwipeDirection",
            title: String(localized: "Swipe direction"),
            keywords: ["trackpad", "direction", "horizontal", "vertical", "swipe"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Trackpad Gestures"),
            icon: "arrow.left.and.right"
        ),
        SettingsSearchItem(
            id: "gestures.trackpadSwitcherSwipeSensitivity",
            title: String(localized: "Swipe length"),
            description: String(localized: "Higher values open the switcher and change the selection with shorter swipes."),
            keywords: ["trackpad", "sensitivity", "swipe", "distance", "speed", "short", "long"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Trackpad Gestures"),
            icon: "slider.horizontal.3"
        ),
        SettingsSearchItem(
            id: "gestures.trackpadSwipeDownToDismiss",
            title: String(localized: "Swipe down to dismiss"),
            description: String(localized: "While the switcher is open, a quick three-finger swipe down closes it without switching windows. Works no matter how the switcher was opened."),
            keywords: ["cancel", "collapse", "dismiss", "down", "three fingers", "trackpad", "swipe", "close", "gesture", "three finger"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Trackpad Gestures"),
            icon: "hand.draw"
        ),
        SettingsSearchItem(
            id: "gestures.trackpadSwipeUpForMissionControl",
            title: String(localized: "Swipe up again to open Mission Control"),
            description: String(localized: "While SwitchMate is already open, a second quick three-finger swipe up dismisses SwitchMate and opens macOS Mission Control."),
            keywords: ["mission control", "trackpad", "swipe", "swipe up", "second swipe", "three fingers", "three finger", "gesture", "desktops", "spaces", "escalate"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Trackpad Gestures"),
            icon: "rectangle.3.group"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.enableSwitcherHaptics",
            title: String(localized: "Haptic feedback"),
            description: String(localized: "Taps the trackpad when the switcher opens, when the selection moves and when the switcher closes. Requires a Force Touch trackpad."),
            keywords: ["haptics", "vibration", "trackpad", "feedback", "force touch", "tap", "feel", "taptic"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Haptic Feedback"),
            icon: "hand.tap"
        ),
        SettingsSearchItem(
            id: "windowSwitcher.switcherHapticsStrength",
            title: String(localized: "Haptic strength"),
            keywords: ["light", "medium", "strong", "intensity", "haptics", "feedback", "feel", "vibration", "taptic"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Haptic Feedback"),
            icon: "waveform"
        ),
    ]

    // MARK: - Appearance

    private static let appearanceItems: [SettingsSearchItem] = [
        // Switcher Layout
        SettingsSearchItem(
            id: "appearance.switcherLayout",
            title: String(localized: "Layout"),
            description: String(localized: "Thumbnails show a picture of each window, Compact List a row with the app icon and title, and App Icons a large app icon with the window title underneath."),
            keywords: ["layout", "style", "thumbnails", "compact", "list", "app icons", "icons", "alttab", "compact list"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Layout"),
            icon: "square.grid.2x2"
        ),
        // Window Preview Size
        SettingsSearchItem(
            id: "appearance.lockAspect",
            title: String(localized: "Lock aspect ratio (16:10)"),
            keywords: ["aspect", "ratio", "lock", "16:10"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Thumbnails & Spacing"),
            icon: "aspectratio",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.dynamicSizing",
            title: String(localized: "Dynamic image sizing"),
            description: String(localized: "Scale previews to match actual window proportions instead of using fixed dimensions."),
            keywords: ["dynamic", "scale", "size", "proportional"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Thumbnails & Spacing"),
            icon: "arrow.up.left.and.arrow.down.right",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.previewWidth",
            title: String(localized: "Preview Width"),
            keywords: ["width", "size", "preview"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Thumbnails & Spacing"),
            icon: "arrow.left.and.right",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.previewHeight",
            title: String(localized: "Preview Height"),
            keywords: ["height", "size", "preview"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Thumbnails & Spacing"),
            icon: "arrow.up.and.down",
            isAdvanced: true
        ),
        // Background
        SettingsSearchItem(
            id: "appearance.backgroundStyle",
            title: String(localized: "Background style"),
            keywords: ["background", "style", "glass", "blur", "material", "liquid glass", "frosted", "clear", "solid", "custom", "swatch"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Background"),
            icon: "rectangle.fill"
        ),
        // General Appearance
        SettingsSearchItem(
            id: "appearance.theme",
            title: String(localized: "Theme"),
            keywords: ["theme", "dark", "light", "system"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Theme"),
            icon: "circle.lefthalf.filled"
        ),
        SettingsSearchItem(
            id: "appearance.roundedCorners",
            title: String(localized: "Rounded corners"),
            description: String(localized: "Round the corners of window preview images for a modern look."),
            keywords: ["rounded", "corners", "radius"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Shape"),
            icon: "rectangle.roundedtop",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.cornerRadius",
            title: String(localized: "Corners"),
            keywords: ["rounded", "corners", "radius", "roundness"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Shape & Color"),
            icon: "rectangle.roundedtop"
        ),
        SettingsSearchItem(
            id: "appearance.marquee",
            title: String(localized: "Long title overflow"),
            description: String(localized: "How to display window titles that are too long to fit."),
            keywords: ["marquee", "scroll", "title", "truncate", "overflow"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Titles"),
            icon: "text.badge.star",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.distinguishMinimized",
            title: String(localized: "Distinguish minimized/hidden windows"),
            description: String(localized: "When enabled, shows visual indicators and dims minimized/hidden windows. When disabled, treats them as normal windows with full functionality."),
            keywords: ["minimized", "hidden", "dim", "visual"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Titles"),
            icon: "eye.trianglebadge.exclamationmark",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.spaceNumber",
            title: String(localized: "Desktop badges"),
            description: String(localized: "Show Desktop and Full Screen badges on windows from other Desktops, all Desktops, or hide them. Only appears on displays with multiple Spaces."),
            keywords: ["space", "spaces", "desktop", "desktops", "number", "badge", "badges", "fullscreen", "mission control"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Show Windows From"),
            icon: "rectangle.on.rectangle"
        ),
        SettingsSearchItem(
            id: "appearance.windowlessQuitButton",
            title: String(localized: "Show quit button for apps with no open windows"),
            description: String(localized: "Shows a quit-only control on switcher entries for running apps with no open windows."),
            keywords: ["windowless", "quit", "button", "running", "no windows"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Titles"),
            icon: "power",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.hidePreviewBackground",
            title: String(localized: "Hide preview card background"),
            description: String(localized: "Removes the background panel from individual window previews."),
            keywords: ["background", "card", "hide", "transparent"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Background"),
            icon: "rectangle.dashed",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.hideContainerBackground",
            title: String(localized: "Hide switcher background"),
            description: String(localized: "Removes the panel background behind the window switcher."),
            keywords: ["container", "background", "hide", "transparent"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Background"),
            icon: "rectangle.dashed.and.arrow.up",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.activeBorder",
            title: String(localized: "Active window border"),
            description: String(localized: "Outlines the window you were using before the switcher opened, in the accent color."),
            keywords: ["border", "active", "highlight", "focused", "outline"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Highlight & Shape"),
            icon: "rectangle.inset.filled.and.person.filled"
        ),
        SettingsSearchItem(
            id: "appearance.selectionBorderWidth",
            title: String(localized: "Selection ring"),
            description: String(localized: "The outline around the selected window: none, thin, regular or bold."),
            keywords: ["selection", "ring", "border", "outline", "width", "highlight", "stroke"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Highlight & Shape"),
            icon: "circle.dashed"
        ),
        // Compact Mode
        SettingsSearchItem(
            id: "appearance.compactMode",
            title: String(localized: "Always use compact list"),
            keywords: ["compact", "list", "titles", "minimal"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Layout"),
            icon: "list.bullet",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.hideTrafficLights",
            title: String(localized: "Hide window buttons in the list"),
            description: String(localized: "Hides the close, minimize, and other window buttons in the Compact List to leave more room for titles."),
            keywords: ["traffic", "lights", "close", "minimize", "buttons", "controls"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Buttons"),
            icon: "minus.circle"
        ),
        // Advanced Appearance
        SettingsSearchItem(
            id: "appearance.opaqueBackground",
            title: String(localized: "Switcher background"),
            description: String(localized: "Replaces the blurred/transparent background with a solid color. Useful for accessibility or readability."),
            keywords: ["opaque", "solid", "transparent", "blur"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Background"),
            icon: "square.fill",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.dockPreviewOpacity",
            title: String(localized: "Background Opacity"),
            description: String(localized: "Control the transparency of the switcher background."),
            keywords: ["opacity", "transparency", "background", "panel"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Background"),
            icon: "circle.lefthalf.filled",
            isAdvanced: true
        ),
        // General Appearance - sliders
        SettingsSearchItem(
            id: "appearance.spacingScale",
            title: String(localized: "Spacing scale"),
            keywords: ["spacing", "padding", "scale", "gap"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Thumbnails & Spacing"),
            icon: "arrow.left.and.right",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.unselectedOpacity",
            title: String(localized: "Dim unselected windows"),
            keywords: ["opacity", "unselected", "dim", "fade"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Highlight & Shape"),
            icon: "circle.lefthalf.filled"
        ),
        // Compact Mode - additional
        SettingsSearchItem(
            id: "appearance.compactThresholdSwitcher",
            title: String(localized: "Switch to list at"),
            description: String(localized: "Switch to compact list in window switcher when window count reaches threshold."),
            keywords: ["compact", "threshold", "switcher", "auto"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Layout"),
            icon: "list.bullet",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.compactItemSize",
            title: String(localized: "Row size"),
            keywords: ["compact", "item", "size", "row"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Size"),
            icon: "textformat.size"
        ),
        SettingsSearchItem(
            id: "appearance.compactListWidth",
            title: String(localized: "Width"),
            description: String(localized: "How wide the List layout is."),
            keywords: ["compact", "list", "width", "wide", "narrow", "horizontal", "size"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Size"),
            icon: "arrow.left.and.right"
        ),
        SettingsSearchItem(
            id: "appearance.compactTitleFormat",
            title: String(localized: "Title format"),
            keywords: ["compact", "title", "format", "display"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Details"),
            icon: "textformat"
        ),
        // Background - additional
        SettingsSearchItem(
            id: "appearance.material",
            title: String(localized: "Material"),
            keywords: ["material", "frosted", "background"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Background"),
            icon: "rectangle.fill"
        ),
        SettingsSearchItem(
            id: "appearance.previewShadow",
            title: String(localized: "Show shadow beneath previews"),
            description: String(localized: "Casts a soft shadow around preview panels so their edges stay visible over light backgrounds."),
            keywords: ["shadow", "depth", "drop shadow", "edge", "contrast", "size", "opacity"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Background"),
            icon: "shadow",
            isAdvanced: true
        ),
        // Window Background
        SettingsSearchItem(
            id: "appearance.hoverHighlightColor",
            title: String(localized: "Highlight color"),
            keywords: ["hover", "highlight", "color", "accent", "selection", "swatch"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Highlight & Shape"),
            icon: "paintbrush"
        ),
        SettingsSearchItem(
            id: "appearance.selectionOpacity",
            title: String(localized: "Highlight strength"),
            description: String(localized: "Controls the opacity of the selection highlight background."),
            keywords: ["selection", "opacity", "highlight", "fill", "intensity"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Highlight & Shape"),
            icon: "circle.lefthalf.filled"
        ),
        SettingsSearchItem(
            id: "appearance.customBackgroundColor",
            title: String(localized: "Background color"),
            description: String(localized: "Override the default blurred background with a solid custom color."),
            keywords: ["background", "color", "custom", "solid"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Background"),
            icon: "paintbrush.fill"
        ),
        // Color Customization
        SettingsSearchItem(
            id: "appearance.gradientColors",
            title: String(localized: "Highlight Gradient Colors"),
            keywords: ["gradient", "color", "palette", "rainbow"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Highlight Gradient"),
            icon: "paintpalette",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.gradientSpeed",
            title: String(localized: "Animation speed"),
            keywords: ["gradient", "animation", "speed"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Highlight Gradient"),
            icon: "hare",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.gradientBlur",
            title: String(localized: "Blur amount"),
            keywords: ["gradient", "blur", "amount"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Highlight Gradient"),
            icon: "aqi.medium",
            isAdvanced: true
        ),
        // Window Switcher Appearance
        SettingsSearchItem(
            id: "appearance.switcherShowAppHeader",
            title: String(localized: "App name and icon"),
            description: String(localized: "Show app header in the window switcher."),
            keywords: ["app", "header", "name", "switcher"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Details"),
            icon: "textformat"
        ),
        SettingsSearchItem(
            id: "appearance.switcherAppIconSize",
            title: String(localized: "Exact app icon size in Thumbnails"),
            description: String(localized: "Sets the Thumbnails header icon in points instead of following App icon size."),
            keywords: ["app", "icon", "size", "header", "points", "exact", "logo"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Window Details"),
            icon: "app",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.switcherAppIconScale",
            title: String(localized: "App icon size"),
            description: String(localized: "The size of the app icon on every window, in all three layouts."),
            keywords: ["app", "icon", "size", "logo", "scale", "bigger", "smaller", "switcher"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Details"),
            icon: "app.badge"
        ),
        SettingsSearchItem(
            id: "appearance.switcherControlPosition",
            title: String(localized: "Window controls position"),
            description: String(localized: "Position of window controls in the switcher."),
            keywords: ["position", "controls", "toolbar", "switcher"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Window Details"),
            icon: "rectangle.topthird.inset.filled",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.switcherTrafficLightVisibility",
            title: String(localized: "Show window buttons"),
            description: String(localized: "When the window buttons appear: always, faint, dimmed, only on hover or never."),
            keywords: ["traffic light", "visibility", "switcher", "buttons", "controls", "hover", "only on hover", "hide"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Buttons"),
            icon: "eye"
        ),
        SettingsSearchItem(
            id: "appearance.switcherTrafficLightButtons",
            title: String(localized: "Window buttons"),
            description: String(localized: "Pick which buttons each window shows: close, minimize, full screen, maximize, quit, bring to current Space and new window."),
            keywords: ["traffic light", "buttons", "controls", "close", "minimize", "fullscreen", "quit", "maximize"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Buttons"),
            icon: "circle.grid.3x3"
        ),
        SettingsSearchItem(
            id: "appearance.trafficLightButtonSize",
            title: String(localized: "Button size"),
            description: String(localized: "Size of the window buttons."),
            keywords: ["traffic light", "buttons", "size", "bigger", "smaller", "scale"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Buttons"),
            icon: "plus.magnifyingglass"
        ),
        SettingsSearchItem(
            id: "appearance.switcherMonochrome",
            title: String(localized: "Monochrome window buttons"),
            keywords: ["monochrome", "gray", "mono", "color", "traffic light", "buttons", "switcher"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Buttons"),
            icon: "circle.fill"
        ),
        SettingsSearchItem(
            id: "appearance.switcherDisableTrafficLightStyling",
            title: String(localized: "Button bubble"),
            description: String(localized: "Draws the window buttons on a glass bubble, or bare without one."),
            keywords: ["traffic light", "styling", "pill", "bubble", "background", "bare", "buttons"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Buttons"),
            icon: "capsule"
        ),
        SettingsSearchItem(
            id: "appearance.switcherShowAppName",
            title: String(localized: "Show app name"),
            description: String(localized: "Turn off for an icon-only look in Thumbnails and App Icons."),
            keywords: ["app name", "name", "icon only", "only icon", "hide name", "no name", "without name", "sem nome", "apenas ícone", "label", "text", "minimal", "clean", "switcher"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Details"),
            icon: "app.dashed"
        ),
        SettingsSearchItem(
            id: "appearance.switcherWindowTitle",
            title: String(localized: "Subtitle"),
            description: String(localized: "The line under the app name: the window title, or No Open Windows. Hide it to show just the app name."),
            keywords: ["subtitle", "description", "second line", "title", "window", "no open windows", "switcher", "show", "hide", "visibility", "hover", "always"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Window Details"),
            icon: "textformat.abc"
        ),
        SettingsSearchItem(
            id: "appearance.switcherScrollDirection",
            title: String(localized: "Scroll Direction"),
            keywords: ["scroll", "direction", "horizontal", "vertical", "switcher"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Grid"),
            icon: "arrow.left.and.right",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.switcherEmbedControls",
            title: String(localized: "Embed controls in preview frames"),
            description: String(localized: "Places traffic light buttons and window titles directly inside the window switcher preview frames."),
            keywords: ["embed", "controls", "frame", "switcher"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Window Details"),
            icon: "rectangle.inset.filled",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.switcherMaxRows",
            title: String(localized: "Max rows or columns"),
            description: String(localized: "Controls how many rows of windows are shown in the window switcher."),
            keywords: ["rows", "columns", "layout", "grid", "switcher"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Grid"),
            icon: "rectangle.grid.1x2",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "appearance.switcherIgnoreScreenLimit",
            title: String(localized: "Ignore screen size limit"),
            description: String(localized: "Allow columns/rows to exceed what fits on screen."),
            keywords: ["screen", "limit", "overflow", "exceed"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Grid"),
            icon: "arrow.up.left.and.arrow.down.right",
            isAdvanced: true
        ),
        // Cmd+Tab Appearance
    ]

    /// Clarity and Refraction show with the Liquid Glass swatch (macOS 26 and later); the legacy
    /// tuning rows wherever the modern glass pipeline is missing.
    private static let glassItems: [SettingsSearchItem] = {
        var items: [SettingsSearchItem] = []
        if #available(macOS 26.0, *) {
            items += [
                SettingsSearchItem(
                    id: "appearance.glassOpacity",
                    title: String(localized: "Clarity"),
                    description: String(localized: "Adjusts how much of the screen shows through the Liquid Glass background."),
                    keywords: ["glass", "opacity", "liquid", "clear", "opaque", "transparency"],
                    tab: SettingsTab.appearance.rawValue,
                    section: String(localized: "Background"),
                    icon: "circle.lefthalf.filled"
                ),
                SettingsSearchItem(
                    id: "appearance.glassRefraction",
                    title: String(localized: "Refraction"),
                    description: String(localized: "Bends the background at the edges and adds a bright rim. Turn off for softer frosted glass that is easier to read over busy backgrounds."),
                    keywords: ["glass", "refraction", "liquid", "rim", "lens", "frosted"],
                    tab: SettingsTab.appearance.rawValue,
                    section: String(localized: "Background"),
                    icon: "sparkles"
                ),
            ]
            if LiquidGlass.usesModernPipeline { return items }
        }
        return items + [
            SettingsSearchItem(
                id: "appearance.glassTuning",
                title: String(localized: "Glass Tuning"),
                description: String(localized: "Fine-tune opacity, blur, saturation, tint, and border for glass background style."),
                keywords: ["glass", "opacity", "blur", "saturation", "tint", "border", "tuning", "variant"],
                tab: SettingsTab.appearance.rawValue,
                section: String(localized: "Advanced · Background"),
                icon: "slider.horizontal.3",
                isAdvanced: true
            ),
            SettingsSearchItem(
                id: "appearance.glassVariant",
                title: String(localized: "Glass Variant"),
                description: String(localized: "Selects the liquid glass material variant used for the background."),
                keywords: ["glass", "variant", "liquid", "material", "style", "look"],
                tab: SettingsTab.appearance.rawValue,
                section: String(localized: "Advanced · Background"),
                icon: "sparkles",
                isAdvanced: true
            ),
        ]
    }()

    // MARK: - Keybinds

    private static let keybindItems: [SettingsSearchItem] = [
        SettingsSearchItem(
            id: "gestures.middleClick",
            title: String(localized: "Middle click on a window"),
            description: String(localized: "Action performed when middle-clicking on a window preview."),
            keywords: ["middle", "click", "mouse", "button", "open", "activate", "window", "app"],
            tab: SettingsTab.trackpad.rawValue,
            section: String(localized: "Mouse"),
            icon: "computermouse"
        ),
        SettingsSearchItem(
            id: "gestures.cmdShortcuts",
            title: String(localized: "Window shortcuts (⌘ + key)"),
            description: String(localized: "While the switcher is open, hold Cmd or the window switcher's modifier and press a key to act on the selected window."),
            keywords: ["shortcut", "cmd", "option", "alt", "modifier", "keyboard", "hotkey", "close", "minimize", "quit", "hide"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "While the Switcher Is Open"),
            icon: "command"
        ),
        SettingsSearchItem(
            id: "gestures.switcherKeybind",
            title: String(localized: "Switcher shortcut"),
            keywords: ["keybind", "shortcut", "alt tab", "switcher", "initializer", "modifier", "combination", "control", "option", "command"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Switcher Shortcut"),
            icon: "keyboard"
        ),
        SettingsSearchItem(
            id: "gestures.vimMotions",
            title: String(localized: "Enable Vim motions"),
            description: String(localized: "Use H/J/K/L keys to navigate left/down/up/right in the window switcher. Disabled while search is focused."),
            keywords: ["vim", "hjkl", "navigation"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Advanced · Navigation"),
            icon: "character.textbox",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "gestures.arrowPassthrough",
            title: String(localized: "Pass arrow keys through to the system"),
            description: String(localized: "When enabled, Ctrl+Arrow keys will be passed through to the system instead of navigating the switcher. Useful for Spaces switching."),
            keywords: ["arrow", "passthrough", "spaces", "ctrl"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Advanced · Navigation"),
            icon: "arrow.left.arrow.right",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "gestures.backwardKey",
            title: String(localized: "Previous window key"),
            description: String(localized: "The key used to navigate backward in the window switcher."),
            keywords: ["backward", "key", "navigate", "back"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "While the Switcher Is Open"),
            icon: "arrow.left"
        ),
        SettingsSearchItem(
            id: "gestures.requireShiftTab",
            title: String(localized: "Require backward key + Tab to go back"),
            keywords: ["shift", "tab", "back", "require"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Advanced · Navigation"),
            icon: "arrow.uturn.backward",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "gestures.selectionKey",
            title: String(localized: "Switch to window key"),
            description: String(localized: "The key used to select and bring to front the highlighted window in the switcher."),
            keywords: ["selection", "key", "enter", "return", "select"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "While the Switcher Is Open"),
            icon: "return"
        ),
        SettingsSearchItem(
            id: "gestures.alternateShortcut",
            title: String(localized: "Alternate shortcuts"),
            description: String(localized: "Additional trigger keys, each with its own modifier if desired, invoking the switcher with a different filter mode."),
            keywords: ["alternate", "shortcut", "shortcuts", "multiple", "trigger", "mode", "modifier", "escape"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Alternate Shortcuts"),
            icon: "keyboard"
        ),
        SettingsSearchItem(
            id: "gestures.searchTriggerKey",
            title: String(localized: "Open search & stay open"),
            description: String(localized: "The key that opens and focuses search while keeping SwitchMate open."),
            keywords: ["search", "trigger", "key", "activate", "slash", "stay open", "latch"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "While the Switcher Is Open"),
            icon: "magnifyingglass"
        ),
        SettingsSearchItem(
            id: "gestures.fullscreenBlacklist",
            title: String(localized: "Fullscreen App Blacklist"),
            description: String(localized: "Apps in this list will not respond to window switcher shortcuts when in fullscreen mode."),
            keywords: ["fullscreen", "blacklist", "exclude", "app"],
            tab: SettingsTab.keyboard.rawValue,
            section: String(localized: "Advanced · Fullscreen App Blacklist"),
            icon: "app.badge.checkmark",
            isAdvanced: true
        ),
    ]

    // MARK: - Filters

    private static let filtersItems: [SettingsSearchItem] = [
        SettingsSearchItem(
            id: "filters.appDirectories",
            title: String(localized: "Custom Application Directories"),
            description: String(localized: "Add additional directories to scan for applications. This is useful if you keep apps outside standard locations."),
            keywords: ["directory", "folder", "path", "scan"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Custom Application Directories"),
            icon: "folder",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "filters.appFilters",
            title: String(localized: "Hidden apps"),
            description: String(localized: "Hide specific applications from the window switcher."),
            keywords: ["blacklist", "hide", "exclude", "app", "block"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Show Windows From"),
            icon: "app.badge.checkmark"
        ),
        SettingsSearchItem(
            id: "filters.windowTitle",
            title: String(localized: "Window Title Filters"),
            description: String(localized: "Exclude windows from capture by filtering specific text in their titles (case-insensitive)."),
            keywords: ["title", "filter", "exclude", "text"],
            tab: SettingsTab.switcher.rawValue,
            section: String(localized: "Advanced · Window Title Filters"),
            icon: "textformat",
            isAdvanced: true
        ),
    ]

    // MARK: - Advanced

    private static let advancedItems: [SettingsSearchItem] = [
        SettingsSearchItem(
            id: "advanced.debounce",
            title: String(localized: "Wait before refreshing the window list"),
            keywords: ["debounce", "processing", "performance"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · Performance"),
            icon: "gauge.with.dots.needle.bottom.50percent",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "advanced.raisedLevel",
            title: String(localized: "Show switcher above other floating windows"),
            keywords: ["above", "level", "layer", "z-index", "raised"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · Performance"),
            icon: "square.3.layers.3d.top.filled",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "advanced.smallWindows",
            title: String(localized: "Show small windows (under 100px)"),
            description: String(localized: "Includes small windows like Finder's copy progress dialog in the switcher."),
            keywords: ["small", "tiny", "100px", "filter"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · Performance"),
            icon: "rectangle.arrowtriangle.2.inward",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "advanced.openNewWindow",
            title: String(localized: "Open a new window when selecting windowless apps"),
            description: String(localized: "Automatically sends ⌘N to open a new window when activating an app with no windows."),
            keywords: ["windowless", "new window", "open", "cmd+n"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · Performance"),
            icon: "plus.rectangle.on.rectangle",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "advanced.captureQuality",
            title: String(localized: "Capture quality"),
            keywords: ["quality", "capture", "resolution", "image"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · Thumbnail Capture"),
            icon: "photo",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "advanced.cacheLifespan",
            title: String(localized: "Keep captured images for"),
            keywords: ["cache", "lifespan", "refresh", "stale"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · Thumbnail Capture"),
            icon: "clock.arrow.circlepath",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "advanced.imageScale",
            title: String(localized: "Thumbnail sharpness"),
            keywords: ["scale", "resolution", "retina", "quality"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · Thumbnail Capture"),
            icon: "arrow.up.left.and.arrow.down.right",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "advanced.livePreview",
            title: String(localized: "Live video thumbnails"),
            description: String(localized: "Window previews show live video instead of static screenshots. Uses ScreenCaptureKit for real-time capture."),
            keywords: ["live", "video", "stream", "real-time", "screen capture"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Size"),
            icon: "video"
        ),
        SettingsSearchItem(
            id: "advanced.livePreviewSwitcher",
            title: String(localized: "Live video in the switcher"),
            keywords: ["live", "switcher", "video"],
            tab: SettingsTab.appearance.rawValue,
            section: String(localized: "Advanced · Thumbnails & Spacing"),
            icon: "video",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "advanced.streamKeepAlive",
            title: String(localized: "Stream keep-alive"),
            description: String(localized: "How long to keep video streams active after closing the switcher. Longer duration means faster reopening but uses more resources."),
            keywords: ["keep alive", "stream", "duration", "resource"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · Live Video Tuning"),
            icon: "waveform.path",
            isAdvanced: true
        ),
    ]

    // MARK: - Support

    private static let supportItems: [SettingsSearchItem] = [
        SettingsSearchItem(
            id: "support.accessibility",
            title: String(localized: "Accessibility"),
            description: String(localized: "Required to list, focus and control windows and to listen for the switcher shortcut"),
            keywords: ["permission", "accessibility", "grant", "axui"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Permissions"),
            icon: "accessibility"
        ),
        SettingsSearchItem(
            id: "support.screenRecording",
            title: String(localized: "Screen Recording"),
            description: String(localized: "Required for capturing window previews. Without this, only compact list view is available."),
            keywords: ["permission", "screen", "recording", "capture", "grant"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Permissions"),
            icon: "record.circle"
        ),
        SettingsSearchItem(
            id: "support.checkForUpdates",
            title: String(localized: "Check for updates"),
            keywords: ["update", "check", "new version"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Updates"),
            icon: "arrow.triangle.2.circlepath"
        ),
        SettingsSearchItem(
            id: "support.automaticUpdates",
            title: String(localized: "Check for updates automatically"),
            description: String(localized: "Automatically check for updates in the background"),
            keywords: ["update", "automatic", "background", "check"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Updates"),
            icon: "clock.arrow.2.circlepath"
        ),
        SettingsSearchItem(
            id: "support.debugLogging",
            title: String(localized: "Debug logging"),
            description: String(localized: "Capture performance metrics for troubleshooting"),
            keywords: ["debug", "log", "logging", "performance", "troubleshoot"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "Advanced · App"),
            icon: "ant.fill",
            isAdvanced: true
        ),
        SettingsSearchItem(
            id: "support.reportIssue",
            title: String(localized: "Report an Issue"),
            description: String(localized: "Open the SwitchMate issue tracker on GitHub"),
            keywords: ["bug", "issue", "feedback", "github", "problem", "help"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "About"),
            icon: "exclamationmark.bubble"
        ),
        SettingsSearchItem(
            id: "support.releases",
            title: String(localized: "Releases"),
            description: String(localized: "Browse release notes and downloads on GitHub"),
            keywords: ["release", "changelog", "download", "version", "notes"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "About"),
            icon: "shippingbox"
        ),
        SettingsSearchItem(
            id: "support.sourceCode",
            title: String(localized: "Source code on GitHub"),
            keywords: ["source", "code", "github", "repository", "open source"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "About"),
            icon: "chevron.left.forwardslash.chevron.right"
        ),
        SettingsSearchItem(
            id: "support.license",
            title: String(localized: "License (GPL-3.0)"),
            description: String(localized: "GNU General Public License v3.0"),
            keywords: ["license", "gpl", "gnu", "open source", "copyright"],
            tab: SettingsTab.general.rawValue,
            section: String(localized: "About"),
            icon: "doc.text"
        ),
    ]
}
