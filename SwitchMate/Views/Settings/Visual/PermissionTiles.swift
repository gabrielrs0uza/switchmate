import SwiftUI

/// A permission status tile: what it unlocks, whether it's on, and a shortcut to grant it.
struct PermissionTile: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let systemImage: String
    let color: Color
    let isGranted: Bool
    let grant: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                SettingsSquircleIcon(systemName: systemImage, color: color, size: 28)
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 5) {
                    Circle()
                        .fill(isGranted ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(isGranted ? "On" : "Off")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isGranted ? Color.green : Color.orange)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill((isGranted ? Color.green : Color.orange).opacity(0.12)))
            }

            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                if isGranted {
                    Label("Granted", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Grant Access", action: grant)
                        .buttonStyle(.settings)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SettingsCardBackground())
        .accessibilityElement(children: .contain)
    }
}
