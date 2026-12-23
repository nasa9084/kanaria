/// Look up emoji by name (the part inside :thinking_face:)
enum EmojiNames {
    struct Entry {
        let name: String
        let emoji: String
    }

    /// Load the table on first use
    private static let entries: [Entry] = EmojiNameData.table.split(separator: "\n").compactMap { line in
        let parts = line.split(separator: " ")
        return parts.count == 2 ? Entry(name: String(parts[0]), emoji: String(parts[1])) : nil
    }

    private static let byName = Dictionary(entries.map { ($0.name, $0.emoji) }) { first, _ in first }

    /// Emoji whose name matches exactly
    static func emoji(named name: String) -> String? {
        byName[name]
    }

    /// Names starting with query come first, then those containing it elsewhere. In both, the user's own names (aliases)
    /// come before the ones in the table. Each emoji appears only once
    static func search(_ query: String, aliases: [EmojiAlias] = [], limit: Int) -> [Entry] {
        let own = matches(query, in: aliases.map { Entry(name: $0.name, emoji: $0.emoji) })
        let table = matches(query, in: entries)
        var seen = Set<String>()
        return (own.prefix + table.prefix + own.other + table.other)
            .filter { seen.insert($0.emoji).inserted }
            .prefix(limit)
            .map { $0 }
    }

    private static func matches(_ query: String, in entries: [Entry]) -> (prefix: [Entry], other: [Entry]) {
        var prefixMatches: [Entry] = []
        var otherMatches: [Entry] = []
        for entry in entries where entry.name.contains(query) {
            if entry.name.hasPrefix(query) {
                prefixMatches.append(entry)
            } else {
                otherMatches.append(entry)
            }
        }
        // The shorter the name, the closer it is to what was typed
        prefixMatches.sort { $0.name.count < $1.name.count }
        return (prefixMatches, otherMatches)
    }
}
