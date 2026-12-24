import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary

/// A kana-kanji conversion engine (azooKey today; others can be added behind the same interface).
///
/// The keyboard keeps the text being typed itself (ComposingText: the kana, the cursor, partial commits).
/// The engine only turns a reading into candidates, learns what was chosen, and takes the user dictionary.
/// Not thread-safe: KeyboardState uses it from its converter queue only.
protocol ConversionEngine: AnyObject {
    /// Candidates for the reading from the start of `composing` (KeyboardState passes the part up to the cursor)
    func candidates(for composing: ComposingText, request: ConversionRequest) -> [ConversionCandidate]
    /// A candidate was committed. `learns` is false in fields such as passwords, whose text must not be kept in learning
    func commit(_ candidate: ConversionCandidate, learns: Bool)
    /// The composition ended (committed or discarded). Also saves what was learned
    func endComposition()
    /// Save what was learned (when the keyboard closes or memory is released)
    func saveLearning()
    /// Forget what was learned in memory (KeyboardState removes the files)
    func resetLearning()
    /// The words to offer: the app's words followed by those from iOS's user dictionary. Also has the words to keep out
    /// (PartOfSpeech.suppressed). KeyboardState drops the candidates with those, so an engine only has to do more than that if it can
    func setUserDictionary(_ entries: [UserDictionaryEntry])
}

/// What KeyboardState asks the engine for, independent of the engine
struct ConversionRequest {
    /// Also offer predictions (words that go beyond the reading). Off while the range to convert is shrunk,
    /// because choosing one would overlap the remaining text
    var prediction = true
    /// Use Zenzai (an engine without it ignores this)
    var zenzai = false
    /// The text before the composing text, for engines that read the sentence so far (Zenzai) or learn which word follows another (Syrinx)
    var leftContext = ""
}

/// A conversion candidate, independent of the engine
struct ConversionCandidate {
    /// The text to enter
    let text: String
    /// How much of the composing text the candidate covers (the rest is converted next)
    let composingCount: ComposingCount
    /// What the engine needs back when the candidate is committed
    let source: Source
    /// The reading the engine gave it (hiragana from Mozc, katakana from azooKey), which can go beyond what was typed or differ from it
    var reading: String?

    enum Source {
        case azooKey(Candidate)
        /// The id Mozc gave the candidate (valid until the next request)
        case mozc(id: Int32)
        /// From Syrinx (only in Kanaria Dev; Dev/Keyboard/SyrinxEngine.swift)
        case syrinx
        /// Added by the keyboard, not the engine (HalfWidthKatakana). The engine does not learn it
        case halfWidthKatakana
    }
}
