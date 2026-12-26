/// The part of speech of a word in the user dictionary. Each conversion engine turns it into its own
/// (AzooKeyUserDictionary, MozcEngine.partOfSpeechName). Verbs and adjectives are registered in the dictionary form,
/// and the engines also offer their inflected forms (ググる → ググった, ググらない)
public enum PartOfSpeech: String, CaseIterable, Sendable {
    /// Nouns, including those that する can follow (デプロイ)
    case noun
    case personName
    case placeName
    /// 五段: ググる → ググらない
    case godanVerb
    /// 一段: 萌える → 萌えない
    case ichidanVerb
    /// い-adjectives
    case adjective
    /// An abbreviation (よろ → よろしくお願いします): offered only when exactly the reading is typed, never inside a sentence
    case shortcut
    /// Not a word to offer but one to keep out of the candidates (抑制単語): SuppressedWords
    case suppressed

    /// Whether the word can be used as this part of speech. Verbs and adjectives must be in the dictionary form, with the
    /// word and the reading ending in the same kana, as the inflected forms replace that kana in both.
    /// The reading itself, in hiragana or katakana, cannot be suppressed: it could not be typed any more
    public func accepts(word: String, reading: String) -> Bool {
        let endings: String
        switch self {
        case .noun, .personName, .placeName, .shortcut: return true
        case .suppressed: return KanaReading.normalized(word) != reading
        case .godanVerb: endings = "うくぐすつぬぶむる"
        case .ichidanVerb:
            // 一段 verbs have a kana of the い or え row before る (見る, 食べる), so ググる cannot be one
            guard let before = reading.dropLast().last,
                "いきぎしじちぢにひびぴみりぃえけげせぜてでねへべぺめれぇ".contains(before)
            else { return false }
            endings = "る"
        case .adjective: endings = "い"
        }
        guard word.count > 1, reading.count > 1, let last = reading.last, last == word.last else { return false }
        return endings.contains(last)
    }

    // MARK: - Examples of the inflected forms

    /// The negative, past and conditional forms, to show what registering the word gives (empty for words without inflection)
    public func examples(word: String, reading: String) -> [String] {
        guard accepts(word: word, reading: reading), let last = word.last else { return [] }
        let stem = String(word.dropLast())
        switch self {
        case .noun, .personName, .placeName, .shortcut, .suppressed:
            return []
        case .ichidanVerb:
            return ["ない", "た", "れば"].map { stem + $0 }
        case .adjective:
            return ["くない", "かった", "ければ"].map { stem + $0 }
        case .godanVerb:
            let endings: [Character: [String]] = [
                "う": ["わない", "った", "えば"], "く": ["かない", "いた", "けば"], "ぐ": ["がない", "いだ", "げば"],
                "す": ["さない", "した", "せば"], "つ": ["たない", "った", "てば"], "ぬ": ["なない", "んだ", "ねば"],
                "ぶ": ["ばない", "んだ", "べば"], "む": ["まない", "んだ", "めば"], "る": ["らない", "った", "れば"],
            ]
            return (endings[last] ?? []).map { stem + $0 }
        }
    }
}
