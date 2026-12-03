import SwiftUI

struct FirstTimeIntroTabView: View {
    var nextTab: () -> Void

    var body: some View {
        HStack(spacing: 32) {
            FirstTimeViewAppIcon()

            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Welcome to SwitchMate!")
                        .font(.system(size: 28, weight: .bold, design: .default))

                    Text("A window switcher with live previews, haptic feedback and trackpad gestures.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button("Get Started", action: nextTab)
                    .buttonStyle(AccentButtonStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
