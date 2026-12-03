import AppKit
import ApplicationServices
import Foundation

/// `switchmate`: the command line built into the app binary. It runs headless, reads and writes
/// the app's preferences through `SwitchMateCLIRegistry`, and talks to the running app with
/// distributed notifications, so nothing has to be restarted.
enum SwitchMateCLI {
    /// Posted after the CLI changed settings; the app re-reads them.
    static let settingsDidChangeNotification = Notification.Name("dev.gabrielrsouza.SwitchMate.cli.settingsDidChange")
    /// Posted to the app with the command as its object: `show`, `hide` or `permissions`.
    static let commandNotification = Notification.Name("dev.gabrielrsouza.SwitchMate.cli.command")
    /// The app's answer to the `permissions` command, with a JSON object as its object.
    static let permissionsReplyNotification = Notification.Name("dev.gabrielrsouza.SwitchMate.cli.permissionsReply")

    /// Whether the process was started via the `switchmate` CLI symlink or with a CLI command.
    /// Invoking through the lowercase `switchmate` symlink always stays in CLI mode (printing help
    /// when given no arguments) so it never launches a stray GUI copy without an `.app` bundle.
    static func isCLIInvocation(
        _ arguments: [String],
        executablePath: String = CommandLine.arguments.first ?? ""
    ) -> Bool {
        if URL(fileURLWithPath: executablePath).lastPathComponent == "switchmate" {
            return true
        }
        guard let first = arguments.first else { return false }
        return !first.hasPrefix("-") || ["--help", "-h", "--version", "-v"].contains(first)
    }

    // MARK: - Context

    struct Permissions: Equatable {
        var accessibility: Bool
        var screenRecording: Bool
        /// `app` when the running app answered, `cli` when only this process could be asked.
        /// macOS attributes a shell-launched process to its terminal, so `cli` describes the
        /// terminal's permissions rather than the app's.
        var source: String
    }

    struct Failure: Error, Equatable {
        var code: String
        var message: String
        var exitCode: Int32 = 1

        static func usage(_ message: String) -> Failure {
            Failure(code: "usage", message: message + " Run `switchmate --help` for usage.", exitCode: 2)
        }

        init(code: String, message: String, exitCode: Int32 = 1) {
            self.code = code
            self.message = message
            self.exitCode = exitCode
        }

        init(_ error: SwitchMateCLIRegistry.RegistryError) {
            self.init(code: error.code, message: error.message)
        }

        var json: [String: Any] {
            ["ok": false, "error": ["code": code, "message": message]]
        }
    }

    /// Everything a command reaches outside its arguments. Tests replace all of it.
    struct Context {
        var registry: SwitchMateCLIRegistry
        var version: String
        var build: String
        var bundleID: String
        var feedURL: String?
        /// PID of the running app, not counting this process.
        var runningPID: () -> Int32?
        var permissions: (_ appIsRunning: Bool) -> Permissions
        var post: (_ name: Notification.Name, _ object: String?) -> Void

        static var live: Context {
            let bundle = appBundle(executableURL: processExecutableURL) ?? .main
            let info = bundle.infoDictionary ?? [:]
            let bundleID = bundle.bundleIdentifier ?? SwitchMateCLIRegistry.suiteName
            return Context(
                registry: SwitchMateCLIRegistry(),
                version: info["CFBundleShortVersionString"] as? String ?? "unknown",
                build: info["CFBundleVersion"] as? String ?? "unknown",
                bundleID: bundleID,
                feedURL: info["SUFeedURL"] as? String,
                runningPID: {
                    NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                        .map(\.processIdentifier)
                        .first { $0 != ProcessInfo.processInfo.processIdentifier }
                },
                permissions: { appIsRunning in
                    if appIsRunning, let reply = requestPermissionsFromApp() { return reply }
                    return Permissions(
                        accessibility: AXIsProcessTrusted(),
                        screenRecording: CGPreflightScreenCaptureAccess(),
                        source: "cli"
                    )
                },
                post: { name, object in
                    DistributedNotificationCenter.default().postNotificationName(name, object: object, userInfo: nil, deliverImmediately: true)
                }
            )
        }

        // MARK: CLI operations

        func status() -> [String: Any] {
            let pid = runningPID()
            let permissions = permissions(pid != nil)
            return [
                "version": version,
                "build": build,
                "bundleId": bundleID,
                "running": pid != nil,
                "pid": pid.map { Int($0) as Any } ?? NSNull(),
                "accessibility": permissions.accessibility,
                "screenRecording": permissions.screenRecording,
                "permissionsSource": permissions.source,
                "feedURL": feedURL ?? NSNull(),
            ]
        }

        func getSetting(key: String) throws -> [String: Any] {
            try mapRegistryError { try registry.get(key: key) }
        }

        func setSetting(key: String, rawValue: String) throws -> [String: Any] {
            let setting = try mapRegistryError { try registry.set(key: key, rawValue: rawValue) }
            post(settingsDidChangeNotification, nil)
            return setting
        }

        func resetSettings(key: String?) throws -> [[String: Any]] {
            let settings = try mapRegistryError { try registry.reset(key: key) }
            post(settingsDidChangeNotification, nil)
            return settings
        }

        func applyPreset(name: String) throws -> [[String: Any]] {
            let settings = try mapRegistryError { try registry.applyPreset(name: name) }
            post(settingsDidChangeNotification, nil)
            return settings
        }

        /// Asks the running app to open (`show`) or close (`hide`) the switcher.
        func control(action: String) throws -> [String: Any] {
            guard action == "show" || action == "hide" else {
                throw Failure(code: "invalid_action", message: "Invalid action '\(action)': expected show | hide.")
            }
            guard let pid = runningPID() else {
                throw Failure(code: "not_running", message: "SwitchMate is not running. Start it with `open -a SwitchMate`.")
            }
            if action == "show",
               let enabled = SwitchMateCLIRegistry.settings.first(where: { $0.key == "enableWindowSwitcher" }),
               registry.currentValue(of: enabled) == .bool(false)
            {
                throw Failure(
                    code: "switcher_disabled",
                    message: "The window switcher is turned off. Turn it on with `switchmate config set enableWindowSwitcher true`."
                )
            }
            post(commandNotification, action)
            return ["ok": true, "action": action, "pid": Int(pid)]
        }

        private func mapRegistryError<T>(_ body: () throws -> T) throws -> T {
            do {
                return try body()
            } catch let error as SwitchMateCLIRegistry.RegistryError {
                throw Failure(error)
            }
        }
    }

    /// The app bundle that contains `executableURL`. `Bundle.main` is empty when the binary is
    /// started through a symlink (Homebrew's `switchmate`, `~/.local/bin/switchmate`), so the
    /// bundle is found from the real path instead: `SwitchMate.app/Contents/MacOS/SwitchMate`.
    static func appBundle(executableURL: URL?) -> Bundle? {
        guard let executable = executableURL?.resolvingSymlinksInPath() else { return nil }
        let bundleURL = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard bundleURL.pathExtension == "app", let bundle = Bundle(url: bundleURL), bundle.bundleIdentifier != nil else {
            return nil
        }
        return bundle
    }

    /// Path this process was started from, symlinks included.
    private static var processExecutableURL: URL? {
        var size = UInt32(MAXPATHLEN)
        var buffer = [CChar](repeating: 0, count: Int(size))
        guard _NSGetExecutablePath(&buffer, &size) == 0 else { return nil }
        return URL(fileURLWithPath: String(cString: buffer))
    }

    // MARK: - Entry point

    /// Runs `switchmate <arguments>` and exits. Never returns to the app's startup code.
    static func main(_ arguments: [String]) -> Never {
        let output = run(arguments, context: .live)
        if !output.stdout.isEmpty { print(output.stdout) }
        if !output.stderr.isEmpty { writeError(output.stderr) }
        exit(output.exitCode)
    }

    static func writeError(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    // MARK: - Commands

    struct Output: Equatable {
        var stdout = ""
        var stderr = ""
        var exitCode: Int32 = 0
    }

    private struct Reply {
        let text: String
        let json: Any
    }

    static func run(_ arguments: [String], context: Context) -> Output {
        let wantsJSON = arguments.contains("--json")
        let positional = arguments.filter { $0 != "--json" }
        do {
            let reply = try execute(positional, context: context)
            return Output(stdout: wantsJSON ? json(reply.json, pretty: true) : reply.text)
        } catch {
            let failure = error as? Failure ?? Failure(code: "internal_error", message: String(describing: error))
            if wantsJSON {
                return Output(stdout: json(failure.json, pretty: true), exitCode: failure.exitCode)
            }
            return Output(stderr: "switchmate: \(failure.message)", exitCode: failure.exitCode)
        }
    }

    private static func execute(_ arguments: [String], context: Context) throws -> Reply {
        let rest = Array(arguments.dropFirst())
        switch arguments.first {
        case nil, "help", "--help", "-h":
            return Reply(text: helpText, json: ["help": helpText])
        case "--version", "-v":
            return Reply(
                text: "switchmate \(context.version) (\(context.build))",
                json: ["version": context.version, "build": context.build]
            )
        case "status":
            try expectNoArguments(rest, for: "status")
            let status = context.status()
            return Reply(text: statusText(status), json: status)
        case "config":
            return try config(rest, context: context)
        case "preset":
            return try preset(rest, context: context)
        case "show", "hide":
            let action = arguments[0]
            try expectNoArguments(rest, for: action)
            let result = try context.control(action: action)
            return Reply(text: "Sent '\(action)' to SwitchMate (pid \(result["pid"] ?? "?")).", json: result)
        case let command?:
            throw Failure.usage("Unknown command '\(command)'.")
        }
    }

    private static func config(_ arguments: [String], context: Context) throws -> Reply {
        let registry = context.registry
        switch (arguments.first ?? "list", arguments.dropFirst().count) {
        case ("list", 0):
            return Reply(text: settingsTable(registry), json: ["settings": registry.list()])
        case ("get", 1):
            let setting = try context.getSetting(key: arguments[1])
            return Reply(text: text(setting["currentValue"]), json: setting)
        case ("set", 2):
            let setting = try context.setSetting(key: arguments[1], rawValue: arguments[2])
            return Reply(text: "\(arguments[1]) = \(text(setting["currentValue"]))", json: ["ok": true, "setting": setting])
        case ("reset", 0), ("reset", 1):
            let key = arguments.count > 1 ? arguments[1] : nil
            let settings = try context.resetSettings(key: key)
            let summary = key.map { "\($0) = \(text(settings.first?["currentValue"])) (default)" }
                ?? "Reset \(settings.count) settings to their defaults."
            return Reply(text: summary, json: ["ok": true, "settings": settings])
        case ("list", _), ("get", _), ("set", _), ("reset", _):
            throw Failure.usage("Usage: switchmate config list | get <key> | set <key> <value> | reset [<key>].")
        case let (subcommand, _):
            throw Failure.usage("Unknown config command '\(subcommand)'.")
        }
    }

    private static func preset(_ arguments: [String], context: Context) throws -> Reply {
        switch (arguments.first ?? "list", arguments.dropFirst().count) {
        case ("list", 0):
            let lines = SwitchMateCLIRegistry.presets.map { preset in
                let values = preset.values.map { "\($0.key)=\($0.rawValue)" }.joined(separator: ", ")
                return "\(preset.name)\n    \(preset.description)\n    \(values)"
            }
            return Reply(
                text: lines.joined(separator: "\n\n"),
                json: ["presets": SwitchMateCLIRegistry.presets.map(SwitchMateCLIRegistry.describe)]
            )
        case ("apply", 1):
            let name = arguments[1]
            let settings = try context.applyPreset(name: name)
            let lines = settings.map { "  \(text($0["key"])) = \(text($0["currentValue"]))" }
            return Reply(
                text: (["Applied preset '\(name)':"] + lines).joined(separator: "\n"),
                json: ["ok": true, "preset": name, "settings": settings]
            )
        case ("list", _), ("apply", _):
            throw Failure.usage("Usage: switchmate preset list | apply <name>.")
        case let (subcommand, _):
            throw Failure.usage("Unknown preset command '\(subcommand)'.")
        }
    }

    private static func expectNoArguments(_ arguments: [String], for command: String) throws {
        guard arguments.isEmpty else {
            throw Failure.usage("`switchmate \(command)` takes no arguments.")
        }
    }

    // MARK: - Rendering

    static var helpText: String {
        let presets = SwitchMateCLIRegistry.presets.map(\.name).joined(separator: ", ")
        return """
        switchmate: inspect, configure and control SwitchMate

        USAGE
          switchmate <command> [--json]

        COMMANDS
          status                      Version, running app, permissions and update feed
          config list                 Every setting with its value, default and allowed values
          config get <key>            Print one setting's value
          config set <key> <value>    Change a setting (validated, applied to the running app)
          config reset [<key>]        Restore one setting, or all listed settings, to defaults
          preset list                 Show the available presets
          preset apply <name>         Apply a preset: \(presets)
          show                        Open the window switcher
          hide                        Close the window switcher without switching windows
          help, --help, -h            Show this help
          --version, -v               Show the version

        EXAMPLES
          switchmate config set windowSwitcherLayout appIcons
          switchmate config set previewCornerRadius 14
          switchmate config set hoverHighlightColor '#3B82F6'   (quote it: a bare # starts a shell comment)
          switchmate config set customBackgroundColor none      (back to the default background)
          switchmate config list --json

        Add --json to any command for machine-readable output.
        Changes reach the running app immediately; there is no need to restart it.
        """
    }

    private static func statusText(_ status: [String: Any]) -> String {
        let running = status["running"] as? Bool == true
        let fromApp = status["permissionsSource"] as? String == "app"
        func permission(_ key: String) -> String {
            (status[key] as? Bool == true ? "granted" : "not granted") + (fromApp ? "" : " (as seen by this shell)")
        }
        var lines = [
            "SwitchMate \(text(status["version"])) (\(text(status["build"])))",
            "  Bundle ID:         \(text(status["bundleId"]))",
            "  Running:           \(running ? "yes (pid \(text(status["pid"])))" : "no")",
            "  Accessibility:     \(permission("accessibility"))",
            "  Screen Recording:  \(permission("screenRecording"))",
            "  Update feed:       \(status["feedURL"] is NSNull ? "none" : text(status["feedURL"]))",
        ]
        if !fromApp {
            lines.append(running
                ? "  SwitchMate didn't answer, so these are the permissions of the process that ran this command."
                : "  These are the permissions of the process that ran this command; start SwitchMate to see its own.")
        }
        return lines.joined(separator: "\n")
    }

    private static func settingsTable(_ registry: SwitchMateCLIRegistry) -> String {
        let header = ["KEY", "VALUE", "DEFAULT", "ALLOWED"]
        let rows = SwitchMateCLIRegistry.settings.map { setting in
            [setting.key, registry.currentValue(of: setting).text, setting.defaultValue.text, setting.kind.constraint]
        }
        let widths = (0 ..< 3).map { column in ([header] + rows).map { $0[column].count }.max() ?? 0 }
        return ([header] + rows).map { row in
            row.enumerated().map { index, cell in
                index < 3 ? cell.padding(toLength: widths[index] + 2, withPad: " ", startingAt: 0) : cell
            }.joined()
        }.joined(separator: "\n")
    }

    /// A JSON-ready value as plain text, without Foundation's `1`/`0` rendering of booleans.
    private static func text(_ value: Any?) -> String {
        switch value {
        case let value as String: value
        case is NSNull: SwitchMateCLIRegistry.Value.null.text
        case let value as NSNumber where CFGetTypeID(value) == CFBooleanGetTypeID(): String(value.boolValue)
        case let value as Bool: String(value)
        case let value?: String(describing: value)
        case nil: ""
        }
    }

    static func json(_ object: Any, pretty: Bool = false) -> String {
        var options: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes]
        if pretty { options.insert(.prettyPrinted) }
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: options)
        else { return "null" }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Permissions round trip

    /// Called in the app: answers a `permissions` command with what this process is granted.
    static func postPermissionsReply() {
        let payload = json(["accessibility": AXIsProcessTrusted(), "screenRecording": CGPreflightScreenCaptureAccess()])
        DistributedNotificationCenter.default().postNotificationName(
            permissionsReplyNotification, object: payload, userInfo: nil, deliverImmediately: true
        )
    }

    static func decodePermissionsReply(_ payload: String?) -> Permissions? {
        guard let data = payload?.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accessibility = object["accessibility"] as? Bool,
              let screenRecording = object["screenRecording"] as? Bool
        else { return nil }
        return Permissions(accessibility: accessibility, screenRecording: screenRecording, source: "app")
    }

    private final class PermissionsReplyReceiver: NSObject {
        var permissions: Permissions?

        @objc func receive(_ notification: Notification) {
            permissions = decodePermissionsReply(notification.object as? String)
        }
    }

    /// Asks the running app for its own permissions and waits briefly for the answer. Returns nil
    /// if it doesn't answer (an older build, or the app is still launching).
    private static func requestPermissionsFromApp(timeout: TimeInterval = 1) -> Permissions? {
        let center = DistributedNotificationCenter.default()
        let receiver = PermissionsReplyReceiver()
        center.addObserver(
            receiver,
            selector: #selector(PermissionsReplyReceiver.receive(_:)),
            name: permissionsReplyNotification,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
        defer { center.removeObserver(receiver) }

        center.postNotificationName(commandNotification, object: "permissions", userInfo: nil, deliverImmediately: true)
        let deadline = Date().addingTimeInterval(timeout)
        while receiver.permissions == nil, Date() < deadline {
            RunLoop.current.run(mode: .default, before: min(deadline, Date().addingTimeInterval(0.05)))
        }
        return receiver.permissions
    }
}
