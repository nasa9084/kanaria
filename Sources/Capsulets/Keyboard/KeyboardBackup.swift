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
    struct Settings: Codable, Equatable {
        var accentColor: String?
        var wideAlignment: String?
        /// The delete key's line-delete distance in files from before 1.1. Newer files keep it in flickDistanceOverrides ("delete")
        var deleteFlickDistance: Double?
        /// The QWERTY keyboard's position, only when chosen on its own (older files do not have it)
        var qwertyWideAlignment: String? = nil
        /// The position on the outer screen of the iPhone Duo, only when not the full width (older files do not have it)
        var outerAlignment: String? = nil
        /// The QWERTY keyboard's position there, only when chosen on its own (older files do not have it)
        var qwertyOuterAlignment: String? = nil
        /// The width when narrowed there, only when changed (older files do not have it)
        var outerWidth: Double? = nil
        /// The QWERTY keyboard's width there, only when chosen on its own (older files do not have it)
        var qwertyOuterWidth: Double? = nil
        /// The width when narrowed on wide screens, only when changed (older files do not have it)
        var wideWidth: Double? = nil
        /// The QWERTY keyboard's width there, only when chosen on its own (older files do not have it)
        var qwertyWideWidth: Double? = nil
        /// The space between the two sides there, only when changed (older files do not have it)
        var sideGap: Double? = nil
        /// The QWERTY keyboard's space, only when chosen on its own (older files do not have it)
        var qwertySideGap: Double? = nil
        /// The row of digits above the QWERTY letters (older files do not have it)
        var qwertyNumberRow: Bool? = nil
        /// That row only on wide screens (older files do not have it)
        var qwertyNumberRowWideOnly: Bool? = nil
        /// The height of the keys in percent, only when not standard (older files do not have it)
        var keyHeightPercent: Double? = nil
        /// The layouts in use, only when not both (older files do not have it)
        var layouts: String? = nil
        /// What becomes of the candidates chosen, only when they are not learned as usual (older files do not have it)
        var learningMode: String? = nil
        /// What the key that stops learning goes to, only when changed (older files do not have it)
        var pausedLearningMode: String? = nil
        /// Digits by flicking down the QWERTY top row (older files do not have it)
        var qwertyFlickDigits: Bool? = nil
        /// Uppercase by flicking QWERTY letters up (older files do not have it)
        var qwertyFlickUppercase: Bool? = nil
        /// The flick sensitivity of all character keys (older files do not have it)
        var flickDistance: Double? = nil
        /// Per-key flick sensitivity, by key ID (older files do not have it)
        var flickDistanceOverrides: [String: Double]? = nil
        /// The time (ms) within which letting go counts as a tap (QuickTap; older files do not have it)
        var quickTapTime: Double? = nil
        /// Half-width katakana candidates, only when turned off (older files do not have it)
        var halfWidthKatakana: Bool? = nil
        /// Moving to the next keyboard in fields for one-time codes (older files do not have it)
        var leavesOneTimeCodeFields: Bool? = nil
        /// How the keys look, only when not standard (older files do not have it)
        var keyStyle: String? = nil
        /// The font of the keys, only when not standard, and false when it is not for the candidates (older files do not have them)
        var keyFont: String? = nil
        var keyFontOnCandidates: Bool? = nil
        /// The changed keys of the QWERTY numbers/symbols pages (SymbolLayout.changes), only when any (older files do not have it)
        var symbolLayout: [String: [String]]? = nil
        /// The changed symbols of the flick keyboard and the QWERTY letter keys (FlickSymbols.changes), only when any (older files do not have it)
        var flickSymbols: [String: String]? = nil
        /// Showing the flick symbols on the keys (older files do not have it)
        var flickSymbolHints: Bool? = nil
        /// The keyboards with moved function keys (FunctionKeyLayout.changes), only when any (older files do not have it)
        var functionKeyLayout: [String: [String]]? = nil
        /// The chosen theme (KeyboardSettings.themeID), only when not the standard colors (older files do not have it)
        var themeID: String? = nil
        /// The user's own themes, without their photos (older files do not have it)
        var customThemes: [KeyboardTheme]? = nil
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
            settings: Settings(
                accentColor: KeyboardSettings.accentColor,
                wideAlignment: KeyboardSettings.wideAlignment.rawValue,
                deleteFlickDistance: nil,
                qwertyWideAlignment: KeyboardSettings.qwertyWideAlignmentIfSet?.rawValue,
                outerAlignment: KeyboardSettings.outerAlignment == .stretch ? nil : KeyboardSettings.outerAlignment.rawValue,
                qwertyOuterAlignment: KeyboardSettings.qwertyOuterAlignmentIfSet?.rawValue,
                outerWidth: KeyboardSettings.outerWidth == KeyboardSettings.defaultOuterWidth ? nil : KeyboardSettings.outerWidth,
                qwertyOuterWidth: KeyboardSettings.qwertyOuterWidthIfSet,
                wideWidth: KeyboardSettings.wideWidth == KeyboardSettings.defaultWideWidth ? nil : KeyboardSettings.wideWidth,
                qwertyWideWidth: KeyboardSettings.qwertyWideWidthIfSet,
                sideGap: KeyboardSettings.sideGap == KeyboardSettings.defaultSideGap ? nil : KeyboardSettings.sideGap,
                qwertySideGap: KeyboardSettings.qwertySideGapIfSet,
                qwertyNumberRow: KeyboardSettings.qwertyNumberRow ? true : nil,
                qwertyNumberRowWideOnly: KeyboardSettings.qwertyNumberRowWideOnly ? true : nil,
                keyHeightPercent: KeyboardSettings.keyHeightPercent == KeyboardSettings.defaultKeyHeightPercent
                    ? nil : KeyboardSettings.keyHeightPercent,
                layouts: KeyboardSettings.layouts == .both ? nil : KeyboardSettings.layouts.rawValue,
                learningMode: KeyboardSettings.learningMode == .learn ? nil : KeyboardSettings.learningMode.rawValue,
                pausedLearningMode: KeyboardSettings.pausedLearningMode == .keep ? nil : KeyboardSettings.pausedLearningMode.rawValue,
                qwertyFlickDigits: KeyboardSettings.qwertyFlickDigits ? true : nil,
                qwertyFlickUppercase: KeyboardSettings.qwertyFlickUppercase ? true : nil,
                // Only when changed, like the QWERTY digits (a file from before these settings reads the same)
                flickDistance: KeyboardSettings.flickDistance == FlickSensitivity.defaultDistance ? nil : KeyboardSettings.flickDistance,
                flickDistanceOverrides: KeyboardSettings.flickDistanceOverrides.isEmpty ? nil : KeyboardSettings.flickDistanceOverrides,
                quickTapTime: KeyboardSettings.quickTapTime == QuickTap.defaultTime ? nil : KeyboardSettings.quickTapTime,
                halfWidthKatakana: KeyboardSettings.halfWidthKatakana ? nil : false,
                leavesOneTimeCodeFields: KeyboardSettings.leavesOneTimeCodeFields ? true : nil,
                keyStyle: KeyboardSettings.keyStyle == .standard ? nil : KeyboardSettings.keyStyle.rawValue,
                keyFont: KeyboardSettings.chosenKeyFont == .standard ? nil : KeyboardSettings.chosenKeyFont.id,
                keyFontOnCandidates: KeyboardSettings.keyFontOnCandidates ? nil : false,
                symbolLayout: KeyboardSettings.symbolLayout.changes.isEmpty ? nil : KeyboardSettings.symbolLayout.changes,
                flickSymbols: KeyboardSettings.flickSymbols.changes.isEmpty ? nil : KeyboardSettings.flickSymbols.changes,
                flickSymbolHints: KeyboardSettings.flickSymbolHints ? true : nil,
                functionKeyLayout: KeyboardSettings.functionKeyLayout.changes.isEmpty ? nil : KeyboardSettings.functionKeyLayout.changes,
                themeID: KeyboardSettings.themeID,
                customThemes: KeyboardSettings.customThemes.isEmpty ? nil : KeyboardSettings.customThemes.map { theme in
                    var theme = theme
                    theme.photo = nil
                    return theme
                }
            ),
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
        if let color = backup.settings.accentColor,
           !KeyboardSettings.accentColorChoices.contains(where: { $0.hex == color }) {
            backup.settings.accentColor = nil
        }
        if let alignment = backup.settings.wideAlignment, KeyboardSettings.WideAlignment(rawValue: alignment) == nil {
            backup.settings.wideAlignment = nil
        }
        if let alignment = backup.settings.qwertyWideAlignment, KeyboardSettings.WideAlignment(rawValue: alignment) == nil {
            backup.settings.qwertyWideAlignment = nil
        }
        backup.settings.outerAlignment = KeyboardSettings.outerAlignment(from: backup.settings.outerAlignment)?.rawValue
        backup.settings.qwertyOuterAlignment = KeyboardSettings.outerAlignment(from: backup.settings.qwertyOuterAlignment)?.rawValue
        backup.settings.outerWidth = KeyboardSettings.outerWidth(from: backup.settings.outerWidth)
        backup.settings.qwertyOuterWidth = KeyboardSettings.outerWidth(from: backup.settings.qwertyOuterWidth)
        backup.settings.wideWidth = KeyboardSettings.wideWidth(from: backup.settings.wideWidth)
        backup.settings.qwertyWideWidth = KeyboardSettings.wideWidth(from: backup.settings.qwertyWideWidth)
        backup.settings.sideGap = KeyboardSettings.sideGap(from: backup.settings.sideGap)
        backup.settings.qwertySideGap = KeyboardSettings.sideGap(from: backup.settings.qwertySideGap)
        backup.settings.keyHeightPercent = KeyboardSettings.keyHeightPercent(from: backup.settings.keyHeightPercent)
        backup.settings.layouts = backup.settings.layouts.flatMap(KeyboardSettings.Layouts.init(rawValue:))?.rawValue
        backup.settings.learningMode = backup.settings.learningMode.flatMap(KeyboardSettings.LearningMode.init(rawValue:))?.rawValue
        backup.settings.pausedLearningMode = KeyboardSettings.pausedLearningMode(from: backup.settings.pausedLearningMode)?.rawValue
        if let style = backup.settings.keyStyle, KeyboardSettings.KeyStyle(rawValue: style) == nil {
            backup.settings.keyStyle = nil
        }
        backup.settings.keyFont = backup.settings.keyFont.flatMap(KeyFont.init(id:))?.id
        if let distance = backup.settings.deleteFlickDistance,
           !FlickSensitivity.isValid(distance, for: FlickSensitivity.deleteKeyID) {
            backup.settings.deleteFlickDistance = nil
        }
        if let distance = backup.settings.flickDistance, !FlickSensitivity.isValid(distance) {
            backup.settings.flickDistance = nil
        }
        if let time = backup.settings.quickTapTime, !QuickTap.isValid(time) {
            backup.settings.quickTapTime = nil
        }
        // Keep only keys that exist and symbols that can be put on a key
        let symbolChanges = SymbolLayout(changes: backup.settings.symbolLayout ?? [:]).changes
        backup.settings.symbolLayout = symbolChanges.isEmpty ? nil : symbolChanges
        let flickChanges = FlickSymbols(changes: backup.settings.flickSymbols ?? [:]).changes
        backup.settings.flickSymbols = flickChanges.isEmpty ? nil : flickChanges
        // Keep only arrangements that have every key exactly once
        let functionKeyChanges = FunctionKeyLayout(changes: backup.settings.functionKeyLayout ?? [:]).changes
        backup.settings.functionKeyLayout = functionKeyChanges.isEmpty ? nil : functionKeyChanges
        // Keep only themes whose every value can be used. A photo is never taken from a file
        backup.settings.customThemes = backup.settings.customThemes?.prefix(KeyboardTheme.maxCustomThemes).compactMap { theme in
            var theme = theme.sanitized
            theme?.photo = nil
            return theme
        }
        // Keep only keys that exist and values within the range
        backup.settings.flickDistanceOverrides = backup.settings.flickDistanceOverrides?.filter {
            FlickSensitivity.allKeyIDs.contains($0.key) && FlickSensitivity.isValid($0.value, for: $0.key)
        }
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
        if let color = settings.accentColor {
            KeyboardSettings.accentColor = color
        }
        if let alignment = settings.wideAlignment.flatMap(KeyboardSettings.WideAlignment.init(rawValue:)) {
            KeyboardSettings.wideAlignment = alignment
        }
        if let alignment = settings.qwertyWideAlignment.flatMap(KeyboardSettings.WideAlignment.init(rawValue:)) {
            KeyboardSettings.qwertyWideAlignment = alignment
        }
        if let alignment = KeyboardSettings.outerAlignment(from: settings.outerAlignment) {
            KeyboardSettings.outerAlignment = alignment
        }
        if let alignment = KeyboardSettings.outerAlignment(from: settings.qwertyOuterAlignment) {
            KeyboardSettings.qwertyOuterAlignment = alignment
        }
        if let width = settings.outerWidth {
            KeyboardSettings.outerWidth = width
        }
        if let width = settings.qwertyOuterWidth {
            KeyboardSettings.qwertyOuterWidth = width
        }
        if let width = settings.wideWidth {
            KeyboardSettings.wideWidth = width
        }
        if let width = settings.qwertyWideWidth {
            KeyboardSettings.qwertyWideWidth = width
        }
        if let gap = settings.sideGap {
            KeyboardSettings.sideGap = gap
        }
        if let gap = settings.qwertySideGap {
            KeyboardSettings.qwertySideGap = gap
        }
        if let distance = settings.flickDistance {
            KeyboardSettings.flickDistance = distance
        }
        if let overrides = settings.flickDistanceOverrides {
            KeyboardSettings.flickDistanceOverrides = overrides
        }
        if let time = settings.quickTapTime {
            KeyboardSettings.quickTapTime = time
        }
        // A file from before 1.1 has the delete key's distance on its own
        if let distance = settings.deleteFlickDistance, settings.flickDistanceOverrides?[FlickSensitivity.deleteKeyID] == nil {
            KeyboardSettings.deleteFlickDistance = distance
        }
        if let numberRow = settings.qwertyNumberRow {
            KeyboardSettings.qwertyNumberRow = numberRow
        }
        if let wideOnly = settings.qwertyNumberRowWideOnly {
            KeyboardSettings.qwertyNumberRowWideOnly = wideOnly
        }
        if let height = settings.keyHeightPercent {
            KeyboardSettings.keyHeightPercent = height
        }
        if let layouts = settings.layouts.flatMap(KeyboardSettings.Layouts.init(rawValue:)) {
            KeyboardSettings.layouts = layouts
        }
        if let mode = settings.learningMode.flatMap(KeyboardSettings.LearningMode.init(rawValue:)) {
            KeyboardSettings.learningMode = mode
        }
        if let mode = KeyboardSettings.pausedLearningMode(from: settings.pausedLearningMode) {
            KeyboardSettings.pausedLearningMode = mode
        }
        if let digits = settings.qwertyFlickDigits {
            KeyboardSettings.qwertyFlickDigits = digits
        }
        if let uppercase = settings.qwertyFlickUppercase {
            KeyboardSettings.qwertyFlickUppercase = uppercase
        }
        if let halfWidth = settings.halfWidthKatakana {
            KeyboardSettings.halfWidthKatakana = halfWidth
        }
        if let leaves = settings.leavesOneTimeCodeFields {
            KeyboardSettings.leavesOneTimeCodeFields = leaves
        }
        if let style = settings.keyStyle.flatMap(KeyboardSettings.KeyStyle.init(rawValue:)) {
            KeyboardSettings.keyStyle = style
        }
        if let font = settings.keyFont.flatMap(KeyFont.init(id:)) {
            KeyboardSettings.chosenKeyFont = font
        }
        if let onCandidates = settings.keyFontOnCandidates {
            KeyboardSettings.keyFontOnCandidates = onCandidates
        }
        if let changes = settings.symbolLayout {
            KeyboardSettings.symbolLayout = SymbolLayout(changes: changes)
        }
        if let changes = settings.flickSymbols {
            KeyboardSettings.flickSymbols = FlickSymbols(changes: changes)
        }
        if let hints = settings.flickSymbolHints {
            KeyboardSettings.flickSymbolHints = hints
        }
        if let changes = settings.functionKeyLayout {
            KeyboardSettings.functionKeyLayout = FunctionKeyLayout(changes: changes)
        }
        if let themes = settings.customThemes {
            // The ones already here stay as they are (they may have a photo)
            var merged = KeyboardSettings.customThemes
            for theme in themes where !(KeyboardTheme.presets + merged).contains(where: { $0.id == theme.id }) {
                merged.append(theme)
            }
            KeyboardSettings.customThemes = Array(merged.prefix(KeyboardTheme.maxCustomThemes))
        }
        if let id = settings.themeID, (KeyboardTheme.presets + KeyboardSettings.customThemes).contains(where: { $0.id == id }) {
            KeyboardSettings.themeID = id
        }
    }
}
