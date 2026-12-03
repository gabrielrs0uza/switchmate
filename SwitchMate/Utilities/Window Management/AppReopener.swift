import AppKit
import ApplicationServices
import Defaults

/// Brings a running app forward exactly as clicking its Dock icon does, so an app whose last
/// window was closed (Linear, WhatsApp, Mail…) shows its main window again.
///
/// Activating the app, or opening it again through LaunchServices, is not enough for every app:
/// Electron apps (Linear, Slack) and Mac Catalyst apps (WhatsApp) only rebuild their window from
/// the reopen the Dock sends when its tile is clicked. The Dock lists every running regular app
/// as an `AXApplicationDockItem`, and pressing that item through Accessibility, which SwitchMate
/// already holds, runs the Dock's own click handler, with no extra permission.
enum AppReopener {
    enum Route: Equatable {
        /// The app's Dock tile was pressed.
        case dockTile
        /// No Dock tile could be pressed; the app was opened again through LaunchServices.
        case launchServices
        /// The app has no bundle to open; it was only activated.
        case activation
        /// The app quit before it could be reopened.
        case skipped
    }

    /// One tile as the Dock's accessibility tree describes it.
    struct DockTile: Equatable {
        var subrole: String?
        var url: URL?
        var title: String?
    }

    static let dockBundleIdentifier = "com.apple.dock"
    static let applicationTileSubrole = "AXApplicationDockItem"
    private static let urlAttribute = "AXURL"
    /// The Dock answers in milliseconds; past this, give up and use the fallback.
    private static let dockMessagingTimeout: Float = 0.5

    private static let queue = DispatchQueue(label: "dev.gabrielrsouza.SwitchMate.appReopen", qos: .userInteractive)

    /// Reopens `app` off the main thread, so a slow Dock never stalls the switcher.
    static func reopen(_ app: NSRunningApplication) {
        queue.async { reopenNow(app) }
    }

    /// Presses the app's Dock tile, or falls back to LaunchServices (then plain activation) when
    /// the app has no tile or the press fails. Returns the route taken.
    @discardableResult
    static func reopenNow(
        _ app: NSRunningApplication,
        pressDockTile: (NSRunningApplication) -> Bool = pressDockTile(for:),
        fallback: (NSRunningApplication) -> Route = reopenWithoutDock
    ) -> Route {
        guard !app.isTerminated else { return .skipped }
        if pressDockTile(app) { return .dockTile }
        return fallback(app)
    }

    /// What to do for an app the Dock can't reopen.
    static func fallbackRoute(bundleURL: URL?) -> Route {
        bundleURL == nil ? .activation : .launchServices
    }

    static func reopenWithoutDock(_ app: NSRunningApplication) -> Route {
        let route = fallbackRoute(bundleURL: app.bundleURL)
        DispatchQueue.main.async {
            if app.isHidden { app.unhide() }
            guard route == .launchServices, let bundleURL = app.bundleURL else {
                app.activate(options: [.activateIgnoringOtherApps])
                return
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            configuration.addsToRecentItems = false
            configuration.promptsUserIfNeeded = false
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: configuration) { _, error in
                guard error != nil else { return }
                DispatchQueue.main.async { app.activate(options: [.activateIgnoringOtherApps]) }
            }
        }
        return route
    }

    // MARK: - Matching

    /// A bundle location in a form two spellings of the same place share: standardized, with
    /// symlinks resolved and no trailing slash (the Dock reports `…/Slack.app/`).
    static func normalizedPath(_ url: URL) -> String {
        var path = url.standardizedFileURL.resolvingSymlinksInPath().path
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        return path
    }

    /// The tile for the app at `bundleURL`. Only application tiles count: folders, files, URLs, the
    /// separator and the Trash never match. A tile is matched by its bundle location; the name is a
    /// last resort, used only when one location is unknown and exactly one tile carries that name.
    static func matchingTileIndex(in tiles: [DockTile], bundleURL: URL?, appName: String?) -> Int? {
        let applicationTiles = tiles.indices.filter { tiles[$0].subrole == applicationTileSubrole }

        if let bundleURL {
            let target = normalizedPath(bundleURL)
            if let index = applicationTiles.first(where: { tiles[$0].url.map(normalizedPath) == target }) {
                return index
            }
        }

        guard let appName, !appName.isEmpty else { return nil }
        let sameName = applicationTiles.filter { index in
            // A tile at another known location is another copy of the app, not this one.
            (tiles[index].url == nil || bundleURL == nil) && tiles[index].title == appName
        }
        return sameName.count == 1 ? sameName[0] : nil
    }

    // MARK: - Dock accessibility

    /// Presses the app's tile in the Dock. False when Accessibility isn't granted, the Dock isn't
    /// running, the app has no tile (agent apps) or the press fails.
    static func pressDockTile(for app: NSRunningApplication) -> Bool {
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: dockBundleIdentifier).first
        else { return false }

        let dockElement = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(dockElement, dockMessagingTimeout)
        let elements = tileElements(in: dockElement)
        let tiles = elements.map(describeTile)
        guard let index = matchingTileIndex(in: tiles, bundleURL: app.bundleURL, appName: app.localizedName) else {
            return false
        }
        return AXUIElementPerformAction(elements[index], kAXPressAction as CFString) == .success
    }

    /// The Dock's tiles: the children of its `AXList` (one list per Dock section on some systems).
    private static func tileElements(in dockElement: AXUIElement) -> [AXUIElement] {
        children(of: dockElement)
            .filter { stringAttribute(kAXRoleAttribute, of: $0) == kAXListRole }
            .flatMap { list -> [AXUIElement] in
                AXUIElementSetMessagingTimeout(list, dockMessagingTimeout)
                return children(of: list)
            }
    }

    private static func describeTile(_ element: AXUIElement) -> DockTile {
        AXUIElementSetMessagingTimeout(element, dockMessagingTimeout)
        let keys = [kAXSubroleAttribute, urlAttribute, kAXTitleAttribute] as CFArray
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, keys, AXCopyMultipleAttributeOptions(), &values) == .success,
              let array = values as? [AnyObject], array.count == 3
        else { return DockTile() }

        // Missing attributes come back as AXValue error placeholders, which the casts reject.
        let url: URL? = if let url = array[1] as? URL {
            url
        } else if let string = array[1] as? String {
            URL(string: string)
        } else {
            nil
        }
        return DockTile(subrole: array[0] as? String, url: url, title: array[2] as? String)
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private static func stringAttribute(_ attribute: String, of element: AXUIElement) -> String? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}

/// What picking an app with no open windows does.
enum WindowlessAppSelection: Equatable {
    /// Reopen it as a Dock click does, so it shows its main window.
    case reopen
    /// Activate it and send ⌘N ("Open a new window" setting). Reopening as well could open two windows.
    case activateAndOpenNewWindow

    static func forCurrentSettings(openNewWindow: Bool = Defaults[.openNewWindowForWindowlessApps]) -> Self {
        openNewWindow ? .activateAndOpenNewWindow : .reopen
    }
}
