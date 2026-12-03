import AppKit
@testable import SwitchMate
import Testing

private typealias Tile = AppReopener.DockTile

private func appTile(_ path: String?, _ title: String?) -> Tile {
    Tile(subrole: AppReopener.applicationTileSubrole, url: path.map { URL(fileURLWithPath: $0, isDirectory: true) }, title: title)
}

struct AppReopenerPathTests {
    @Test func trailingSlashAndDotSegmentsDoNotMatter() {
        let plain = URL(fileURLWithPath: "/Applications/Slack.app")
        let dockStyle = URL(string: "file:///Applications/Slack.app/")!
        let dotted = URL(fileURLWithPath: "/Applications/./Utilities/../Slack.app")
        #expect(AppReopener.normalizedPath(plain) == "/Applications/Slack.app")
        #expect(AppReopener.normalizedPath(dockStyle) == "/Applications/Slack.app")
        #expect(AppReopener.normalizedPath(dotted) == "/Applications/Slack.app")
    }

    @Test func symlinksResolveToTheirTarget() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppReopenerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appendingPathComponent("Real/WhatsApp.app", isDirectory: true)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let link = root.appendingPathComponent("Linked.app")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        #expect(AppReopener.normalizedPath(link) == AppReopener.normalizedPath(real))
        let tiles = [appTile(real.path, "WhatsApp")]
        #expect(AppReopener.matchingTileIndex(in: tiles, bundleURL: link, appName: "WhatsApp") == 0)
    }
}

struct AppReopenerDockMatchingTests {
    private let dock: [Tile] = [
        appTile("/System/Library/CoreServices/Finder.app", "Finder"),
        appTile("/Applications/Slack.app", "Slack"),
        appTile("/Applications/WhatsApp.localized/WhatsApp.app", "WhatsApp"),
        appTile("/Applications/Linear.app", "Linear"),
        Tile(subrole: "AXSeparatorDockItem", url: nil, title: nil),
        Tile(subrole: "AXFolderDockItem", url: URL(fileURLWithPath: "/Users/me/Downloads", isDirectory: true), title: "Downloads"),
        Tile(subrole: "AXTrashDockItem", url: nil, title: "Trash"),
    ]

    @Test func matchesTheTileAtTheAppsLocation() {
        let linear = URL(fileURLWithPath: "/Applications/Linear.app")
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: linear, appName: "Linear") == 3)
        let whatsApp = URL(string: "file:///Applications/WhatsApp.localized/WhatsApp.app/")!
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: whatsApp, appName: "WhatsApp") == 2)
    }

    @Test func onlyApplicationTilesMatch() {
        let downloads = URL(fileURLWithPath: "/Users/me/Downloads")
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: downloads, appName: "Downloads") == nil)
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: nil, appName: "Trash") == nil)
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: nil, appName: "Downloads") == nil)
    }

    @Test func anAppWithNoTileHasNoMatch() {
        let agent = URL(fileURLWithPath: "/Applications/Menu Bar Helper.app")
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: agent, appName: "Menu Bar Helper") == nil)
        #expect(AppReopener.matchingTileIndex(in: [], bundleURL: agent, appName: "Menu Bar Helper") == nil)
    }

    @Test func aCopyElsewhereWithTheSameNameIsNotTheApp() {
        // A build of Slack running from Downloads must not press the installed Slack's tile.
        let otherCopy = URL(fileURLWithPath: "/Users/me/Downloads/Slack.app")
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: otherCopy, appName: "Slack") == nil)
    }

    @Test func fallsBackToTheNameOnlyWhenALocationIsUnknownAndTheNameIsUnique() {
        // The app has no bundle: the single tile with its name.
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: nil, appName: "Slack") == 1)
        // The tile has no location.
        let tiles = [appTile(nil, "Linear"), appTile("/Applications/Slack.app", "Slack")]
        #expect(AppReopener.matchingTileIndex(in: tiles, bundleURL: URL(fileURLWithPath: "/Applications/Linear.app"), appName: "Linear") == 0)
        // Two tiles with the name: ambiguous, so no press.
        let twins = [appTile(nil, "Linear"), appTile(nil, "Linear")]
        #expect(AppReopener.matchingTileIndex(in: twins, bundleURL: nil, appName: "Linear") == nil)
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: nil, appName: "") == nil)
        #expect(AppReopener.matchingTileIndex(in: dock, bundleURL: nil, appName: nil) == nil)
    }
}

struct AppReopenerRouteTests {
    private let app = NSRunningApplication.current

    @Test func aPressedDockTileSkipsTheFallback() {
        var fallbackCalls = 0
        let route = AppReopener.reopenNow(app, pressDockTile: { _ in true }, fallback: { _ in
            fallbackCalls += 1
            return .launchServices
        })
        #expect(route == .dockTile)
        #expect(fallbackCalls == 0)
    }

    @Test func withoutADockTileTheFallbackReopens() {
        var pressed: [pid_t] = []
        var fellBack: [pid_t] = []
        let route = AppReopener.reopenNow(app, pressDockTile: { pressed.append($0.processIdentifier); return false }, fallback: {
            fellBack.append($0.processIdentifier)
            return .launchServices
        })
        #expect(route == .launchServices)
        #expect(pressed == [app.processIdentifier])
        #expect(fellBack == [app.processIdentifier])
    }

    @Test func theFallbackOpensBundlesAndActivatesTheRest() {
        #expect(AppReopener.fallbackRoute(bundleURL: URL(fileURLWithPath: "/Applications/Linear.app")) == .launchServices)
        #expect(AppReopener.fallbackRoute(bundleURL: nil) == .activation)
    }

    @Test func openNewWindowSendsCommandNInsteadOfReopening() {
        #expect(WindowlessAppSelection.forCurrentSettings(openNewWindow: false) == .reopen)
        #expect(WindowlessAppSelection.forCurrentSettings(openNewWindow: true) == .activateAndOpenNewWindow)
    }
}

struct SearchLaunchOfRunningAppTests {
    private let current = NSRunningApplication.current

    private func indexed(url: URL, bundleIdentifier: String?) -> IndexedApp {
        IndexedApp(name: "App", bundleIdentifier: bundleIdentifier, url: url)
    }

    private func recordingIndex(running: [NSRunningApplication]) -> (InstalledAppIndex, () -> [pid_t], () -> [URL]) {
        let index = InstalledAppIndex(apps: [])
        var reopened: [pid_t] = []
        var opened: [URL] = []
        index.runningApplications = { running }
        index.reopenRunningApp = { reopened.append($0.processIdentifier) }
        index.openAppAtURL = { opened.append($0) }
        return (index, { reopened }, { opened })
    }

    @Test func anAlreadyRunningAppIsReopenedNotLaunched() throws {
        let bundleURL = try #require(current.bundleURL)
        let (index, reopened, opened) = recordingIndex(running: [current])
        // The search index spells the path differently from the running app.
        index.launch(indexed(url: URL(fileURLWithPath: bundleURL.path + "/"), bundleIdentifier: nil))
        #expect(reopened() == [current.processIdentifier])
        #expect(opened().isEmpty)
    }

    @Test func anAppThatIsNotRunningIsLaunched() {
        let (index, reopened, opened) = recordingIndex(running: [current])
        let notRunning = URL(fileURLWithPath: "/Applications/Not Running Anywhere.app")
        index.launch(indexed(url: notRunning, bundleIdentifier: "com.example.not-running"))
        #expect(reopened().isEmpty)
        #expect(opened() == [notRunning])
    }

    @Test func aRunningCopyElsewhereIsFoundByItsBundleIdentifier() throws {
        let bundleIdentifier = try #require(current.bundleIdentifier)
        let elsewhere = indexed(url: URL(fileURLWithPath: "/Applications/Elsewhere.app"), bundleIdentifier: bundleIdentifier)
        #expect(InstalledAppIndex.runningInstance(of: elsewhere, in: [current]) == current)
        // Two running copies with the identifier and neither at the location: don't guess.
        #expect(InstalledAppIndex.runningInstance(of: elsewhere, in: [current, current]) == nil)
        #expect(InstalledAppIndex.runningInstance(of: elsewhere, in: []) == nil)
    }
}

struct WindowActivationStrategyTests {
    @Test func inactiveSingleWindowOnActiveSpaceUsesStandardAppActivation() {
        #expect(WindowActivationStrategy.resolve(
            wasOwnerActive: false,
            isOwnerSameAsApp: true,
            cachedWindowCount: 1,
            isOnActiveSpace: true
        ) == .standardAppActivation)

        #expect(WindowActivationStrategy.resolve(
            wasOwnerActive: false,
            isOwnerSameAsApp: true,
            cachedWindowCount: 0,
            isOnActiveSpace: true
        ) == .standardAppActivation)
    }

    @Test func multiWindowActiveAppOrCrossSpaceUsesTargetedWindowActivation() {
        #expect(WindowActivationStrategy.resolve(
            wasOwnerActive: false,
            isOwnerSameAsApp: true,
            cachedWindowCount: 2,
            isOnActiveSpace: true
        ) == .targetedWindowActivation)

        #expect(WindowActivationStrategy.resolve(
            wasOwnerActive: true,
            isOwnerSameAsApp: true,
            cachedWindowCount: 1,
            isOnActiveSpace: true
        ) == .targetedWindowActivation)

        #expect(WindowActivationStrategy.resolve(
            wasOwnerActive: false,
            isOwnerSameAsApp: true,
            cachedWindowCount: 1,
            isOnActiveSpace: false
        ) == .targetedWindowActivation)

        #expect(WindowActivationStrategy.resolve(
            wasOwnerActive: false,
            isOwnerSameAsApp: false,
            cachedWindowCount: 1,
            isOnActiveSpace: true
        ) == .targetedWindowActivation)
    }
}
