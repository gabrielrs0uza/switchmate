import SwiftUI

/// The collapsible "Advanced" group at the bottom of a pane. Collapsed by default; it opens by
/// itself when a search result lands on one of its rows.
///
/// The expanded state is view state only. It must never go to `@AppStorage`, because the
/// settings backup exports the whole preferences domain.
struct SettingsAdvancedGroup<Content: View>: View {
    let tab: SettingsTab
    @ViewBuilder let content: Content

    @Environment(\.settingsScrollTarget) private var scrollTarget
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false

    init(tab: SettingsTab, @ViewBuilder content: () -> Content) {
        self.tab = tab
        self.content = content()
    }

    /// Catalog ids filed inside this tab's Advanced group.
    static func containedTargets(for tab: SettingsTab) -> Set<String> {
        Set(SettingsSearchCatalog.items.filter { $0.isAdvanced && $0.tab == tab.rawValue }.map(\.id))
    }

    private var targets: Set<String> {
        Self.containedTargets(for: tab)
    }

    var body: some View {
        Group {
            Section {
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: 14)
                        Text("Advanced", comment: "Collapsible group of less common settings")
                            .font(.headline)
                        Spacer()
                        Text("\(targets.count) settings", comment: "Number of settings tucked into an Advanced group")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Advanced", comment: "Collapsible group of less common settings"))
                .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
            }

            if isExpanded {
                content
            }
        }
        .onAppear { expandIfNeeded(for: scrollTarget) }
        .onChange(of: scrollTarget) { expandIfNeeded(for: $0) }
    }

    private func expandIfNeeded(for target: String?) {
        guard let target, targets.contains(target), !isExpanded else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isExpanded = true
        }
    }
}
