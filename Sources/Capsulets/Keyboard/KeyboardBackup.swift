import Conversion
import Foundation

/// Turn the keyboard's snippets and settings into a single JSON file (used when carrying over to another app).
///
/// Since version 2, it also includes the user dictionary (registered words). Version 1 files (without words) can still be imported.
///
/// What it does not include:
/// - Conversion learning (frequently chosen conversions). It lives where only the keyboard extension can read, and the app cannot read it.
///   Its contents are a record of the words typed, so it is not exported as a file
/// - The flick / QWERTY switch and recently used emoji. These also exist only inside the keyboard extension
struct KeyboardBackup: Codable, Equatable {
    /// The settings by the key they are saved under (KeyboardSettings.all). Only those that were changed, and a few that are
    /// always there. One that is missing (in a file from an older version, too) leaves the current setting as it is
    struct Settings: Codable, Equatable {
        /// The delete key's line-delete distance in files from before 1.1. Newer files keep it in flickDistanceOverrides
        static let legacyDeleteDistanceKey = "deleteFlickDistance"

        var values: [String: SettingValue]

        init(values: [String: SettingValue]) {
            self.values = values
        }

        init(from decoder: Decoder) throws {
            values = try decoder.singleValueContainer().decode([String: SettingValue].self)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(values)
        }

        /// What is set now
        static func current() -> Settings {
            Settings(values: Dictionary(uniqueKeysWithValues: KeyboardSettings.all.compactMap { setting in
                setting.fileValue.map { (setting.key, $0) }
            }))
        }

        /// Only the settings this app has, with values it allows
        var sanitized: Settings {
            var result = Settings(values: [:])
            for setting in KeyboardSettings.all {
                result.values[setting.key] = values[setting.key].flatMap(setting.sanitized)
            }
            if let distance = legacyDeleteDistance {
                result.values[Self.legacyDeleteDistanceKey] = .number(distance)
            }
            return result
        }

        func apply() {
            for setting in KeyboardSettings.all {
                if let value = values[setting.key] { setting.apply(value) }
            }
            // A newer file's own value for the delete key wins
            let overrides = values[KeyboardSettings.$flickDistanceOverrides.key]?.decoded([String: Double].self)
            if let distance = legacyDeleteDistance, overrides?[FlickSensitivity.deleteKeyID] == nil {
                KeyboardSettings.deleteFlickDistance = distance
            }
        }

        private var legacyDeleteDistance: Double? {
            values[Self.legacyDeleteDistanceKey]?.number.flatMap {
                FlickSensitivity.isValid($0, for: FlickSensitivity.deleteKeyID) ? $0 : nil
            }
        }
    }

    /// A marker so that it is not mistaken for another data file
    var kind = "keyboard"
    var version = KeyboardBackup.currentVersion
    var exportedAt: Double
    var snippets: [String]
    var settings: Settings
    /// Registered words (not in version 1 files)
    var userDictionary: [Word]? = nil
    /// The user's own names for emoji, only when any (older files do not have it)
    var emojiAliases: [Alias]? = nil
    /// The categories of the snippets, by the snippet's text, only when any (older files do not have it)
    var snippetCategories: [String: String]? = nil

    /// The shape of an emoji alias put in the file (no ID; one is assigned again on import)
    struct Alias: Codable, Equatable {
        var name: String
        var emoji: String
    }

    /// The shape of a word put in the file (no ID; one is assigned again on import)
    struct Word: Codable, Equatable {
        var word: String
        var reading: String
        /// PartOfSpeech, only when not a noun (older files do not have it)
        var partOfSpeech: String? = nil

        init(word: String, reading: String, partOfSpeech: String? = nil) {
            self.word = word
            self.reading = reading
            self.partOfSpeech = partOfSpeech
        }

        init(_ entry: UserDictionaryEntry) {
            self.init(
                word: entry.word, reading: entry.reading,
                partOfSpeech: entry.partOfSpeech == .noun ? nil : entry.partOfSpeech.rawValue
            )
        }

        var entry: UserDictionaryEntry {
            UserDictionaryEntry(
                word: word, reading: reading, partOfSpeech: partOfSpeech.flatMap(PartOfSpeech.init(rawValue:)) ?? .noun
            )
        }
    }

    static let currentVersion = 2
    /// Maximum size of a file to import
    static let maxFileSize = 5 * 1024 * 1024
    static let maxSnippets = 1000
    /// Maximum number of characters per snippet
    static let maxSnippetLength = 10000

    /// The current snippets and settings
    static func current(date: Date = Date()) -> KeyboardBackup {
        let aliases = EmojiAliasStore.load()
        let snippets = SnippetStore.load()
        let categories = Dictionary(
            snippets.compactMap { snippet in snippet.category.map { (snippet.text, $0) } }, uniquingKeysWith: { first, _ in first }
        )
        return KeyboardBackup(
            exportedAt: date.timeIntervalSince1970,
            snippets: snippets.map(\.text),
            settings: .current(),
            userDictionary: UserDictionaryStore.load().map(Word.init),
            emojiAliases: aliases.isEmpty ? nil : aliases.map { Alias(name: $0.name, emoji: $0.emoji) },
            snippetCategories: categories.isEmpty ? nil : categories
        )
    }

    func fileData() throws -> Data {
        try BackupFile.encoder().encode(self)
    }

    /// Validate the imported file and turn it into a form that is safe to save.
    /// Setting values that are not among the choices are not imported (the current setting is kept)
    static func decode(_ data: Data) throws -> KeyboardBackup {
        let notBackup = BackupFile.ReadError.notBackup("キーボード")
        guard var backup = try? JSONDecoder().decode(KeyboardBackup.self, from: data),
              backup.kind == "keyboard", backup.version >= 1
        else { throw notBackup }
        guard backup.version <= currentVersion else { throw BackupFile.ReadError.newerVersion }
        guard backup.snippets.count <= maxSnippets,
              backup.snippets.allSatisfy({ $0.count <= maxSnippetLength })
        else { throw notBackup }
        // Reject a file with too many words. Words that violate the rules and duplicates are not imported
        if let words = backup.userDictionary {
            guard words.count <= UserDictionary.maxEntries else { throw notBackup }
            backup.userDictionary = UserDictionary.sanitized(words.map(\.entry)).map(Word.init)
        }
        // The same for the emoji aliases (they are validated when merged)
        guard (backup.emojiAliases ?? []).count <= EmojiAliases.maxCount else { throw notBackup }
        backup.version = currentVersion
        backup.snippets = backup.snippets.filter { !$0.isEmpty }
        let categories = (backup.snippetCategories ?? [:]).compactMapValues(Snippet.categoryName)
        backup.snippetCategories = categories.isEmpty ? nil : categories
        backup.settings = backup.settings.sanitized
        return backup
    }

    /// The number of snippets not yet present (those with the same text)
    func newSnippetCount(existing: [Snippet]) -> Int {
        mergedSnippets(into: existing).count - existing.count
    }

    /// The current snippets followed by only the snippets not yet present (existing snippets are not deleted)
    func mergedSnippets(into existing: [Snippet]) -> [Snippet] {
        var texts = Set(existing.map(\.text))
        var result = existing
        for text in snippets where texts.insert(text).inserted {
            result.append(Snippet(text: text, category: snippetCategories?[text]))
        }
        return result
    }

    private var dictionaryEntries: [UserDictionaryEntry] {
        (userDictionary ?? []).map(\.entry)
    }

    /// The number of words not yet present (words with the same written form and reading are considered present). Those beyond the limit are not counted
    func newWordCount(existing: [UserDictionaryEntry]) -> Int {
        UserDictionary.merged(dictionaryEntries, into: existing).added
    }

    private var aliasEntries: [EmojiAlias] {
        (emojiAliases ?? []).map { EmojiAlias(name: $0.name, emoji: $0.emoji) }
    }

    /// The number of emoji aliases not yet present (the same name for the same emoji). Those beyond the limit are not counted
    func newEmojiAliasCount(existing: [EmojiAlias]) -> Int {
        EmojiAliases.merged(aliasEntries, into: existing).added
    }

    /// Add the snippets, words and emoji aliases and replace the settings (existing ones are not deleted)
    func apply() {
        SnippetStore.save(mergedSnippets(into: SnippetStore.load()))
        if userDictionary != nil {
            UserDictionaryStore.save(UserDictionary.merged(dictionaryEntries, into: UserDictionaryStore.load()).entries)
        }
        if emojiAliases != nil {
            EmojiAliasStore.save(EmojiAliases.merged(aliasEntries, into: EmojiAliasStore.load()).aliases)
        }
        settings.apply()
    }
}
