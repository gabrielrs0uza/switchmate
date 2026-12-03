import AppKit
import SwiftUI

enum SettingsSidebarRow {
    static let tabs: [SettingsTab] = SettingsTab.allCases

    static func tab(movingBy offset: Int, from current: SettingsTab) -> SettingsTab? {
        guard let index = tabs.firstIndex(of: current), tabs.indices.contains(index + offset) else { return nil }
        return tabs[index + offset]
    }
}

struct SettingsSidebar: View {
    @Binding var selectedTab: SettingsTab
    let isSearching: Bool
    let accessibilityGranted: Bool
    let screenRecordingGranted: Bool
    let select: (SettingsTab) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(SettingsSidebarRow.tabs) { tab in
                        SettingsSidebarTabRow(tab: tab, isSelected: !isSearching && tab == selectedTab) {
                            select(tab)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
            .modifier(SidebarScrollEdgeModifier())

            Divider()
                .padding(.horizontal, 14)

            PermissionStatusPill(
                accessibilityGranted: accessibilityGranted,
                screenRecordingGranted: screenRecordingGranted
            ) {
                select(.general)
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            SettingsBrandFooter()
        }
        .focusable()
        .settingsFocusEffectDisabled()
        .onMoveCommand { direction in
            let offset = switch direction {
            case .up: -1
            case .down: 1
            default: 0
            }
            guard offset != 0, let tab = SettingsSidebarRow.tab(movingBy: offset, from: selectedTab) else { return }
            select(tab)
        }
    }
}

/// The app icon, name and version anchoring the bottom of the Settings sidebar.
struct SettingsBrandFooter: View {
    var bundle: Bundle = .main

    /// "v0.1.0", read from the bundle so it always matches the build.
    static func versionCaption(bundle: Bundle = .main) -> String? {
        guard let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !version.isEmpty
        else { return nil }
        return "v" + version
    }

    private var buildNumber: String? {
        bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    var body: some View {
        let caption = Self.versionCaption(bundle: bundle)
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
                .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "SwitchMate")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let caption {
                    Text(verbatim: caption)
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .help(Text(verbatim: ["SwitchMate", caption, buildNumber.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")))
        .accessibilityElement(children: .combine)
    }
}

private struct SettingsSidebarTabRow: View {
    let tab: SettingsTab
    let isSelected: Bool
    let select: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    private static let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)

    var body: some View {
        Button(action: select) {
            HStack(spacing: 9) {
                SettingsSquircleIcon(systemName: tab.systemImage, color: tab.iconColor)

                Text(verbatim: tab.localizedTitle)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background {
                if isSelected {
                    Self.shape
                        .fill(.quaternary.opacity(reduceTransparency ? 0.65 : 0.45))
                        .overlay(Self.shape.fill(Color.accentColor.opacity(reduceTransparency ? 0.35 : 0.22)))
                        .overlay(Self.shape.strokeBorder(Color.accentColor.opacity(reduceTransparency ? 0.42 : 0.28), lineWidth: 1))
                }
            }
            .overlay {
                if isSelected, differentiateWithoutColor {
                    Self.shape.strokeBorder(.primary, lineWidth: 1.5)
                }
            }
            .contentShape(Self.shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The colored rounded-square icon System Settings uses for its sidebar rows.
struct SettingsSquircleIcon: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(color.gradient)
            )
            .accessibilityHidden(true)
    }
}

private struct PermissionStatusPill: View {
    let accessibilityGranted: Bool
    let screenRecordingGranted: Bool
    let action: () -> Void

    @State private var isHovered = false

    private var allGranted: Bool {
        accessibilityGranted && screenRecordingGranted
    }

    private var message: String {
        if allGranted {
            return String(localized: "All permissions granted", comment: "Settings sidebar permission status")
        }
        if !accessibilityGranted {
            return String(localized: "Accessibility off", comment: "Settings sidebar permission status")
        }
        return String(localized: "Screen Recording off", comment: "Settings sidebar permission status")
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Circle()
                    .fill(allGranted ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(verbatim: message)
                    .font(.caption)
                    .foregroundStyle(allGranted ? .secondary : .primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !allGranted {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.08 : 0.05))
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(String(localized: "Open permissions in General", comment: "Settings sidebar permission status tooltip"))
        .accessibilityLabel(Text(verbatim: message))
    }
}

private struct SidebarScrollEdgeModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

private struct FocusEffectDisabledModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.focusEffectDisabled()
        } else {
            content
        }
    }
}

extension View {
    /// Hides the focus ring on macOS 14 and newer; a no-op on older systems.
    func settingsFocusEffectDisabled() -> some View {
        modifier(FocusEffectDisabledModifier())
    }
}
