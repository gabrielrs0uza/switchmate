import AppKit
@testable import SwitchMate
import Testing

/// The menu bar menu, driven against in-memory preferences so nothing touches the real ones.
@MainActor
@Suite(.serialized)
struct StatusBarMenuTests {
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

    private final class Recorder {
        var calls: [String] = []
    }

    private func makeController(
        _ defaults: InMemoryDefaults = InMemoryDefaults(),
        button: NSStatusBarButton? = nil
    ) -> (StatusBarMenuController, InMemoryDefaults, Recorder) {
        let recorder = Recorder()
        let controller = StatusBarMenuController(
            registry: SwitchMateCLIRegistry(defaults: defaults),
            statusButton: button,
            actions: .init(
                showSwitcher: { recorder.calls.append("show") },
                openSettings: { recorder.calls.append("settings") },
                checkForUpdates: { recorder.calls.append("updates") },
                restart: { recorder.calls.append("restart") },
                quit: { recorder.calls.append("quit") },
                settingsDidChange: { recorder.calls.append("reconcile") }
            )
        )
        return (controller, defaults, recorder)
    }

    private func click(_ item: NSMenuItem) {
        guard let action = item.action, let target = item.target as? NSObject else {
            Issue.record("\(item.title) has no action")
            return
        }
        target.perform(action, with: item)
    }

    private func item(_ id: String, in menu: NSMenu) -> NSMenuItem? {
        for item in menu.items {
            if item.identifier?.rawValue == "statusMenu.\(id)" { return item }
            if let submenu = item.submenu, let found = self.item(id, in: submenu) { return found }
        }
        return nil
    }

    // MARK: Construction

    @Test func menuHasTheQuickActionsInOrder() throws {
        let (controller, _, _) = makeController()
        let ids = controller.menu.items.map { $0.isSeparatorItem ? "—" : ($0.identifier?.rawValue ?? $0.title) }
        #expect(ids == [
            "statusMenu.showSwitcher",
            "statusMenu.pause",
            "—",
            "statusMenu.layout",
            "statusMenu.toggle.showWindowsFromCurrentMonitorOnlyInSwitcher",
            "statusMenu.toggle.showWindowsFromCurrentSpaceOnlyInSwitcher",
            "statusMenu.toggle.enableTrackpadSwitcherSwipe",
            "statusMenu.interactionStyle",
            "—",
            "statusMenu.settings",
            "statusMenu.checkForUpdates",
            "—",
            "statusMenu.restart",
            "statusMenu.quit",
        ])

        let layout = try #require(item("layout", in: controller.menu)?.submenu)
        #expect(layout.items.map(\.title) == ["Thumbnails", "Compact List", "App Icons"])
        let presets = try #require(item("interactionStyle", in: controller.menu)?.submenu)
        #expect(presets.items.map(\.title) == ["Classic Keyboard", "Hybrid", "Stay Open & Search"])

        #expect(item("settings", in: controller.menu)?.keyEquivalent == ",")
        #expect(item("quit", in: controller.menu)?.keyEquivalent == "q")
        #expect(controller.menu.delegate === controller)
        #expect(layout.delegate === controller)
        #expect(presets.delegate === controller)
    }

    @Test func everyQuickSetupItemIsARealPreset() {
        let names = Set(SwitchMateCLIRegistry.presets.map(\.name))
        for preset in StatusBarMenuController.presetItems {
            #expect(names.contains(preset.presetName))
        }
        for toggle in StatusBarMenuController.toggleKeys {
            #expect((try? SwitchMateCLIRegistry.setting(for: toggle.key)) != nil, "\(toggle.key) is not a registry setting")
        }
    }

    @Test func plainActionsReachTheApp() throws {
        let (controller, _, recorder) = makeController()
        for id in ["showSwitcher", "settings", "checkForUpdates", "restart", "quit"] {
            click(try #require(item(id, in: controller.menu)))
        }
        #expect(recorder.calls == ["show", "settings", "updates", "restart", "quit"])
    }

    // MARK: State sync

    @Test func layoutCheckmarkFollowsTheStoredLayout() throws {
        let (controller, defaults, recorder) = makeController()
        #expect(controller.layoutItems[.thumbnails]?.state == .on)
        #expect(controller.layoutItems[.appIcons]?.state == .off)

        // Changed elsewhere (Settings, CLI): picked up when the menu opens.
        defaults.set("compactList", forKey: "windowSwitcherLayout")
        controller.menuWillOpen(controller.menu)
        #expect(controller.layoutItems[.compactList]?.state == .on)
        #expect(controller.layoutItems[.thumbnails]?.state == .off)

        // Changed from the menu: stored and reconciled.
        click(try #require(controller.layoutItems[.appIcons]))
        #expect(defaults.storage["windowSwitcherLayout"] as? String == "appIcons")
        #expect(controller.layoutItems[.appIcons]?.state == .on)
        #expect(controller.layoutItems.values.filter { $0.state == .on }.count == 1)
        #expect(recorder.calls == ["reconcile"])
    }

    @Test func filterTogglesFollowAndWriteTheirSettings() throws {
        let (controller, defaults, recorder) = makeController()
        let display = try #require(controller.toggleItems["showWindowsFromCurrentMonitorOnlyInSwitcher"])
        let space = try #require(controller.toggleItems["showWindowsFromCurrentSpaceOnlyInSwitcher"])
        let trackpad = try #require(controller.toggleItems["enableTrackpadSwitcherSwipe"])
        #expect(display.state == .off)
        #expect(space.state == .off)
        #expect(trackpad.state == .on, "Trackpad swipe is on by default")

        defaults.set(true, forKey: "showWindowsFromCurrentSpaceOnlyInSwitcher")
        controller.menuWillOpen(controller.menu)
        #expect(space.state == .on)

        click(display)
        #expect(defaults.storage["showWindowsFromCurrentMonitorOnlyInSwitcher"] as? Bool == true)
        #expect(display.state == .on)

        click(trackpad)
        #expect(defaults.storage["enableTrackpadSwitcherSwipe"] as? Bool == false)
        #expect(trackpad.state == .off)
        #expect(recorder.calls == ["reconcile", "reconcile"], "Each change reconciles live listeners")
    }

    @Test func pauseAndResumeToggleTheSwitcherAndDimTheIcon() throws {
        let button = NSStatusBarButton(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        let (controller, defaults, recorder) = makeController(button: button)
        #expect(!controller.isPaused)
        #expect(controller.pauseItem.title == "Pause SwitchMate")
        #expect(controller.showSwitcherItem.isEnabled)
        #expect(!button.appearsDisabled)

        click(controller.pauseItem)
        #expect(defaults.storage["enableWindowSwitcher"] as? Bool == false)
        #expect(controller.isPaused)
        #expect(controller.pauseItem.title == "Resume SwitchMate")
        #expect(!controller.showSwitcherItem.isEnabled)
        #expect(button.appearsDisabled)

        click(controller.pauseItem)
        #expect(defaults.storage["enableWindowSwitcher"] as? Bool == true)
        #expect(controller.pauseItem.title == "Pause SwitchMate")
        #expect(controller.showSwitcherItem.isEnabled)
        #expect(!button.appearsDisabled)
        #expect(recorder.calls == ["reconcile", "reconcile"])

        // Paused from Settings or the CLI.
        defaults.set(false, forKey: "enableWindowSwitcher")
        controller.refresh()
        #expect(button.appearsDisabled)
        #expect(controller.pauseItem.title == "Resume SwitchMate")
    }

    @Test func activePresetIsCheckedAndApplyingOneResumes() throws {
        let (controller, defaults, recorder) = makeController()
        let classic = try #require(controller.presetMenuItems["classic-keyboard"])
        let hybrid = try #require(controller.presetMenuItems["hybrid"])
        let stayOpen = try #require(controller.presetMenuItems["stay-open"])
        // A fresh install matches Hybrid.
        #expect(hybrid.state == .on)
        #expect(classic.state == .off)
        #expect(stayOpen.state == .off)

        defaults.set(false, forKey: "enableWindowSwitcher")
        controller.refresh()
        #expect(hybrid.state == .off, "A paused switcher matches no style")

        click(stayOpen)
        #expect(defaults.storage["enableWindowSwitcher"] as? Bool == true)
        #expect(defaults.storage["preventSwitcherHide"] as? Bool == true)
        #expect(defaults.storage["pressShortcutAgainToCloseSwitcher"] as? Bool == true)
        #expect(stayOpen.state == .on)
        #expect(hybrid.state == .off)
        #expect(classic.state == .off)
        #expect(!controller.isPaused)
        #expect(recorder.calls == ["reconcile"])

        click(classic)
        #expect(defaults.storage["preventSwitcherHide"] as? Bool == false)
        #expect(defaults.storage["enableTrackpadSwitcherSwipe"] as? Bool == false)
        #expect(defaults.storage["enableMouseHoverInSwitcher"] as? Bool == false)
        #expect(classic.state == .on)
        #expect(stayOpen.state == .off)
    }

    // MARK: Settings brand footer

    @Test func brandFooterReadsTheBundleVersion() throws {
        let version = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        #expect(SettingsBrandFooter.versionCaption() == "v\(version)")
    }

    @Test func updaterStateReadsMarketingVersion() throws {
        let version = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        #expect(UpdaterState().currentVersion == version)
    }
}
