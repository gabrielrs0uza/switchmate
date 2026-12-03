import Defaults
import SwiftUI

typealias QuickSetupChips = InteractionStyleChips

/// Compact one-click Interaction Style strip at the top of Settings → Switcher.
/// Applies a CLI preset through the same validated, all-or-nothing path as `switchmate preset apply`,
/// so Settings, Menu Bar, and CLI can never drift apart.
struct InteractionStyleChips: View {
    struct Item: Identifiable {
        let presetName: String
        let title: String
        let subtitle: String
        let symbol: String
        var isRecommended = false
        var id: String { presetName }
    }

    static let items: [Item] = [
        Item(
            presetName: "classic-keyboard",
            title: String(localized: "Classic Keyboard", comment: "Interaction style preset"),
            subtitle: String(localized: "Hold ⌥ Tab, let go to switch", comment: "Interaction style preset subtitle"),
            symbol: "keyboard"
        ),
        Item(
            presetName: "hybrid",
            title: String(localized: "Hybrid", comment: "Interaction style preset"),
            subtitle: String(localized: "Hold ⌥ Tab; swipe stays open", comment: "Interaction style preset subtitle"),
            symbol: "sparkles",
            isRecommended: true
        ),
        Item(
            presetName: "stay-open",
            title: String(localized: "Stay Open & Search", comment: "Interaction style preset"),
            subtitle: String(localized: "Tap to open, type or click", comment: "Interaction style preset subtitle"),
            symbol: "magnifyingglass"
        ),
    ]

    // Read every key written by any flagship style so chips redraw immediately from Settings, Menu Bar, or CLI.
    @Default(.enableWindowSwitcher) private var enableWindowSwitcher
    @Default(.preventSwitcherHide) private var preventSwitcherHide
    @Default(.pressShortcutAgainToCloseSwitcher) private var pressShortcutAgainToCloseSwitcher
    @Default(.enableTrackpadSwitcherSwipe) private var enableTrackpadSwitcherSwipe
    @Default(.enableTrackpadSwipeDownToDismiss) private var enableTrackpadSwipeDownToDismiss
    @Default(.trackpadSwitcherSwipeFingers) private var trackpadSwitcherSwipeFingers
    @Default(.trackpadSwitcherSwipeDirection) private var trackpadSwitcherSwipeDirection
    @Default(.trackpadSwipeStaysOpen) private var trackpadSwipeStaysOpen
    @Default(.enableWindowSwitcherSearch) private var enableWindowSwitcherSearch
    @Default(.searchBarDisplayMode) private var searchBarDisplayMode
    @Default(.focusSearchOnWindowSwitcherOpen) private var focusSearchOnWindowSwitcherOpen
    @Default(.enableMouseHoverInSwitcher) private var enableMouseHoverInSwitcher

    @State private var justApplied: String?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 10, alignment: .top)], spacing: 10) {
                ForEach(Self.items) { item in
                    chip(item)
                }
            }

            if let failure {
                SettingsCallout(message: Text(verbatim: failure))
            }
        }
        .padding(.vertical, 2)
    }

    private func chip(_ item: Item) -> some View {
        let isActive = Self.isApplied(presetNamed: item.presetName)
        let showsApplied = justApplied == item.presetName
        return SettingsChoiceCardButton(isSelected: isActive, action: { apply(item) }) { isHovered in
            HStack(spacing: 8) {
                Image(systemName: item.symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(verbatim: item.title)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        if item.isRecommended {
                            Text("Recommended", comment: "Badge on the recommended interaction style")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                )
                                .lineLimit(1)
                        }
                    }
                    Text(verbatim: showsApplied ? String(localized: "Applied", comment: "Interaction style chip after applying") : item.subtitle)
                        .font(.caption)
                        .foregroundStyle(showsApplied ? AnyShapeStyle(Color.green) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if isActive || showsApplied {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(showsApplied ? Color.green : Color.accentColor)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                SettingsCardBackground(isHovered: isHovered)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isActive ? Color.accentColor.opacity(0.7) : Color.clear, lineWidth: 1.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .help(SwitchMateCLIRegistry.presets.first { $0.name == item.presetName }?.description ?? item.title)
    }

    private func apply(_ item: Item) {
        do {
            try SwitchMateCLIRegistry(defaults: .standard).applyPreset(name: item.presetName)
            failure = nil
            // Same signal the CLI sends, so parts of the app that cache settings re-read them.
            DistributedNotificationCenter.default().postNotificationName(
                SwitchMateCLI.settingsDidChangeNotification, object: nil, userInfo: nil, deliverImmediately: true
            )
            withAnimation(.easeOut(duration: 0.2)) { justApplied = item.presetName }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                withAnimation(.easeIn(duration: 0.2)) {
                    if justApplied == item.presetName { justApplied = nil }
                }
            }
        } catch {
            failure = String(localized: "Couldn't apply this style: \(String(describing: error))", comment: "Interaction style failure")
        }
    }

    /// Whether every value of the preset already matches the stored settings.
    static func isApplied(presetNamed name: String, registry: SwitchMateCLIRegistry = SwitchMateCLIRegistry(defaults: .standard)) -> Bool {
        guard let preset = SwitchMateCLIRegistry.presets.first(where: { $0.name == name }) else { return false }
        return isApplied(preset, registry: registry)
    }

    static func isApplied(_ preset: SwitchMateCLIRegistry.Preset, registry: SwitchMateCLIRegistry) -> Bool {
        preset.values.allSatisfy { pair in
            guard let (setting, value) = try? SwitchMateCLIRegistry.validate(key: pair.key, rawValue: pair.rawValue) else { return false }
            return registry.currentValue(of: setting) == value
        }
    }
}
