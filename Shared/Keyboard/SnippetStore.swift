import Foundation

/// Snippets that can be entered from the keyboard
struct Snippet: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    /// The category's name. nil: in no category (also snippets saved before categories existed)
    var category: String? = nil

    static let maxCategoryLength = 100

    /// A category name as it is saved: one line, without spaces around it. nil if nothing is left
    static func categoryName(_ name: String) -> String? {
        let line = name.split(whereSeparator: \.isNewline).joined(separator: " ")
        let trimmed = String(line.trimmingCharacters(in: .whitespaces).prefix(maxCategoryLength))
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// The snippets of one category, or those in no category
struct SnippetGroup: Equatable, Identifiable {
    var category: String?
    var snippets: [Snippet]

    /// A category exists as long as it has a snippet, so its name identifies it
    var id: String { category.map { "category:\($0)" } ?? "none" }
}

extension [Snippet] {
    /// The categories, in the order of their first snippets, then the snippets in no category.
    /// The keyboard's list and the app's screen both show them in this order
    var groups: [SnippetGroup] {
        var categories: [SnippetGroup] = []
        var others: [Snippet] = []
        for snippet in self {
            if snippet.category == nil {
                others.append(snippet)
            } else if let index = categories.firstIndex(where: { $0.category == snippet.category }) {
                categories[index].snippets.append(snippet)
            } else {
                categories.append(SnippetGroup(category: snippet.category, snippets: [snippet]))
            }
        }
        return others.isEmpty ? categories : categories + [SnippetGroup(category: nil, snippets: others)]
    }

    var categories: [String] { groups.compactMap(\.category) }

    init(groups: [SnippetGroup]) {
        self = groups.flatMap(\.snippets)
    }

    /// Save an edited or a new snippet. It keeps its place unless its category changed; then it goes to the end of the category
    mutating func put(_ snippet: Snippet) {
        if let index = firstIndex(where: { $0.id == snippet.id }) {
            if self[index].category == snippet.category {
                self[index] = snippet
                return
            }
            remove(at: index)
        }
        append(snippet)
        self = [Snippet](groups: groups)
    }

    /// Renaming to the name of another category puts the two together
    mutating func renameCategory(_ category: String, to name: String) {
        self = [Snippet](groups: map { snippet in
            var snippet = snippet
            if snippet.category == category {
                snippet.category = name
            }
            return snippet
        }.groups)
    }

    /// Exchange a category with the one before it (offset -1) or after it (offset 1)
    mutating func moveCategory(_ category: String, by offset: Int) {
        var groups = groups
        guard let index = groups.firstIndex(where: { $0.category == category }),
              groups.indices.contains(index + offset), groups[index + offset].category != nil
        else { return }
        groups.swapAt(index, index + offset)
        self = [Snippet](groups: groups)
    }
}

/// Where snippets are saved (edited in the app and read by the keyboard extension; App Group UserDefaults)
enum SnippetStore {
    private static let storage = KanariaStorage(prefix: "keyboard")
    private static let key = "snippets"

    static func load() -> [Snippet] { storage.decode([Snippet].self, key) ?? [] }
    static func save(_ snippets: [Snippet]) { storage.encode(snippets, key) }
}
