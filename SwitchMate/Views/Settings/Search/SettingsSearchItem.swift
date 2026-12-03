import Foundation

struct SettingsSearchItem: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String
    let keywords: [String]
    let tab: String
    let section: String
    let icon: String
    /// The row lives inside its pane's collapsible Advanced group.
    let isAdvanced: Bool

    let searchTitle: String
    let searchDescription: String
    let searchKeywords: [String]

    init(
        id: String,
        title: String,
        description: String = "",
        keywords: [String] = [],
        tab: String,
        section: String = "",
        icon: String = "gearshape",
        isAdvanced: Bool = false
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.keywords = keywords
        self.tab = tab
        self.section = section
        self.icon = icon
        self.isAdvanced = isAdvanced
        searchTitle = title.lowercased()
        searchDescription = description.lowercased()
        searchKeywords = keywords.map { $0.lowercased() }
    }
}

struct SettingsSearchResult: Identifiable {
    let item: SettingsSearchItem
    let score: Int
    var id: String { item.id }
}
