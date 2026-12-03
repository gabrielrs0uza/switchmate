import AppKit
import SwiftUI

/// The art for the "When you let go" cards: a keycap lifting, then either one window coming
/// forward or the switcher staying up while the pointer picks a window.
struct ReleaseBehaviorArt: View {
    let switchesOnRelease: Bool
    var isSelected = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let unit = min(size.width / 9, size.height / 4.2)
            HStack(spacing: unit * 0.45) {
                VStack(spacing: unit * 0.15) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: unit * 0.5, weight: .bold))
                        .foregroundStyle(Color.accentColor.opacity(isSelected ? 1 : 0.6))
                    keycap(unit: unit)
                }

                Image(systemName: "arrow.right")
                    .font(.system(size: unit * 0.45, weight: .semibold))
                    .foregroundStyle(.tertiary)

                if switchesOnRelease {
                    focusedWindow(unit: unit)
                } else {
                    stayingPanel(unit: unit)
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .background(
            LinearGradient(
                colors: [Color.accentColor.opacity(0.14), Color.indigo.opacity(0.1)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .accessibilityHidden(true)
    }

    private func keycap(unit: CGFloat) -> some View {
        Text(verbatim: "⌥")
            .font(.system(size: unit * 0.55, weight: .medium, design: .rounded))
            .foregroundStyle(.primary.opacity(0.8))
            .frame(width: unit * 1.15, height: unit * 1.05)
            .background(
                RoundedRectangle(cornerRadius: unit * 0.22, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(0.18), radius: 0.5, y: 1)
            )
    }

    private func focusedWindow(unit: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: unit * 0.18, style: .continuous)
                .fill(Color.primary.opacity(0.08))
                .frame(width: unit * 2.6, height: unit * 1.8)
                .offset(x: unit * 0.35, y: -unit * 0.3)
            VStack(alignment: .leading, spacing: unit * 0.14) {
                Rectangle()
                    .fill(Color.accentColor.opacity(0.85))
                    .frame(height: unit * 0.3)
                Capsule().fill(Color.primary.opacity(0.15)).frame(width: unit * 1.6, height: unit * 0.14)
                    .padding(.leading, unit * 0.2)
                Capsule().fill(Color.primary.opacity(0.15)).frame(width: unit * 1.1, height: unit * 0.14)
                    .padding(.leading, unit * 0.2)
                Spacer(minLength: 0)
            }
            .frame(width: unit * 2.6, height: unit * 1.8)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: unit * 0.18, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
        }
    }

    private func stayingPanel(unit: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            HStack(spacing: unit * 0.18) {
                ForEach(0 ..< 3) { index in
                    RoundedRectangle(cornerRadius: unit * 0.1, style: .continuous)
                        .fill(index == 1 ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.14))
                        .frame(width: unit * 0.75, height: unit * 0.9)
                }
            }
            .padding(unit * 0.22)
            .background(
                RoundedRectangle(cornerRadius: unit * 0.25, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: unit * 0.25, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.75)
                    )
            )
            Image(systemName: "cursorarrow.click")
                .font(.system(size: unit * 0.6, weight: .regular))
                .foregroundStyle(.primary)
                .offset(x: -unit * 0.9, y: unit * 0.45)
        }
    }
}

/// "Hidden apps" summary: up to three overlapping app icons, a count and a Manage button.
struct HiddenAppsSummary: View {
    let identifiers: [String]
    let onManage: () -> Void

    var body: some View {
        LabeledContent {
            HStack(spacing: 10) {
                if !identifiers.isEmpty {
                    HStack(spacing: -6) {
                        ForEach(Array(identifiers.prefix(3)), id: \.self) { identifier in
                            Image(nsImage: Self.icon(for: identifier))
                                .resizable()
                                .frame(width: 18, height: 18)
                        }
                    }
                }
                Text(summary)
                    .foregroundStyle(.secondary)
                Button(String(localized: "Manage…", comment: "Opens the list of apps hidden from the switcher")) {
                    onManage()
                }
                .buttonStyle(.settings)
            }
        } label: {
            Text("Hidden apps", comment: "Settings row for apps hidden from the switcher")
        }
    }

    private var summary: String {
        identifiers.isEmpty
            ? String(localized: "None", comment: "No apps hidden from the switcher")
            : String(localized: "\(identifiers.count) hidden", comment: "Number of apps hidden from the switcher")
    }

    private static func icon(for identifier: String) -> NSImage {
        let workspace = NSWorkspace.shared
        if let url = workspace.urlForApplication(withBundleIdentifier: identifier) {
            return workspace.icon(forFile: url.path)
        }
        if let app = workspace.runningApplications.first(where: { $0.localizedName?.caseInsensitiveCompare(identifier) == .orderedSame }),
           let icon = app.icon
        {
            return icon
        }
        return workspace.icon(for: .application)
    }
}
