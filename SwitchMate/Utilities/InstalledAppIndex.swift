import AppKit
import Defaults

/// An app installed on disk that the switcher can offer to launch from search.
struct IndexedApp: Hashable, Identifiable {
    let name: String
    /// Other names the app answers to, such as the bundle's file name when the Finder shows a
    /// localized one ("Calculator" for "Calculadora").
    let alternateNames: [String]
    let bundleIdentifier: String?
    let url: URL

    var id: String { url.path }

    /// Identifies the app in the launch history across moves and reinstalls.
    var launchKey: String { bundleIdentifier ?? url.path }

    init(name: String, alternateNames: [String] = [], bundleIdentifier: String?, url: URL) {
        self.name = name
        self.alternateNames = alternateNames.filter { $0 != name }
        self.bundleIdentifier = bundleIdentifier
        self.url = url
    }
}

/// In-memory list of the apps in the Applications folders, scanned off the main thread and
/// searched synchronously while the user types in the switcher. File system watchers on the
/// main Applications folders mark the list stale, so it never polls the disk.
final class InstalledAppIndex {
    static let shared = InstalledAppIndex()

    static let ownBundleIdentifier = "dev.gabrielrsouza.SwitchMate"

    /// Safety net for changes the watchers can't see, like apps added to a nested folder.
    static let staleAfter: TimeInterval = 30 * 60

    /// Icons are decoded only for results on screen and only this many are kept.
    static let iconCacheLimit = 64

    /// Apps launched from search remembered for ranking.
    static let launchHistoryLimit = 200

    private let lock = NSLock()
    private var storedApps: [IndexedApp]
    private var lastScan: Date?
    private var isScanning = false
    private var pendingCompletions: [() -> Void] = []
    private let iconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = InstalledAppIndex.iconCacheLimit
        return cache
    }()

    private let watchesFileSystem: Bool
    private var watchers: [DispatchSourceFileSystemObject] = []
    private let watchQueue = DispatchQueue(label: "SwitchMate.InstalledAppIndex.watch", qos: .utility)
    private var rescanGeneration = 0

    private let loadLaunchHistory: () -> [String: [Double]]
    private let saveLaunchHistory: ([String: [Double]]) -> Void

    /// Injectable so tests can launch without touching real apps.
    var runningApplications: () -> [NSRunningApplication] = { NSWorkspace.shared.runningApplications }
    var reopenRunningApp: (NSRunningApplication) -> Void = { WindowUtil.reopen(app: $0) }
    var openAppAtURL: (URL) -> Void = InstalledAppIndex.openWithLaunchServices

    /// A fixed index for tests; it never scans or watches the disk and keeps launches in memory.
    init(apps: [IndexedApp], launchHistory: [String: [Double]] = [:]) {
        storedApps = apps
        lastScan = .distantFuture
        watchesFileSystem = false
        var history = launchHistory
        loadLaunchHistory = { history }
        saveLaunchHistory = { history = $0 }
    }

    private init() {
        storedApps = []
        watchesFileSystem = true
        loadLaunchHistory = { Defaults[.installedAppLaunchHistory] }
        saveLaunchHistory = { Defaults[.installedAppLaunchHistory] = $0 }
    }

    deinit {
        watchers.forEach { $0.cancel() }
    }

    var apps: [IndexedApp] {
        lock.lock()
        defer { lock.unlock() }
        return storedApps
    }

    /// Starts a background scan when the list is missing or old, and calls `completion` on the
    /// main queue once a scan in flight finishes. Never blocks the caller.
    func refreshIfNeeded(completion: (() -> Void)? = nil) {
        lock.lock()
        let needsScan = !isScanning && (lastScan.map { Date().timeIntervalSince($0) > Self.staleAfter } ?? true)
        if needsScan { isScanning = true }
        if let completion, needsScan || isScanning { pendingCompletions.append(completion) }
        lock.unlock()
        guard needsScan else { return }

        startWatchingIfNeeded()
        let roots = Self.searchRoots(extra: Defaults[.customAppDirectories])
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let scanned = Self.scan(roots: roots)
            guard let self else { return }
            lock.lock()
            storedApps = scanned
            lastScan = Date()
            isScanning = false
            let completions = pendingCompletions
            pendingCompletions = []
            lock.unlock()
            if !completions.isEmpty {
                DispatchQueue.main.async { completions.forEach { $0() } }
            }
        }
    }

    func search(query: String, excludingBundleIDs: Set<String> = [], limit: Int = 8) -> [IndexedApp] {
        Self.search(
            query: query,
            in: apps,
            excludingBundleIDs: excludingBundleIDs,
            limit: limit,
            frecency: Self.frecencyScores(from: loadLaunchHistory())
        )
    }

    /// Decodes an app's icon on first use. The bounded cache keeps memory flat however many
    /// apps are installed.
    func icon(for app: IndexedApp) -> NSImage {
        let key = app.url.path as NSString
        if let cached = iconCache.object(forKey: key) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: app.url.path)
        icon.size = NSSize(width: 128, height: 128)
        iconCache.setObject(icon, forKey: key)
        return icon
    }

    // MARK: - Watching

    /// Folders whose direct changes (an app added, removed or renamed) trigger a rescan.
    static var watchedFolders: [URL] {
        [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
        ]
    }

    private func startWatchingIfNeeded() {
        guard watchesFileSystem else { return }
        lock.lock()
        let alreadyWatching = !watchers.isEmpty
        lock.unlock()
        guard !alreadyWatching else { return }

        var sources: [DispatchSourceFileSystemObject] = []
        for folder in Self.watchedFolders {
            let descriptor = open(folder.path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .rename, .delete, .link],
                queue: watchQueue
            )
            source.setEventHandler { [weak self] in self?.folderDidChange() }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            sources.append(source)
        }
        lock.lock()
        watchers = sources
        lock.unlock()
    }

    /// Installers touch the folder several times; wait for them to settle, then rescan once.
    private func folderDidChange() {
        lock.lock()
        lastScan = nil
        rescanGeneration += 1
        let generation = rescanGeneration
        lock.unlock()

        watchQueue.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self else { return }
            lock.lock()
            let isLatest = generation == rescanGeneration
            lock.unlock()
            if isLatest { refreshIfNeeded() }
        }
    }

    // MARK: - Launching

    /// Opens the app and remembers the launch so it ranks higher next time. An app that is
    /// already running (say, with its last window closed) is reopened as a Dock click does, so
    /// it shows its main window instead of only becoming active.
    func launch(_ app: IndexedApp) {
        recordLaunch(of: app)
        if let running = Self.runningInstance(of: app, in: runningApplications()) {
            reopenRunningApp(running)
        } else {
            openAppAtURL(app.url)
        }
    }

    /// The running copy of `app`: the one at the same location, or else the only one with its
    /// bundle identifier.
    static func runningInstance(of app: IndexedApp, in running: [NSRunningApplication]) -> NSRunningApplication? {
        let live = running.filter { !$0.isTerminated }
        let target = AppReopener.normalizedPath(app.url)
        if let match = live.first(where: { $0.bundleURL.map(AppReopener.normalizedPath) == target }) {
            return match
        }
        guard let bundleIdentifier = app.bundleIdentifier else { return nil }
        let sameIdentifier = live.filter { $0.bundleIdentifier == bundleIdentifier }
        return sameIdentifier.count == 1 ? sameIdentifier[0] : nil
    }

    private static func openWithLaunchServices(_ url: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if let error {
                DebugLogger.log("AppLaunch", details: "Failed to open \(url.path): \(error.localizedDescription)")
            }
        }
    }

    func recordLaunch(of app: IndexedApp, at date: Date = Date()) {
        var history = loadLaunchHistory()
        let previous = history[app.launchKey] ?? [0, 0]
        history[app.launchKey] = [(previous.first ?? 0) + 1, date.timeIntervalSince1970]
        if history.count > Self.launchHistoryLimit {
            let scores = Self.frecencyScores(from: history, now: date)
            let kept = scores.sorted { $0.value > $1.value }.prefix(Self.launchHistoryLimit).map(\.key)
            history = history.filter { kept.contains($0.key) }
        }
        saveLaunchHistory(history)
    }

    // MARK: - Frecency

    /// Launches count fully today and half as much every two weeks after.
    static let frecencyHalfLife: TimeInterval = 14 * 24 * 60 * 60

    static func frecencyScores(from history: [String: [Double]], now: Date = Date()) -> [String: Double] {
        history.compactMapValues { entry in
            guard entry.count >= 2, entry[0] > 0 else { return nil }
            let age = max(0, now.timeIntervalSince1970 - entry[1])
            return entry[0] * exp2(-age / frecencyHalfLife)
        }
    }

    // MARK: - Scanning

    static func searchRoots(extra: [String] = []) -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let standard = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications/Utilities", isDirectory: true),
            // Safari and other apps updated outside the OS ship from the cryptex on recent macOS.
            URL(fileURLWithPath: "/System/Volumes/Preboot/Cryptexes/App/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices/Applications", isDirectory: true),
            home.appendingPathComponent("Applications", isDirectory: true),
        ]
        return standard + extra.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) }
    }

    /// Lists the `.app` bundles under each root, looking into plain folders up to `maxDepth`
    /// levels deep but never inside a bundle. The first copy of a bundle identifier wins.
    static func scan(roots: [URL], maxDepth: Int = 2, fileManager: FileManager = .default) -> [IndexedApp] {
        var result: [IndexedApp] = []
        var seenPaths = Set<String>()
        var seenBundleIDs = Set<String>()

        func visit(_ directory: URL, depth: Int) {
            guard let entries = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                options: [.skipsHiddenFiles]
            ) else { return }

            for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                if entry.pathExtension.lowercased() == "app" {
                    let path = entry.resolvingSymlinksInPath().path
                    guard seenPaths.insert(path).inserted, let app = makeApp(at: entry, fileManager: fileManager) else { continue }
                    if let bundleID = app.bundleIdentifier {
                        guard bundleID != ownBundleIdentifier, seenBundleIDs.insert(bundleID).inserted else { continue }
                    }
                    result.append(app)
                } else if depth < maxDepth {
                    let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                    if values?.isDirectory == true, values?.isPackage != true {
                        visit(entry, depth: depth + 1)
                    }
                }
            }
        }

        for root in roots {
            visit(root, depth: 1)
        }
        return result
    }

    private static func makeApp(at url: URL, fileManager: FileManager) -> IndexedApp? {
        let fileName = url.deletingPathExtension().lastPathComponent
        let displayName = stripAppExtension(fileManager.displayName(atPath: url.path))
        let bundle = Bundle(url: url)
        let bundleName = (bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
            ?? (bundle?.infoDictionary?["CFBundleDisplayName"] as? String)
            ?? (bundle?.infoDictionary?["CFBundleName"] as? String)
        let name = displayName.isEmpty ? fileName : displayName
        let alternates = [fileName, bundleName].compactMap { $0 }.filter { !$0.isEmpty }
        return IndexedApp(
            name: name,
            alternateNames: Array(NSOrderedSet(array: alternates)) as? [String] ?? alternates,
            bundleIdentifier: bundle?.bundleIdentifier,
            url: url
        )
    }

    private static func stripAppExtension(_ name: String) -> String {
        name.lowercased().hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    // MARK: - Matching

    /// How well a name matches a query; lower is better.
    enum MatchRank: Int, Comparable {
        case exact, prefix, wordPrefix, initials, substring, fuzzy

        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Case-, accent- and width-insensitive form used for every comparison.
    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func rank(of name: String, query normalizedQuery: String) -> MatchRank? {
        guard !normalizedQuery.isEmpty else { return nil }
        let target = normalize(name)
        guard !target.isEmpty else { return nil }

        if target == normalizedQuery { return .exact }
        if target.hasPrefix(normalizedQuery) { return .prefix }

        let words = words(in: name).map(normalize)
        if words.dropFirst().contains(where: { $0.hasPrefix(normalizedQuery) }) { return .wordPrefix }
        if normalizedQuery.count >= 2, String(words.compactMap(\.first)).hasPrefix(normalizedQuery) { return .initials }
        if target.contains(normalizedQuery) { return .substring }
        if normalizedQuery.count >= 3, isSubsequence(normalizedQuery, of: target) { return .fuzzy }
        return nil
    }

    /// Splits on spaces and punctuation and at lower-to-upper case changes ("FaceTime" → Face, Time).
    static func words(in name: String) -> [String] {
        var words: [String] = []
        var current = ""
        var previous: Character?
        for character in name {
            if !(character.isLetter || character.isNumber) {
                if !current.isEmpty { words.append(current) }
                current = ""
            } else {
                if let previous, previous.isLowercase, character.isUppercase, !current.isEmpty {
                    words.append(current)
                    current = ""
                }
                current.append(character)
            }
            previous = character
        }
        if !current.isEmpty { words.append(current) }
        return words
    }

    private static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        var iterator = haystack.makeIterator()
        for character in needle where character != " " {
            var found = false
            while let next = iterator.next() {
                if next == character { found = true; break }
            }
            if !found { return false }
        }
        return true
    }

    /// Most tiers frecency can lift a match: a favorite word or initials match can pass a rarely
    /// used prefix match, but nothing passes an exact name.
    static let maxFrecencyBoost = 1.5

    /// Best matches first: match quality lifted by frecency, then frecency, shorter names and
    /// alphabetical order. An empty query matches nothing.
    static func search(
        query: String,
        in apps: [IndexedApp],
        excludingBundleIDs: Set<String> = [],
        limit: Int = 8,
        frecency: [String: Double] = [:]
    ) -> [IndexedApp] {
        let normalizedQuery = normalize(query)
        guard !normalizedQuery.isEmpty, limit > 0 else { return [] }

        let scored: [(app: IndexedApp, score: Double, frecency: Double)] = apps.compactMap { app in
            if let bundleID = app.bundleIdentifier,
               bundleID == ownBundleIdentifier || excludingBundleIDs.contains(bundleID)
            {
                return nil
            }
            guard let best = ([app.name] + app.alternateNames).compactMap({ rank(of: $0, query: normalizedQuery) }).min() else {
                return nil
            }
            let usage = frecency[app.launchKey] ?? 0
            // Non-exact matches stay behind every exact one, however often they were launched.
            let score = best == .exact ? 0 : max(Double(best.rawValue) - min(usage * 0.5, maxFrecencyBoost), 0.5)
            return (app, score, usage)
        }

        return scored.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score < rhs.score }
            if lhs.frecency != rhs.frecency { return lhs.frecency > rhs.frecency }
            if lhs.app.name.count != rhs.app.name.count { return lhs.app.name.count < rhs.app.name.count }
            return lhs.app.name.localizedStandardCompare(rhs.app.name) == .orderedAscending
        }
        .prefix(limit)
        .map(\.app)
    }
}
