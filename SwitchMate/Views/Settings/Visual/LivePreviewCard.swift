import Defaults
import SwiftUI

/// Appearance's pinned header: the real switcher renderer over the wallpaper, with mock
/// windows, plus a quick layout switcher bound to the same `windowSwitcherLayout` key as the
/// Switcher tab's layout cards.
struct LivePreviewCard: View {
    @Default(.windowSwitcherLayout) private var windowSwitcherLayout
    @Default(.switcherAppIconScale) private var appIconScale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Live Preview", comment: "Header of the switcher preview on the Appearance tab")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                SettingsSegmentedChips(
                    selection: $windowSwitcherLayout,
                    options: [
                        SettingsChipOption(.thumbnails, String(localized: "Thumbnails", comment: "Window switcher layout option"), symbol: "rectangle.grid.2x2"),
                        SettingsChipOption(.compactList, String(localized: "List", comment: "Short name of the Compact List layout"), symbol: "list.bullet"),
                        SettingsChipOption(.appIcons, String(localized: "Icons", comment: "Short name of the App Icons layout"), symbol: "square.grid.3x1.below.line.grid.1x2"),
                    ],
                    compact: true
                )
            }

            SettingsMockPreview(maxHeight: 170, cyclesSelection: true)
                // The mock windows are measured once; a fresh identity re-measures them when the
                // layout or the App Icons card size changes.
                .id(PreviewIdentity(layout: windowSwitcherLayout, appIconScale: appIconScale))
        }
    }
}

private struct PreviewIdentity: Hashable {
    let layout: WindowSwitcherLayout
    let appIconScale: CGFloat
}
