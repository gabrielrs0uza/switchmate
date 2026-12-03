import AppKit

/// The menu behind the menu bar icon: quick actions and live toggles.
///
/// Settings are read and written through `SwitchMateCLIRegistry`, the same validated path the
/// `switchmate` CLI and the Quick Setup chips use. Item states are re-read every time the menu
/// opens, so they match changes made in Settings or from the CLI.
@MainActor
final class StatusBarMenuController: NSObject, NSMenuDelegate {
    struct Actions {
        var showSwitcher: () -> Void
        var openSettings: () -> Void
        var checkForUpdates: () -> Void
        var restart: () -> Void
        var quit: () -> Void
        /// Runs after the menu changed a setting, so live services (shortcut, trackpad swipe)
        /// catch up the way they do after a CLI change.
        var settingsDidChange: () -> Void
    }

    struct PresetItem {
        let presetName: String
        let title: String
    }

    static let presetItems: [PresetItem] = [
        PresetItem(presetName: "classic-keyboard", title: String(localized: "Classic Keyboard", comment: "Menu bar interaction style")),
        PresetItem(presetName: "hybrid", title: String(localized: "Hybrid", comment: "Menu bar interaction style")),
        PresetItem(presetName: "stay-open", title: String(localized: "Stay Open & Search", comment: "Menu bar interaction style")),
    ]

    /// Boolean settings shown as checkmark items, in menu order.
    static let toggleKeys: [(key: String, title: String)] = [
        ("showWindowsFromCurrentMonitorOnlyInSwitcher", String(localized: "Current Display Only", comment: "Menu bar toggle")),
        ("showWindowsFromCurrentSpaceOnlyInSwitcher", String(localized: "Current Space Only", comment: "Menu bar toggle")),
        ("enableTrackpadSwitcherSwipe", String(localized: "Trackpad Gestures", comment: "Menu bar toggle")),
    ]

    static let pauseKey = "enableWindowSwitcher"
    static let layoutKey = "windowSwitcherLayout"

    let menu = NSMenu()
    private let registry: SwitchMateCLIRegistry
    private let actions: Actions
    /// Dimmed while SwitchMate is paused.
    weak var statusButton: NSStatusBarButton?

    private(set) var showSwitcherItem: NSMenuItem!
    private(set) var pauseItem: NSMenuItem!
    private(set) var layoutItems: [WindowSwitcherLayout: NSMenuItem] = [:]
    private(set) var toggleItems: [String: NSMenuItem] = [:]
    private(set) var presetMenuItems: [String: NSMenuItem] = [:]

    init(registry: SwitchMateCLIRegistry, statusButton: NSStatusBarButton? = nil, actions: Actions) {
        self.registry = registry
        self.statusButton = statusButton
        self.actions = actions
        super.init()
        buildMenu()
        refresh()
    }

    // MARK: State

    var isPaused: Bool {
        !bool(Self.pauseKey)
    }

    var currentLayout: WindowSwitcherLayout {
        guard let setting = try? SwitchMateCLIRegistry.setting(for: Self.layoutKey),
              case let .string(raw) = registry.currentValue(of: setting)
        else { return .thumbnails }
        return WindowSwitcherLayout(rawValue: raw) ?? .thumbnails
    }

    private func bool(_ key: String) -> Bool {
        guard let setting = try? SwitchMateCLIRegistry.setting(for: key),
              case let .bool(value) = registry.currentValue(of: setting)
        else { return false }
        return value
    }

    /// Brings every item, and the icon's dimming, in line with the stored settings.
    func refresh() {
        let paused = isPaused
        pauseItem.title = paused
            ? String(localized: "Resume SwitchMate", comment: "Menu bar item")
            : String(localized: "Pause SwitchMate", comment: "Menu bar item")
        pauseItem.image = Self.symbol(paused ? "play.circle" : "pause.circle")
        showSwitcherItem.isEnabled = !paused

        let layout = currentLayout
        for (candidate, item) in layoutItems {
            item.state = candidate == layout ? .on : .off
        }
        for (key, item) in toggleItems {
            item.state = bool(key) ? .on : .off
        }
        for (name, item) in presetMenuItems {
            item.state = InteractionStyleChips.isApplied(presetNamed: name, registry: registry) ? .on : .off
        }

        statusButton?.appearsDisabled = paused
    }

    func menuWillOpen(_ menu: NSMenu) {
        refresh()
    }

    // MARK: Construction

    private func buildMenu() {
        menu.delegate = self
        menu.autoenablesItems = false

        showSwitcherItem = item(String(localized: "Show Window Switcher", comment: "Menu bar item"), id: "showSwitcher", symbol: "macwindow.on.rectangle", action: #selector(showSwitcher))
        menu.addItem(showSwitcherItem)
        pauseItem = item("", id: "pause", symbol: "pause.circle", action: #selector(togglePause))
        menu.addItem(pauseItem)

        menu.addItem(.separator())

        let layoutMenu = NSMenu()
        layoutMenu.autoenablesItems = false
        layoutMenu.delegate = self
        for layout in WindowSwitcherLayout.allCases {
            let layoutItem = item(layout.localizedName, id: "layout.\(layout.rawValue)", action: #selector(selectLayout(_:)))
            layoutItem.representedObject = layout.rawValue
            layoutItems[layout] = layoutItem
            layoutMenu.addItem(layoutItem)
        }
        let layoutParent = item(String(localized: "Layout", comment: "Menu bar submenu"), id: "layout", symbol: "square.grid.2x2", action: nil)
        layoutParent.submenu = layoutMenu
        menu.addItem(layoutParent)

        for toggle in Self.toggleKeys {
            let toggleItem = item(toggle.title, id: "toggle.\(toggle.key)", action: #selector(toggleSetting(_:)))
            toggleItem.representedObject = toggle.key
            toggleItems[toggle.key] = toggleItem
            menu.addItem(toggleItem)
        }

        let presetMenu = NSMenu()
        presetMenu.autoenablesItems = false
        presetMenu.delegate = self
        for preset in Self.presetItems {
            let presetItem = item(preset.title, id: "preset.\(preset.presetName)", action: #selector(applyPreset(_:)))
            presetItem.representedObject = preset.presetName
            presetItem.toolTip = SwitchMateCLIRegistry.presets.first { $0.name == preset.presetName }?.description
            presetMenuItems[preset.presetName] = presetItem
            presetMenu.addItem(presetItem)
        }
        let presetParent = item(String(localized: "Interaction Style", comment: "Menu bar submenu"), id: "interactionStyle", symbol: "wand.and.stars", action: nil)
        presetParent.submenu = presetMenu
        menu.addItem(presetParent)

        menu.addItem(.separator())

        menu.addItem(item(String(localized: "Settings…", comment: "Menu bar item"), id: "settings", symbol: "gearshape", key: ",", action: #selector(openSettings)))
        menu.addItem(item(String(localized: "Check for Updates…"), id: "checkForUpdates", symbol: "arrow.down.circle", action: #selector(checkForUpdates)))

        menu.addItem(.separator())

        menu.addItem(item(String(localized: "Restart SwitchMate"), id: "restart", symbol: "arrow.clockwise", action: #selector(restart)))
        menu.addItem(item(String(localized: "Quit SwitchMate"), id: "quit", symbol: "power", key: "q", action: #selector(quit)))
    }

    private func item(_ title: String, id: String, symbol: String? = nil, key: String = "", action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = action == nil ? nil : self
        item.identifier = NSUserInterfaceItemIdentifier("statusMenu.\(id)")
        if let symbol { item.image = Self.symbol(symbol) }
        return item
    }

    private static func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    // MARK: Actions

    @objc private func showSwitcher() {
        actions.showSwitcher()
    }

    @objc private func togglePause() {
        write(key: Self.pauseKey, rawValue: String(isPaused))
    }

    @objc private func selectLayout(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        write(key: Self.layoutKey, rawValue: raw)
    }

    @objc private func toggleSetting(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        write(key: key, rawValue: String(!bool(key)))
    }

    @objc private func applyPreset(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        do {
            _ = try registry.applyPreset(name: name)
        } catch {
            NSSound.beep()
            return
        }
        settingsDidChange()
    }

    @objc private func openSettings() {
        actions.openSettings()
    }

    @objc private func checkForUpdates() {
        actions.checkForUpdates()
    }

    @objc private func restart() {
        actions.restart()
    }

    @objc private func quit() {
        actions.quit()
    }

    private func write(key: String, rawValue: String) {
        do {
            _ = try registry.set(key: key, rawValue: rawValue)
        } catch {
            NSSound.beep()
            return
        }
        settingsDidChange()
    }

    private func settingsDidChange() {
        refresh()
        actions.settingsDidChange()
    }
}
