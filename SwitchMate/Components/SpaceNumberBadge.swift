import SwiftUI

struct SpaceNumberBadge: View {
    let badge: SpaceBadge
    let font: Font
    let backgroundAppearance: BackgroundAppearance

    init(badge: SpaceBadge, font: Font, backgroundAppearance: BackgroundAppearance) {
        self.badge = badge
        self.font = font
        self.backgroundAppearance = backgroundAppearance
    }

    init(number: Int, isCurrent: Bool = false, font: Font, backgroundAppearance: BackgroundAppearance) {
        self.init(badge: .desktop(number, isCurrent: isCurrent), font: font, backgroundAppearance: backgroundAppearance)
    }

    private var accessibilityText: String {
        switch badge {
        case let .desktop(number, _):
            String(localized: "Desktop \(number)", comment: "Accessibility label and tooltip for the badge showing which Desktop a window is on")
        case .fullscreen:
            String(localized: "Full Screen", comment: "Accessibility label and tooltip for the badge showing a window is in a Full Screen Space")
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if badge.isCurrentSpace {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 5, height: 5)
            }

            switch badge {
            case let .desktop(number, isCurrent):
                Image(systemName: "rectangle.on.rectangle")
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
                Text(number, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(isCurrent ? .secondary : .primary)

            case let .fullscreen(isCurrent):
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .imageScale(.small)
                    .foregroundStyle(isCurrent ? .secondary : .primary)
            }
        }
        .font(font)
        .fixedSize()
        .materialPill(backgroundAppearance: backgroundAppearance)
        .help(accessibilityText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}
