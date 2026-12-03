import AppKit
@testable import SwitchMate
import Testing

private func app(_ name: String, _ bundleID: String?, alternates: [String] = []) -> IndexedApp {
    IndexedApp(
        name: name,
        alternateNames: alternates,
        bundleIdentifier: bundleID,
        url: URL(fileURLWithPath: "/Applications/\(name).app")
    )
}

private let catalog: [IndexedApp] = [
    app("Safari", "com.apple.Safari"),
    app("Visual Studio Code", "com.microsoft.VSCode"),
    app("FaceTime", "com.apple.FaceTime"),
    app("Calculadora", "com.apple.calculator", alternates: ["Calculator"]),
    app("Música", "com.apple.Music", alternates: ["Music"]),
    app("Notes", "com.apple.Notes"),
    app("Notion", "notion.id"),
    app("Code Runner", "com.krill.CodeRunner"),
    app("Firefox", "org.mozilla.firefox"),
    app("SwitchMate", InstalledAppIndex.ownBundleIdentifier),
]

private func names(_ query: String, excluding: Set<String> = [], limit: Int = 8, frecency: [String: Double] = [:]) -> [String] {
    InstalledAppIndex.search(query: query, in: catalog, excludingBundleIDs: excluding, limit: limit, frecency: frecency).map(\.name)
}

struct InstalledAppIndexSearchTests {
    @Test func anEmptyOrBlankQueryMatchesNothing() {
        #expect(names("").isEmpty)
        #expect(names("   ").isEmpty)
        #expect(names("\n").isEmpty)
    }

    @Test func ranksExactThenPrefixThenWordThenSubstring() {
        // "code": prefix of "Code Runner" beats the later word in "Visual Studio Code".
        #expect(names("code") == ["Code Runner", "Visual Studio Code"])
        // An exact name beats a longer name that merely starts with it.
        #expect(names("notes").first == "Notes")
        #expect(names("no") == ["Notes", "Notion"])
        // A word inside the name beats a plain substring.
        #expect(names("time") == ["FaceTime"])
        #expect(names("fari") == ["Safari"])
    }

    @Test func frecencyLiftsAppsLaunchedFromSwitchMate() {
        // Same tier: the favorite goes first.
        #expect(names("no", frecency: ["notion.id": 3]) == ["Notion", "Notes"])
        // A favorite later-word match can pass a rarely used prefix match.
        #expect(names("code", frecency: ["com.microsoft.VSCode": 4]) == ["Visual Studio Code", "Code Runner"])
        // A single old launch is not enough to jump a tier.
        #expect(names("code", frecency: ["com.microsoft.VSCode": 0.5]) == ["Code Runner", "Visual Studio Code"])
    }

    @Test func anExactNameAlwaysWins() {
        let apps = [app("Notes", "a.notes"), app("Notes Pro", "b.notespro")]
        let ranked = InstalledAppIndex.search(query: "notes", in: apps, frecency: ["b.notespro": 100]).map(\.name)
        #expect(ranked == ["Notes", "Notes Pro"])
    }

    @Test func frecencyDecaysWithTime() {
        let now = Date(timeIntervalSince1970: 10_000_000)
        let scores = InstalledAppIndex.frecencyScores(from: [
            "fresh": [4, now.timeIntervalSince1970],
            "old": [4, now.timeIntervalSince1970 - InstalledAppIndex.frecencyHalfLife],
            "broken": [1],
        ], now: now)
        #expect(scores["fresh"] == 4)
        #expect(abs((scores["old"] ?? 0) - 2) < 0.0001)
        #expect(scores["broken"] == nil)
    }

    @Test func launchesAreRememberedForRanking() {
        let index = InstalledAppIndex(apps: catalog)
        #expect(index.search(query: "no").map(\.name) == ["Notes", "Notion"])

        let notion = catalog.first { $0.name == "Notion" }!
        index.recordLaunch(of: notion)
        index.recordLaunch(of: notion)
        #expect(index.search(query: "no").map(\.name) == ["Notion", "Notes"])
    }

    @Test func matchesInitialsAndLooseSubsequences() {
        #expect(names("calc") == ["Calculadora"])
        #expect(names("vsc") == ["Visual Studio Code"])
        #expect(names("ffx") == ["Firefox"])
        #expect(names("zzz").isEmpty)
    }

    @Test func ignoresCaseAndAccents() {
        #expect(names("MUSICA") == ["Música"])
        #expect(names("música") == ["Música"])
        #expect(names("SAFARI") == ["Safari"])
        #expect(names("calculadora") == ["Calculadora"])
    }

    @Test func alsoMatchesTheBundleFileName() {
        // The Finder shows "Calculadora" in Portuguese; the English file name still finds it.
        #expect(names("calculator") == ["Calculadora"])
        #expect(names("music") == ["Música"])
    }

    @Test func leavesOutAppsWhoseWindowsAlreadyMatch() {
        #expect(names("no", excluding: ["com.apple.Notes"]) == ["Notion"])
        #expect(names("code", excluding: ["com.microsoft.VSCode", "com.krill.CodeRunner"]).isEmpty)
    }

    @Test func neverOffersSwitchMateItself() {
        #expect(names("switch").isEmpty)
        #expect(names("switchmate").isEmpty)
    }

    @Test func honorsTheLimit() {
        #expect(names("o", limit: 2).count == 2)
        #expect(names("o", limit: 0).isEmpty)
    }

    @Test func splitsWordsOnSpacesPunctuationAndCaseChanges() {
        #expect(InstalledAppIndex.words(in: "FaceTime") == ["Face", "Time"])
        #expect(InstalledAppIndex.words(in: "Visual Studio Code") == ["Visual", "Studio", "Code"])
        #expect(InstalledAppIndex.words(in: "Xcode-beta") == ["Xcode", "beta"])
    }

    @Test func theInstanceSearchesItsOwnSnapshot() {
        let index = InstalledAppIndex(apps: catalog)
        #expect(index.search(query: "saf").map(\.name) == ["Safari"])
        #expect(index.search(query: "").isEmpty)
    }
}

struct InstalledAppIndexScanTests {
    private func makeBundle(at url: URL, bundleID: String) throws {
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleName": url.deletingPathExtension().lastPathComponent,
            "CFBundlePackageType": "APPL",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }

    @Test func findsAppsTwoLevelsDeepWithoutLookingInsideBundles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InstalledAppIndexTests-\(UUID().uuidString)", isDirectory: true)
        let second = root.appendingPathComponent("Other", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: root)
        }

        try makeBundle(at: root.appendingPathComponent("Alpha.app"), bundleID: "test.alpha")
        try makeBundle(at: root.appendingPathComponent("Utilities/Beta.app"), bundleID: "test.beta")
        try makeBundle(at: root.appendingPathComponent("Utilities/Deeper/Gamma.app"), bundleID: "test.gamma")
        try makeBundle(at: root.appendingPathComponent("Alpha.app/Contents/Helpers/Helper.app"), bundleID: "test.helper")
        try makeBundle(at: root.appendingPathComponent("SwitchMate.app"), bundleID: InstalledAppIndex.ownBundleIdentifier)
        try makeBundle(at: second.appendingPathComponent("Alpha Copy.app"), bundleID: "test.alpha")
        try makeBundle(at: second.appendingPathComponent("Delta.app"), bundleID: "test.delta")

        let apps = InstalledAppIndex.scan(roots: [root, second, root.appendingPathComponent("Missing")])
        let ids = apps.compactMap(\.bundleIdentifier)

        // "Other" is also a plain folder inside the first root, so the order follows the walk;
        // what matters is that each identifier appears once and nothing deeper or nested shows up.
        #expect(ids.count == 3)
        #expect(Set(ids) == ["test.alpha", "test.beta", "test.delta"])
        #expect(apps.first?.name == "Alpha")
        #expect(apps.allSatisfy { !$0.name.hasSuffix(".app") })
    }

    @Test func searchRootsCoverTheStandardFoldersAndCustomOnes() {
        let paths = InstalledAppIndex.searchRoots(extra: ["~/Tools"]).map(\.path)
        #expect(paths.contains("/Applications"))
        #expect(paths.contains("/System/Applications"))
        #expect(paths.contains("/System/Applications/Utilities"))
        #expect(paths.contains("/System/Volumes/Preboot/Cryptexes/App/System/Applications"))
        #expect(paths.contains("/System/Library/CoreServices/Applications"))
        #expect(paths.contains(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path))
        #expect(paths.last == (("~/Tools" as NSString).expandingTildeInPath))
    }
}

@MainActor
struct SwitcherLaunchableAppTests {
    private func makeCoordinator(enabled: Bool = true) -> PreviewStateCoordinator {
        let coordinator = PreviewStateCoordinator()
        coordinator.installedAppIndex = InstalledAppIndex(apps: catalog)
        coordinator.isAppLaunchingEnabled = { enabled }
        coordinator.setShowing(true)
        return coordinator
    }

    @Test func emptySearchShowsNoApps() {
        let coordinator = makeCoordinator()
        #expect(coordinator.launchableApps.isEmpty)
        coordinator.searchQuery = "   "
        #expect(coordinator.launchableApps.isEmpty)
        #expect(coordinator.totalItemCount == 0)
    }

    @Test func searchingWithNoWindowsStillListsApps() {
        let coordinator = makeCoordinator()
        coordinator.searchQuery = "no"

        #expect(coordinator.launchableApps.map(\.name) == ["Notes", "Notion"])
        #expect(coordinator.filteredWindowIndices() == [0, 1])
        #expect(coordinator.totalItemCount == 2)

        coordinator.setIndex(to: 1)
        #expect(coordinator.getCurrentWindow() == nil)
        #expect(coordinator.getCurrentLaunchableApp()?.name == "Notion")
        #expect(coordinator.currentSelectionKey?.launchableAppPath == "/Applications/Notion.app")
    }

    @Test func tabCyclesThroughTheAppResults() {
        let coordinator = makeCoordinator()
        coordinator.searchQuery = "no"
        coordinator.setIndex(to: 0)

        coordinator.cycleForward()
        #expect(coordinator.getCurrentLaunchableApp()?.name == "Notion")
        coordinator.cycleForward()
        #expect(coordinator.getCurrentLaunchableApp()?.name == "Notes")
        coordinator.cycleBackward()
        #expect(coordinator.getCurrentLaunchableApp()?.name == "Notion")
    }

    @Test func clearingTheSearchOrClosingTheSwitcherDropsTheApps() {
        let coordinator = makeCoordinator()
        coordinator.searchQuery = "saf"
        #expect(coordinator.launchableApps.map(\.name) == ["Safari"])

        coordinator.searchQuery = ""
        #expect(coordinator.launchableApps.isEmpty)

        coordinator.searchQuery = "saf"
        coordinator.setShowing(false)
        #expect(coordinator.launchableApps.isEmpty)
    }

    @Test func turningTheFeatureOffKeepsSearchToWindows() {
        let coordinator = makeCoordinator(enabled: false)
        coordinator.searchQuery = "saf"
        #expect(coordinator.launchableApps.isEmpty)
        #expect(coordinator.filteredWindowIndices().isEmpty)
    }

    @Test func narrowingTheSearchKeepsTheSelectedAppSelected() {
        let coordinator = makeCoordinator()
        coordinator.searchQuery = "no"
        coordinator.setIndex(to: 1)
        #expect(coordinator.getCurrentLaunchableApp()?.name == "Notion")

        coordinator.searchQuery = "noti"
        #expect(coordinator.launchableApps.map(\.name) == ["Notion"])
        #expect(coordinator.getCurrentLaunchableApp()?.name == "Notion")
    }
}

struct SwitcherSearchSettingsTests {
    @Test func searchRowsSitUpFrontInTheSwitcherPane() throws {
        let items = Dictionary(uniqueKeysWithValues: SettingsSearchCatalog.items.map { ($0.id, $0) })
        let searchBar = try #require(items["windowSwitcher.enableSearch"])
        let launchApps = try #require(items["windowSwitcher.launchApps"])
        let focusSearch = try #require(items["windowSwitcher.focusSearch"])

        for item in [searchBar, launchApps, focusSearch] {
            #expect(item.tab == SettingsTab.switcher.rawValue)
            #expect(!item.isAdvanced)
            #expect(item.section == String(localized: "Search & App Launcher"))
        }
        #expect(searchBar.title == String(localized: "Search bar"))
        #expect(launchApps.title == String(localized: "Launch apps from search"))
        #expect(focusSearch.title == String(localized: "Focus search when staying open"))
        #expect(Set(SettingsSearchCatalog.items.map(\.id)).count == SettingsSearchCatalog.items.count)
    }

    @Test func theSearchFieldPlaceholderSaysWhatItFinds() {
        #expect(SearchWindow.placeholder(launchesApps: true) == String(localized: "Search windows or apps…"))
        #expect(SearchWindow.placeholder(launchesApps: false) == String(localized: "Search windows…"))
    }
}
