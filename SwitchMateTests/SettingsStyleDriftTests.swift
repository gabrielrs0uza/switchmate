import Foundation
import Testing

struct SettingsStyleDriftTests {
    private let sourceRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // SwitchMateTests
        .deletingLastPathComponent() // repo root
        .appendingPathComponent("SwitchMate/Views/Settings", isDirectory: true)

    private let convertedPanes = [
        "SwitcherSettingsView.swift",
        "AppearanceSettingsView.swift",
        "KeyboardSettingsView.swift",
        "TrackpadMouseSettingsView.swift",
        "GeneralSettingsView.swift",
    ]

    /// Pane file for each tab, used to check that rows sit on the right side of the Advanced group.
    private let paneForTab = [
        "Switcher": "SwitcherSettingsView.swift",
        "Appearance": "AppearanceSettingsView.swift",
        "Keyboard": "KeyboardSettingsView.swift",
        "Trackpad": "TrackpadMouseSettingsView.swift",
        "General": "GeneralSettingsView.swift",
    ]

    private let bannedPickerStyles = [
        ".pickerStyle(.segmented",
        ".pickerStyle(.radioGroup",
        ".pickerStyle(.inline",
        ".pickerStyle(.wheel",
        "pickerStyle(MenuPickerStyle())", // legacy spelling; .menu is the convention
        "pickerStyle(DefaultPickerStyle())",
    ]

    private let bannedButtonStyles = [
        ".buttonStyle(.borderedProminent",
        ".buttonStyle(.bordered)",
        ".buttonStyle(BorderedButtonStyle()",
        "AccentButtonStyle(",
    ]

    @Test func searchCatalogMatchesSearchTargets() throws {
        let appRoot = sourceRoot.deletingLastPathComponent().deletingLastPathComponent()
        let catalog = try String(contentsOf: sourceRoot.appendingPathComponent("Search/SettingsSearchCatalog.swift"), encoding: .utf8)
        let ids = Set(Self.matches(of: #"\bid: "([^"]+)""#, in: catalog))

        var targets = Set<String>()
        var prefixes = Set<String>()
        let enumerator = FileManager.default.enumerator(at: appRoot, includingPropertiesForKeys: nil)
        for case let file as URL in enumerator?.allObjects ?? [] where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            let found = Self.matches(of: #"settingsSearchTarget\("((?:[^"\\]|\\.)*)"\)"#, in: source)
                + Self.matches(of: #"\w+Target: "([^"]+)""#, in: source)
            for target in found {
                if let interpolation = target.range(of: "\\(") {
                    prefixes.insert(String(target[..<interpolation.lowerBound]))
                } else {
                    targets.insert(target)
                }
            }
        }

        let idsWithoutTarget = ids.filter { id in !targets.contains(id) && !prefixes.contains { id.hasPrefix($0) } }
        #expect(idsWithoutTarget.isEmpty, "Catalog ids with no settingsSearchTarget: \(idsWithoutTarget.sorted())")
        let targetsWithoutEntry = targets.subtracting(ids)
        #expect(targetsWithoutEntry.isEmpty, "settingsSearchTargets with no catalog entry: \(targetsWithoutEntry.sorted())")
    }

    /// Every catalog row that is filed as Advanced must be rendered inside its pane's
    /// `SettingsAdvancedGroup` (so search can expand it), and every front row outside it.
    @Test func advancedCatalogRowsLiveInsideTheAdvancedGroup() throws {
        let catalog = try String(contentsOf: sourceRoot.appendingPathComponent("Search/SettingsSearchCatalog.swift"), encoding: .utf8)
        let itemPattern = try NSRegularExpression(pattern: #"SettingsSearchItem\(\n(.*?)\n\s*\)"#, options: [.dotMatchesLineSeparators])
        var checked = 0
        for match in itemPattern.matches(in: catalog, range: NSRange(catalog.startIndex..., in: catalog)) {
            guard let range = Range(match.range(at: 1), in: catalog) else { continue }
            let block = String(catalog[range])
            guard let id = Self.matches(of: #"\bid: "([^"]+)""#, in: block).first,
                  let tab = Self.matches(of: #"tab: SettingsTab\.(\w+)\.rawValue"#, in: block).first
            else {
                Issue.record("Catalog item without a SettingsTab-typed tab: \(block.prefix(80))")
                continue
            }
            let isAdvanced = block.contains("isAdvanced: true")
            let paneName = paneForTab[tab.prefix(1).uppercased() + tab.dropFirst()] ?? ""
            let pane = try String(contentsOf: sourceRoot.appendingPathComponent(paneName), encoding: .utf8)
            guard let targetRange = pane.range(of: "settingsSearchTarget(\"\(id)\")"),
                  let groupRange = pane.range(of: "SettingsAdvancedGroup(tab:")
            else { continue } // Rendered by a shared component; the bijection test covers it.
            checked += 1
            // Rows are built in computed properties; Advanced ones are named advanced… (plus the
            // legacy glass tuning block that lives inside the Advanced background section).
            let before = pane[..<targetRange.lowerBound]
            let property = before.range(of: "private var ", options: .backwards)
                .map { String(before[$0.upperBound...].prefix(while: { $0.isLetter || $0.isNumber })) } ?? ""
            let isInAdvancedProperty = property.hasPrefix("advanced") || property == "legacyGlassTuning"
            #expect(isAdvanced == isInAdvancedProperty,
                    "\(id) is filed as \(isAdvanced ? "Advanced" : "front") but is rendered in \(property) in \(paneName)")
            _ = groupRange
        }
        #expect(checked > 80, "Expected most catalog rows to be found in their panes, found \(checked)")
    }

    @Test func settingsShowNoUpstreamBranding() throws {
        let viewsRoot = sourceRoot.deletingLastPathComponent()
        let enumerator = FileManager.default.enumerator(at: viewsRoot, includingPropertiesForKeys: nil)
        for case let file as URL in enumerator?.allObjects ?? [] where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            let literals = Self.matches(of: #""((?:[^"\\\n]|\\.)*)""#, in: source)
            for literal in literals where literal.localizedCaseInsensitiveContains("dockdoor") {
                Issue.record("\(file.lastPathComponent) shows \"\(literal)\"; user-facing text must say SwitchMate")
            }
        }
    }

    private static func matches(of pattern: String, in source: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: pattern)
        return regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap {
            Range($0.range(at: 1), in: source).map { String(source[$0]) }
        }
    }

    @Test func convertedPanesExist() {
        for pane in convertedPanes {
            let file = sourceRoot.appendingPathComponent(pane)
            #expect(FileManager.default.fileExists(atPath: file.path), "Missing converted pane source: \(pane)")
        }
    }

    @Test func settingsSourcesDoNotChainModifiersOntoControlFlow() throws {
        for file in try settingsSourceFiles() {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: .newlines)
            for index in lines.indices {
                let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("."), Self.modifierChainPattern.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) != nil else { continue }

                var previous = index - 1
                while previous >= 0, lines[previous].trimmingCharacters(in: .whitespaces).isEmpty {
                    previous -= 1
                }
                guard previous >= 0, lines[previous].trimmingCharacters(in: .whitespaces) == "}", let openerIndex = blockOpenerIndex(in: lines, closingAt: previous) else { continue }
                let openerText = lines[openerIndex].trimmingCharacters(in: .whitespaces)
                let isControlFlow = openerText.hasPrefix("if ")
                    || openerText.hasPrefix("if(")
                    || openerText.hasPrefix("ForEach")
                    || openerText.hasPrefix("switch ")
                    || openerText.hasSuffix("else {")

                #expect(
                    !isControlFlow,
                    "\(file.lastPathComponent):\(index + 1) chains \(trimmed) onto the block opened at line \(openerIndex + 1) (\(openerText.prefix(50))); wrap the block in a Group"
                )
            }
        }
    }

    private static let buttonCallPattern = try! NSRegularExpression(pattern: #"(^|[^A-Za-z])Button\s*[({]"#)

    private static let modifierChainPattern = try! NSRegularExpression(
        pattern: #"^\.(disabled|opacity|animation|onChange|onHover|padding|frame|help|controlSize|background|fixedSize|foregroundColor|hidden)\("#
    )

    private func settingsSourceFiles() throws -> [URL] {
        let enumerator = FileManager.default.enumerator(at: sourceRoot, includingPropertiesForKeys: nil)
        return ((enumerator?.allObjects as? [URL]) ?? []).filter { $0.pathExtension == "swift" }
    }

    private func blockOpenerIndex(in lines: [String], closingAt closeIndex: Int) -> Int? {
        var depth = 0
        var index = closeIndex
        while index >= 0 {
            for character in lines[index].reversed() {
                if character == "}" {
                    depth += 1
                } else if character == "{" {
                    depth -= 1
                    if depth == 0 {
                        return index
                    }
                }
            }
            index -= 1
        }
        return nil
    }

    @Test func convertedPanesUseTheFormKit() throws {
        for pane in convertedPanes {
            let source = try String(contentsOf: sourceRoot.appendingPathComponent(pane), encoding: .utf8)
            #expect(source.contains("SettingsFormView"), "\(pane) should be built on SettingsFormView")
            #expect(
                source.contains("SettingsSection(") || source.contains("SettingsListSection(") || source.contains("Section()"),
                "\(pane) should use SettingsSection for groups"
            )
        }
    }

    @Test func convertedPanesUseMenuPickersOnly() throws {
        for pane in convertedPanes {
            let source = try String(contentsOf: sourceRoot.appendingPathComponent(pane), encoding: .utf8)
            for banned in bannedPickerStyles {
                #expect(!source.contains(banned), "\(pane) uses \(banned); menu pickers only")
            }
        }
    }

    @Test func convertedPanesAvoidBorderedButtons() throws {
        for pane in convertedPanes {
            let source = try String(contentsOf: sourceRoot.appendingPathComponent(pane), encoding: .utf8)
            let withoutComments = stripLineComments(source)
            for banned in bannedButtonStyles {
                #expect(!withoutComments.contains(banned), "\(pane) uses \(banned); bordered buttons are not part of the settings style")
            }
        }
    }

    @Test func convertedPanesStyleEveryButton() throws {
        for pane in convertedPanes {
            let source = try stripLineComments(String(contentsOf: sourceRoot.appendingPathComponent(pane), encoding: .utf8))
            let lines = source.components(separatedBy: .newlines)

            var index = 0
            while index < lines.count {
                let line = lines[index]
                let trimmed = line.trimmingCharacters(in: .whitespaces)

                let isCall = Self.buttonCallPattern.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) != nil
                    && !trimmed.contains("struct ") && !trimmed.contains("func ")
                guard isCall else {
                    index += 1
                    continue
                }

                let leading = indentWidth(of: line)
                let statement = contiguousStatement(in: lines, from: index, atIndent: leading)
                let statementLines = statement.components(separatedBy: "\n")
                    .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                let hasStyle = trimmed.contains(".buttonStyle(") || statementLines.indices.dropFirst().contains { i in
                    let previous = statementLines[i - 1].trimmingCharacters(in: .whitespaces)
                    let continuesChain = previous.hasPrefix(".")
                        || (i == 1 && !previous.hasSuffix("{"))
                        || (previous.hasPrefix("}") && indentWidth(of: statementLines[i - 1]) == leading)
                    return statementLines[i].trimmingCharacters(in: .whitespaces).hasPrefix(".buttonStyle(") && continuesChain
                }

                #expect(hasStyle, "\(pane):\(index + 1) has a Button without an explicit style:\n\(statement)")

                index += 1
            }
        }
    }

    private func contiguousStatement(in lines: [String], from startLine: Int, atIndent: Int) -> String {
        var collected = [lines[startLine]]
        var index = startLine + 1

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                collected.append(line)
                index += 1
                continue
            }
            let leading = indentWidth(of: line)
            if leading > atIndent {
                collected.append(line)
                index += 1
            } else if leading == atIndent, trimmed.hasPrefix(".") || trimmed.hasPrefix("}") {
                collected.append(line)
                index += 1
            } else {
                break
            }
        }

        return collected.joined(separator: "\n")
    }

    private func indentWidth(of line: String) -> Int {
        line.prefix(while: { $0 == " " || $0 == "\t" }).count
    }

    private func stripLineComments(_ source: String) -> String {
        source
            .components(separatedBy: .newlines)
            .map { line -> String in
                if let range = line.range(of: "//") {
                    return String(line[..<range.lowerBound])
                }
                return line
            }
            .joined(separator: "\n")
    }
}
