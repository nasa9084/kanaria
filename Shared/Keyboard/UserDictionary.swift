import Foundation

/// One word of the user dictionary (registered in the app and shown by the keyboard extension as a conversion candidate)
struct UserDictionaryEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    /// The text that appears on conversion (the written form)
    var word: String
    /// The reading (hiragana)
    var reading: String
    var partOfSpeech = PartOfSpeech.noun

    /// Whether it is the same word (both written form and reading are the same)
    func isSameWord(as other: UserDictionaryEntry) -> Bool {
        word == other.word && reading == other.reading
    }

    init(id: UUID = UUID(), word: String, reading: String, partOfSpeech: PartOfSpeech = .noun) {
        self.id = id
        self.word = word
        self.reading = reading
        self.partOfSpeech = partOfSpeech
    }

    private enum CodingKeys: String, CodingKey {
        case id, word, reading, partOfSpeech
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        word = try container.decode(String.self, forKey: .word)
        reading = try container.decode(String.self, forKey: .reading)
        // Words saved before parts of speech existed do not have it. An unknown one (from a newer version) is read as a noun
        partOfSpeech = (try? container.decode(String.self, forKey: .partOfSpeech)).flatMap(PartOfSpeech.init(rawValue:)) ?? .noun
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(word, forKey: .word)
        try container.encode(reading, forKey: .reading)
        try container.encode(partOfSpeech.rawValue, forKey: .partOfSpeech)
    }
}

/// The rules of the user dictionary (how input is validated, and the saved format). Independent of both the screen and the keyboard, so it can be unit tested
enum UserDictionary {
    /// The number of words that can be registered
    static let maxEntries = 1000
    /// Maximum number of characters in a word
    static let maxWordLength = 50
    /// Maximum number of characters in a reading (long enough to type at once on this keyboard)
    static let maxReadingLength = 30
    static let currentVersion = 1

    enum ValidationError: LocalizedError, Equatable {
        case emptyWord
        case emptyReading
        case wordTooLong
        case readingTooLong
        case wordHasLineBreak
        case readingCharacters
        case notVerbForm
        case notAdjectiveForm
        case suppressesReading
        case duplicate
        case tooMany

        var errorDescription: String? {
            switch self {
            case .emptyWord: "単語を入れてください。"
            case .emptyReading: "よみを入れてください。"
            case .wordTooLong: "単語は\(UserDictionary.maxWordLength)文字までです。"
            case .readingTooLong: "よみは\(UserDictionary.maxReadingLength)文字までです。"
            case .wordHasLineBreak: "単語に改行やタブは入れられません。"
            case .readingCharacters: "よみは、ひらがな（と「ー」）で入れてください。カタカナはひらがなに直して登録します。"
            case .notVerbForm: "動詞は「ググる」「書く」のような言い切りの形で、単語とよみの終わりを同じひらがなにしてください。"
            case .notAdjectiveForm: "形容詞は「エモい」のように、単語もよみも「い」で終わる形で入れてください。"
            case .suppressesReading: "よみをひらがなやカタカナにしただけの語は、抑制できません。そのよみを入力できなくなるためです。"
            case .duplicate: "同じ単語とよみが、もう登録されています。"
            case .tooMany: "登録できるのは\(UserDictionary.maxEntries)語までです。"
            }
        }
    }

    // MARK: - Normalizing input

    /// Word: trim surrounding whitespace
    static func normalizedWord(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Reading: trim surrounding whitespace, convert half-width katakana to full-width, and katakana to hiragana
    static func normalizedReading(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Convert half-width katakana (ｶﾅ) to full-width. Half-width katakana with a voiced mark also combines into one character
        let fullWidth = trimmed.applyingTransform(.fullwidthToHalfwidth, reverse: true) ?? trimmed
        let scalars = fullWidth.unicodeScalars.map { scalar -> Unicode.Scalar in
            // Convert katakana (ァ〜ヶ) to hiragana (ぁ〜ゖ)
            if (0x30A1...0x30F6).contains(scalar.value), let hiragana = Unicode.Scalar(scalar.value - 0x60) {
                return hiragana
            }
            return scalar
        }
        return String(String.UnicodeScalarView(scalars))
    }

    /// Whether the characters can be used in a reading. While composing (in a convertible state) on this keyboard, only hiragana and "ー" can be typed.
    /// Letters, digits, and symbols do not become composing text and are entered as is, so even as a reading they could not appear as conversion candidates
    static func isReadingCharacter(_ scalar: Unicode.Scalar) -> Bool {
        (0x3041...0x3096).contains(scalar.value) || scalar == "ー"
    }

    // MARK: - Validating

    /// Validate the entered word and reading, and turn them into the form to register.
    /// existing: the current list. editingID: the ID of the word being edited (not treated as a duplicate of itself; nil when adding a new one)
    static func validate(
        word rawWord: String, reading rawReading: String, partOfSpeech: PartOfSpeech = .noun,
        existing: [UserDictionaryEntry], editingID: UUID? = nil
    ) -> Result<UserDictionaryEntry, ValidationError> {
        let word = normalizedWord(rawWord)
        let reading = normalizedReading(rawReading)
        if let error = check(word: word, reading: reading) {
            return .failure(error)
        }
        guard partOfSpeech.accepts(word: word, reading: reading) else {
            return .failure(partOfSpeech.isVerb ? .notVerbForm : partOfSpeech == .suppressed ? .suppressesReading : .notAdjectiveForm)
        }
        let others = existing.filter { $0.id != editingID }
        let entry = UserDictionaryEntry(id: editingID ?? UUID(), word: word, reading: reading, partOfSpeech: partOfSpeech)
        if others.contains(where: { $0.isSameWord(as: entry) }) {
            return .failure(.duplicate)
        }
        if editingID == nil, others.count >= maxEntries {
            return .failure(.tooMany)
        }
        return .success(entry)
    }

    /// Validate the word and reading after normalizing (does not check duplicates or count)
    static func check(word: String, reading: String) -> ValidationError? {
        if word.isEmpty { return .emptyWord }
        if reading.isEmpty { return .emptyReading }
        if word.count > maxWordLength { return .wordTooLong }
        if reading.count > maxReadingLength { return .readingTooLong }
        if word.contains(where: { $0.isNewline || $0 == "\t" }) { return .wordHasLineBreak }
        if !reading.unicodeScalars.allSatisfy(isReadingCharacter) { return .readingCharacters }
        return nil
    }

    // MARK: - Saved format

    /// The format to save. Include a version so that it can still be read after the format changes later
    private struct StoredFile: Codable {
        var version: Int
        var entries: [LossyEntry]
    }

    /// Read one word at a time. Even if some word cannot be read, the others can still be read
    private struct LossyEntry: Codable {
        var entry: UserDictionaryEntry?

        init(_ entry: UserDictionaryEntry) {
            self.entry = entry
        }

        init(from decoder: Decoder) throws {
            entry = try? UserDictionaryEntry(from: decoder)
        }

        func encode(to encoder: Encoder) throws {
            try entry?.encode(to: encoder)
        }
    }

    static func encode(_ entries: [UserDictionaryEntry]) -> Data? {
        try? JSONEncoder().encode(StoredFile(version: currentVersion, entries: entries.map(LossyEntry.init)))
    }

    /// Read what was saved. Drop broken words, words that violate the rules, and duplicates, and cap the count at the limit (empty if it cannot be read)
    static func decode(_ data: Data) -> [UserDictionaryEntry] {
        guard let file = try? JSONDecoder().decode(StoredFile.self, from: data) else { return [] }
        return sanitized(file.entries.compactMap(\.entry))
    }

    /// Keep only words that satisfy the rules (re-normalize, remove duplicates and duplicate IDs, cap the count).
    /// A word that cannot have its part of speech becomes a noun, except a suppressed one, which would then be offered
    static func sanitized(_ entries: [UserDictionaryEntry]) -> [UserDictionaryEntry] {
        var result: [UserDictionaryEntry] = []
        var ids = Set<UUID>()
        for entry in entries {
            var entry = entry
            entry.word = normalizedWord(entry.word)
            entry.reading = normalizedReading(entry.reading)
            guard check(word: entry.word, reading: entry.reading) == nil,
                  !result.contains(where: { $0.isSameWord(as: entry) })
            else { continue }
            if !entry.partOfSpeech.accepts(word: entry.word, reading: entry.reading) {
                if entry.partOfSpeech == .suppressed { continue }
                entry.partOfSpeech = .noun
            }
            if !ids.insert(entry.id).inserted {
                entry.id = UUID()
                ids.insert(entry.id)
            }
            result.append(entry)
            if result.count >= maxEntries { break }
        }
        return result
    }

    /// The current list followed by only the words not already in it (up to the limit). Also returns the number added
    static func merged(_ incoming: [UserDictionaryEntry], into existing: [UserDictionaryEntry]) -> (entries: [UserDictionaryEntry], added: Int) {
        var result = existing
        var added = 0
        for entry in sanitized(incoming) where !result.contains(where: { $0.isSameWord(as: entry) }) {
            guard result.count < maxEntries else { break }
            var entry = entry
            entry.id = UUID()
            result.append(entry)
            added += 1
        }
        return (result, added)
    }

    /// From the iOS "user dictionary" (text replacements) that the keyboard gets with requestSupplementaryLexicon,
    /// take only the words that can appear as conversion candidates: the input (reading) is hiragana (katakana is converted)
    /// and the word differs from it. The lexicon also holds names from Contacts and the like, whose input and word are
    /// the same Latin text; those are left out. Words already in `existing` (registered in the app) are skipped, and the count is capped
    static func systemEntries(
        _ pairs: [(input: String, word: String)], excluding existing: [UserDictionaryEntry] = []
    ) -> [UserDictionaryEntry] {
        var result: [UserDictionaryEntry] = []
        for pair in pairs {
            let entry = UserDictionaryEntry(word: normalizedWord(pair.word), reading: normalizedReading(pair.input))
            guard entry.word != entry.reading,
                  check(word: entry.word, reading: entry.reading) == nil,
                  !existing.contains(where: { $0.isSameWord(as: entry) }),
                  !result.contains(where: { $0.isSameWord(as: entry) })
            else { continue }
            result.append(entry)
            if result.count >= maxEntries { break }
        }
        return result
    }

    /// The form passed to the conversion engine (the written form and the reading in katakana). The conversion engine compares readings in katakana
    static func converterEntries(_ entries: [UserDictionaryEntry]) -> [(word: String, katakanaReading: String)] {
        entries.map { entry in
            let katakana = entry.reading.unicodeScalars.map { scalar -> Unicode.Scalar in
                if (0x3041...0x3096).contains(scalar.value), let converted = Unicode.Scalar(scalar.value + 0x60) {
                    return converted
                }
                return scalar
            }
            return (entry.word, String(String.UnicodeScalarView(katakana)))
        }
    }
}

/// Where the user dictionary is saved (edited in the app and read by the keyboard extension; App Group UserDefaults.
/// The keyboard can read the App Group even without Full Access, so it is usable just by reading)
enum UserDictionaryStore {
    private static let storage = KanariaStorage(prefix: "keyboard")
    private static let key = "userDictionary"

    static func load() -> [UserDictionaryEntry] {
        guard let data = storage.defaults.data(forKey: storage.key(key)) else { return [] }
        return UserDictionary.decode(data)
    }

    static func save(_ entries: [UserDictionaryEntry]) {
        if let data = UserDictionary.encode(entries) {
            storage.defaults.set(data, forKey: storage.key(key))
        }
    }
}

/// The words of iOS's user dictionary, as the keyboard last got them, for the app to show (the app itself cannot read them).
/// Only the ones that can be candidates (UserDictionary.systemEntries): the rest are names from Contacts and the like.
/// The keyboard can write here only with Full Access
enum SystemUserDictionaryStore {
    private static let storage = KanariaStorage(prefix: "keyboard")
    private static let name = "systemUserDictionary"
    static let key = storage.key(name)

    private struct Word: Codable, Equatable {
        var word: String
        var reading: String
    }

    /// nil when the keyboard has not saved them yet
    static func load() -> [UserDictionaryEntry]? {
        words()?.map { UserDictionaryEntry(word: $0.word, reading: $0.reading) }
    }

    private static func words() -> [Word]? {
        storage.defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([Word].self, from: $0) }
    }

    /// Writes only when the words changed (the keyboard gets them every time it appears)
    static func save(_ entries: [UserDictionaryEntry]) {
        let new = entries.map { Word(word: $0.word, reading: $0.reading) }
        guard new != words(), let data = try? JSONEncoder().encode(new) else { return }
        storage.defaults.set(data, forKey: key)
    }
}
