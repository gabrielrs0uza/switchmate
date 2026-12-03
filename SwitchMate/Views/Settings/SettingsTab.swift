import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case switcher = "Switcher"
    case appearance = "Appearance"
    case keyboard = "Keyboard"
    case trackpad = "Trackpad"
    case general = "General"

    var id: String {
        rawValue
    }

    /// Maps tab names from before the five-tab layout, so a stale string still opens a sensible tab.
    init?(legacyRawValue: String) {
        if let tab = SettingsTab(rawValue: legacyRawValue) {
            self = tab
            return
        }
        switch legacyRawValue {
        case "WindowSwitcher", "Filters": self = .switcher
        case "Gestures": self = .trackpad
        case "Keybinds": self = .keyboard
        case "Advanced", "Support": self = .general
        default: return nil
        }
    }

    var localizedTitle: String {
        switch self {
        case .switcher: String(localized: "Switcher", comment: "Settings tab title")
        case .appearance: String(localized: "Appearance", comment: "Settings Tab")
        case .keyboard: String(localized: "Keyboard", comment: "Settings tab title")
        case .trackpad: String(localized: "Trackpad & Mouse", comment: "Settings tab title")
        case .general: String(localized: "General", comment: "Settings tab title")
        }
    }

    var localizedSubtitle: String {
        switch self {
        case .switcher: String(localized: "Style, layout, search and which windows show", comment: "Settings tab subtitle")
        case .appearance: String(localized: "Style, colors, size and window details", comment: "Settings tab subtitle")
        case .keyboard: String(localized: "Shortcuts and keys while the switcher is open", comment: "Settings tab subtitle")
        case .trackpad: String(localized: "Swipes, haptics and mouse actions", comment: "Settings tab subtitle")
        case .general: String(localized: "Permissions, startup, updates and backup", comment: "Settings tab subtitle")
        }
    }

    var systemImage: String {
        switch self {
        case .switcher: "uiwindow.split.2x1"
        case .appearance: "paintpalette.fill"
        case .keyboard: "keyboard.fill"
        case .trackpad: "hand.point.up.left.fill"
        case .general: "gearshape.fill"
        }
    }

    /// Fill of the System Settings-style squircle behind the sidebar icon.
    var iconColor: Color {
        switch self {
        case .switcher: .blue
        case .appearance: .purple
        case .keyboard: Color(nsColor: .systemGray)
        case .trackpad: .orange
        case .general: Color(nsColor: .systemGray)
        }
    }
}
