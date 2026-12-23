import Foundation

/// The words the person does not want offered (PartOfSpeech.suppressed), in a form that is quick to look up.
///
/// KeyboardState drops the candidates with these words whichever engine is used. An engine that can keep a word out of the
/// conversion itself does so too (Mozc), and then converts the sentence with another word
struct SuppressedWords {
    /// The words by reading (hiragana)
    private let words: [String: [String]]
    private let maxReadingLength: Int
    private let maxWordLength: Int

    init(_ entries: [UserDictionaryEntry] = []) {
        words = Dictionary(grouping: entries.filter { $0.partOfSpeech == .suppressed }, by: \.reading).mapValues { $0.map(\.word) }
        maxReadingLength = words.keys.map(\.count).max() ?? 0
        maxWordLength = words.values.joined().map(\.count).max() ?? 0
    }

    var isEmpty: Bool { words.isEmpty }

    // MARK: - Candidates

    /// The candidates without those that are a suppressed word or have one inside
    func removed(from candidates: [ConversionCandidate]) -> [ConversionCandidate] {
        guard !isEmpty else { return candidates }
        var lookup = Lookup(self)
        return candidates.filter { candidate in
            guard let reading = candidate.reading else { return true }
            return !lookup.isUsed(in: candidate.text, reading: reading)
        }
    }

    /// Whether the text, read as `reading`, is a suppressed word or has one inside.
    /// Engines do not say where the words are, so this goes by the kana around it and the kind of characters:
    /// 哀(あい) is in 私は哀だ, but not in 哀愁, which is another word
    func isUsed(in text: String, reading: String) -> Bool {
        use(in: text, reading: reading) != nil
    }

    /// Where the text has a suppressed word (in characters), and the reading of that word
    func use(in text: String, reading: String) -> (range: Range<Int>, reading: String)? {
        let reading = UserDictionary.normalizedReading(reading)
        return Self.use(of: words(inReading: reading), text: text, reading: reading)
    }

    /// Checks many candidates, most of which share a few readings
    struct Lookup {
        private let suppressed: SuppressedWords
        /// The suppressed words that a reading can have inside
        private var inside: [String: [Word]] = [:]

        init(_ suppressed: SuppressedWords) {
            self.suppressed = suppressed
        }

        /// Whether the reading of a suppressed word is somewhere in the reading
        mutating func mayBeUsed(reading: String) -> Bool { !words(reading).isEmpty }

        mutating func isUsed(in text: String, reading: String) -> Bool {
            let words = words(reading)
            return !words.isEmpty && SuppressedWords.use(of: words, text: text, reading: UserDictionary.normalizedReading(reading)) != nil
        }

        private mutating func words(_ reading: String) -> [Word] {
            if let known = inside[reading] { return known }
            let words = suppressed.words(inReading: UserDictionary.normalizedReading(reading))
            inside[reading] = words
            return words
        }
    }

    /// For an engine that gives the words of a candidate (azooKey): the range of consecutive words that make up a suppressed
    /// one (雲母 + 坂 for 雲母坂)
    func range(in segments: [(word: String, reading: String)]) -> Range<Int>? {
        guard !isEmpty else { return nil }
        for start in segments.indices {
            var word = "", reading = ""
            for end in start..<segments.count {
                word += segments[end].word
                reading += UserDictionary.normalizedReading(segments[end].reading)
                if word.count > maxWordLength || reading.count > maxReadingLength { break }
                if words[reading]?.contains(word) == true { return start..<end + 1 }
            }
        }
        return nil
    }

    // MARK: - Matching

    fileprivate typealias Word = (word: [Character], reading: [Character])

    /// The suppressed words whose reading is somewhere in the reading
    fileprivate func words(inReading reading: String) -> [Word] {
        let characters = Array(reading)
        var found: [Word] = []
        var seen = Set<String>()
        for start in characters.indices {
            for end in start..<min(start + maxReadingLength, characters.count) {
                let part = String(characters[start...end])
                guard let words = words[part], seen.insert(part).inserted else { continue }
                found += words.map { (Array($0), Array(part)) }
            }
        }
        return found
    }

    fileprivate static func use(of words: [Word], text: String, reading: String) -> (range: Range<Int>, reading: String)? {
        let text = Array(text)
        let reading = Array(reading)
        for (word, wordReading) in words where word.count <= text.count {
            for start in 0...text.count - word.count {
                let end = start + word.count
                if text[start..<end].elementsEqual(word),
                   start == 0 || !isJoined(text[start - 1], word[0]),
                   end == text.count || !isJoined(word[word.count - 1], text[end]),
                   matches(pattern(text[..<start]) + wordReading.map { $0 } + pattern(text[end...]), reading) {
                    return (start..<end, String(wordReading))
                }
            }
        }
        return nil
    }

    /// Whether two characters side by side are likely in one word: both kanji, both katakana, or both letters and digits
    private static func isJoined(_ left: Character, _ right: Character) -> Bool {
        guard let kind = kind(left) else { return false }
        return kind == self.kind(right)
    }

    private enum Kind { case kanji, katakana, latin }

    private static func kind(_ character: Character) -> Kind? {
        guard let scalar = character.unicodeScalars.first else { return nil }
        switch scalar.value {
        case 0x3400...0x9FFF, 0xF900...0xFAFF, 0x20000...0x3FFFF, 0x3005: return .kanji
        case 0x30A1...0x30FA, 0x30FC, 0xFF66...0xFF9D: return .katakana
        default: return character.isLetter && scalar.value < 0x3000 || character.isNumber ? .latin : nil
        }
    }

    /// What a text can read as: its kana as they are, and nil for one or more of any kana (kanji and the like)
    private static func pattern(_ text: ArraySlice<Character>) -> [Character?] {
        var result: [Character?] = []
        for character in text {
            let kana = UserDictionary.normalizedReading(String(character))
            if !kana.isEmpty, kana.unicodeScalars.allSatisfy(UserDictionary.isReadingCharacter) {
                result += kana.map { $0 }
            } else if result.last != .some(nil) {
                result.append(nil)
            }
        }
        return result
    }

    private static func matches(_ pattern: [Character?], _ reading: [Character]) -> Bool {
        // reachable[n]: the pattern so far can read as the first n characters
        var reachable = [true] + Array(repeating: false, count: reading.count)
        for element in pattern {
            var next = Array(repeating: false, count: reading.count + 1)
            for length in 0..<reading.count {
                if let element {
                    next[length + 1] = reachable[length] && reading[length] == element
                } else {
                    next[length + 1] = reachable[length] || next[length]
                }
            }
            reachable = next
        }
        return reachable[reading.count]
    }
}
