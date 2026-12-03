import AppKit
import Defaults
import Foundation

// MARK: - Shared Command Logic

/// Logic behind SwitchMate's AppleScript commands.
enum SwitchMateCommands {
    static let suiteName = "SwitchMate Suite"

    /// Opens the window switcher through the same session path as the keyboard and trackpad, so
    /// navigation, selection, dismissal and feedback behave identically.
    @MainActor
    static func showSwitcher() -> String {
        guard Defaults[.enableWindowSwitcher] else {
            return "error: The window switcher is turned off in SwitchMate settings"
        }
        guard let keybindHelper = (NSApp.delegate as? AppDelegate)?.keybindHelper else {
            return "error: The window switcher is not available"
        }
        keybindHelper.openSwitcherFromScript()
        return "ok"
    }

    /// Closes the window switcher without switching windows. Does nothing if it isn't open.
    @MainActor
    static func hideSwitcher() {
        (NSApp.delegate as? AppDelegate)?.keybindHelper?.dismissSwitcherFromScript()
    }

    /// Help text generated from the scripting definition, so it can't drift from the real commands.
    static func getHelp() -> String {
        guard let sdefURL = Bundle.main.url(forResource: "SwitchMate", withExtension: "sdef"),
              let sdefData = try? Data(contentsOf: sdefURL),
              let xml = try? XMLDocument(data: sdefData),
              let commands = try? xml.nodes(forXPath: "//suite[@name='\(suiteName)']/command")
        else {
            return "error: Could not load command definitions"
        }

        var lines: [String] = ["SwitchMate AppleScript Commands", ""]

        for case let command as XMLElement in commands {
            guard let name = command.attribute(forName: "name")?.stringValue,
                  let description = command.attribute(forName: "description")?.stringValue
            else { continue }

            lines.append("  \(name)")
            lines.append("      \(description)")
            lines.append("")
        }

        lines.append("  quit")
        lines.append("      Quit SwitchMate.")
        lines.append("")
        lines.append("USAGE: tell application \"SwitchMate\" to <command>")

        return lines.joined(separator: "\n")
    }
}

// MARK: - AppleScript Command Handlers

@objc(ShowSwitcherCommand)
class ShowSwitcherCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        MainActor.assumeIsolated {
            SwitchMateCommands.showSwitcher()
        }
    }
}

@objc(GetHelpCommand)
class GetHelpCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        SwitchMateCommands.getHelp()
    }
}
