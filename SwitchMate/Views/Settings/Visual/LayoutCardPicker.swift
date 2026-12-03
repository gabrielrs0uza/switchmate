import SwiftUI

/// Switcher › Layout: three picture cards for Thumbnails, Compact List and App Icons.
struct LayoutCardPicker: View {
    @Binding var layout: WindowSwitcherLayout
    let hasScreenRecordingPermission: Bool
    /// `disableImagePreview`: the "Always use compact list" switch.
    let thumbnailsForcedOff: Bool
    let onGrantScreenRecording: () -> Void
    let onShowThumbnails: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsChoiceCardRow(
                selection: $layout,
                options: WindowSwitcherLayout.allCases,
                minCardWidth: 150,
                title: { Text(verbatim: $0.localizedName) },
                subtitle: { Text(verbatim: Self.subtitle(for: $0)) },
                badge: badge(for:)
            ) { option, isSelected in
                LayoutWireframe(layout: option, isSelected: isSelected)
            }

            if layout == .thumbnails, !hasScreenRecordingPermission {
                SettingsCallout(
                    tone: .info,
                    icon: "list.bullet",
                    message: Text("Thumbnails need Screen Recording permission. Until it's granted, the switcher shows the compact list."),
                    actionTitle: "Grant Access",
                    action: onGrantScreenRecording
                )
            } else if layout == .thumbnails, thumbnailsForcedOff {
                SettingsCallout(
                    tone: .info,
                    icon: "list.bullet",
                    message: Text("Thumbnails are turned off by “Always use compact list” in Advanced, so the switcher shows the compact list."),
                    actionTitle: "Show Thumbnails",
                    action: onShowThumbnails
                )
            }
        }
    }

    static func subtitle(for layout: WindowSwitcherLayout) -> String {
        switch layout {
        case .thumbnails: String(localized: "A picture of each window", comment: "Layout card subtitle")
        case .compactList: String(localized: "App icon and window title", comment: "Layout card subtitle")
        case .appIcons: String(localized: "Big app icons with titles", comment: "Layout card subtitle")
        }
    }

    private func badge(for layout: WindowSwitcherLayout) -> SettingsChoiceBadge? {
        switch layout {
        case .thumbnails:
            hasScreenRecordingPermission
                ? .ok(String(localized: "Screen Recording granted", comment: "Layout card badge"))
                : .lock(String(localized: "Needs Screen Recording", comment: "Layout card badge"))
        case .compactList, .appIcons:
            .ok(String(localized: "No permission needed", comment: "Layout card badge"))
        }
    }
}

/// A drawn miniature of a switcher layout: pure shapes, so it follows light and dark mode and the
/// accent color.
struct LayoutWireframe: View {
    let layout: WindowSwitcherLayout
    var isSelected = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private let ink = Color.primary.opacity(0.22)
    private let faintInk = Color.primary.opacity(0.12)

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                // The switcher panel, drawn in the SwitchMate glass style.
                RoundedRectangle(cornerRadius: size.height * 0.12, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: size.height * 0.12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.75)
                    )
                    .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                    .padding(size.height * 0.1)

                content(in: CGSize(width: size.width * 0.8, height: size.height * 0.8))
                    .frame(width: size.width * 0.8, height: size.height * 0.8)
            }
            .frame(width: size.width, height: size.height)
        }
        .background(
            LinearGradient(
                colors: [Color.accentColor.opacity(0.18), Color.teal.opacity(0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .onChange(of: isSelected) { selected in
            guard selected, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.17)) { pulse = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                withAnimation(.easeIn(duration: 0.17)) { pulse = false }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func content(in size: CGSize) -> some View {
        switch layout {
        case .thumbnails: thumbnails(in: size)
        case .compactList: compactList(in: size)
        case .appIcons: appIcons(in: size)
        }
    }

    private var highlight: Color {
        isSelected ? Color.accentColor : Color.accentColor.opacity(0.55)
    }

    private func thumbnails(in size: CGSize) -> some View {
        let spacing = size.width * 0.04
        let width = (size.width - spacing * 4) / 3
        let height = (size.height - spacing * 3) / 2
        return VStack(spacing: spacing) {
            HStack(spacing: spacing) {
                miniWindow(width: width, height: height, highlighted: true)
                miniWindow(width: width, height: height)
                miniWindow(width: width, height: height)
            }
            HStack(spacing: spacing) {
                miniWindow(width: width, height: height)
                miniWindow(width: width, height: height)
            }
        }
    }

    private func miniWindow(width: CGFloat, height: CGFloat, highlighted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: height * 0.08) {
            Rectangle()
                .fill(highlighted ? highlight.opacity(0.85) : ink)
                .frame(height: height * 0.15)
            Capsule().fill(faintInk).frame(width: width * 0.7, height: height * 0.08)
                .padding(.leading, width * 0.1)
            Capsule().fill(faintInk).frame(width: width * 0.5, height: height * 0.08)
                .padding(.leading, width * 0.1)
            Spacer(minLength: 0)
        }
        .frame(width: width, height: height)
        .background(Color.primary.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(highlighted ? highlight : Color.clear, lineWidth: 1.5)
        )
        .scaleEffect(highlighted && pulse ? 1.06 : 1)
    }

    private func compactList(in size: CGSize) -> some View {
        let rowHeight = size.height / 5.2
        let widths: [CGFloat] = [0.62, 0.45, 0.7, 0.52]
        return VStack(alignment: .leading, spacing: rowHeight * 0.25) {
            ForEach(widths.indices, id: \.self) { index in
                let highlighted = index == 0
                HStack(spacing: size.width * 0.04) {
                    RoundedRectangle(cornerRadius: rowHeight * 0.22, style: .continuous)
                        .fill(highlighted ? highlight : ink)
                        .frame(width: rowHeight * 0.75, height: rowHeight * 0.75)
                    Capsule()
                        .fill(highlighted ? Color.primary.opacity(0.35) : faintInk)
                        .frame(width: size.width * widths[index], height: rowHeight * 0.26)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, size.width * 0.03)
                .frame(height: rowHeight)
                .background(
                    RoundedRectangle(cornerRadius: rowHeight * 0.3, style: .continuous)
                        .fill(highlighted ? highlight.opacity(0.18) : Color.clear)
                )
                .scaleEffect(highlighted && pulse ? 1.04 : 1)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func appIcons(in size: CGSize) -> some View {
        let icon = min(size.width / 5.6, size.height * 0.42)
        let tints: [Color] = [.blue, .orange, .green, .purple]
        return HStack(spacing: icon * 0.32) {
            ForEach(tints.indices, id: \.self) { index in
                let highlighted = index == 0
                VStack(spacing: icon * 0.16) {
                    RoundedRectangle(cornerRadius: icon * 0.24, style: .continuous)
                        .fill(tints[index].opacity(highlighted ? 0.9 : 0.45).gradient)
                        .frame(width: icon, height: icon)
                    Capsule()
                        .fill(highlighted ? Color.primary.opacity(0.35) : faintInk)
                        .frame(width: icon * 0.8, height: icon * 0.12)
                }
                .padding(icon * 0.14)
                .background(
                    RoundedRectangle(cornerRadius: icon * 0.28, style: .continuous)
                        .fill(highlighted ? highlight.opacity(0.2) : Color.clear)
                )
                .scaleEffect(highlighted && pulse ? 1.06 : 1)
            }
        }
        .frame(width: size.width, height: size.height)
    }
}
