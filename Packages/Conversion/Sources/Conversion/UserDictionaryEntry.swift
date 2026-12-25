import Foundation

/// One word of the user dictionary (registered in the app and shown by the keyboard extension as a conversion candidate)
public struct UserDictionaryEntry: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    /// The text that appears on conversion (the written form)
    public var word: String
    /// The reading (hiragana)
    public var reading: String
    public var partOfSpeech = PartOfSpeech.noun

    /// Whether it is the same word (both written form and reading are the same)
    public func isSameWord(as other: UserDictionaryEntry) -> Bool {
        word == other.word && reading == other.reading
    }

    public init(id: UUID = UUID(), word: String, reading: String, partOfSpeech: PartOfSpeech = .noun) {
        self.id = id
        self.word = word
        self.reading = reading
        self.partOfSpeech = partOfSpeech
    }

    private enum CodingKeys: String, CodingKey {
        case id, word, reading, partOfSpeech
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        word = try container.decode(String.self, forKey: .word)
        reading = try container.decode(String.self, forKey: .reading)
        // Words saved before parts of speech existed do not have it. An unknown one (from a newer version) is read as a noun
        partOfSpeech = (try? container.decode(String.self, forKey: .partOfSpeech)).flatMap(PartOfSpeech.init(rawValue:)) ?? .noun
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(word, forKey: .word)
        try container.encode(reading, forKey: .reading)
        try container.encode(partOfSpeech.rawValue, forKey: .partOfSpeech)
    }
}
