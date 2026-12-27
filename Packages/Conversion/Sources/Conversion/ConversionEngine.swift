import Foundation

/// A kana-kanji conversion engine. An adapter for each engine conforms to it, and only that adapter knows the engine's types.
///
/// The keyboard keeps the text being typed itself (ComposingBuffer).
/// The engine only turns a reading into candidates, learns what was chosen, and takes the user dictionary.
/// Not thread-safe: use it from one serial queue only.
public protocol ConversionEngine: AnyObject {
    func candidates(for request: ConversionRequest) -> [ConversionCandidate]
    /// A candidate was committed. `learns` is false in fields such as passwords, whose text must not be kept in learning.
    /// A candidate that is not from the last request (or that the keyboard added) is not learned: the engine only
    /// brings its state up to date
    func commit(_ candidate: ConversionCandidate, learns: Bool)
    /// The text was committed as it was typed, without choosing a candidate. `learns` is as in `commit`
    func commitAsTyped(_ reading: String, after leftContext: String, learns: Bool)
    /// The user deleted what was last committed right away. Forget what was learned from it, if anything
    func unlearnLastCommit()
    /// The composition ended (committed or discarded). Also saves what was learned
    func endComposition()
    /// Save what was learned (when the keyboard closes or memory is released)
    func saveLearning()
    /// Forget what was learned in memory (the keyboard removes the files)
    func resetLearning()
    /// The words to offer: the app's words followed by those from iOS's user dictionary. Also has the words to keep out
    /// (PartOfSpeech.suppressed). The keyboard drops the candidates with those, so an engine only has to do more than that if it can
    func setUserDictionary(_ entries: [UserDictionaryEntry])
    /// The engine's own settings changed (EngineDescriptor.options). They apply from the next request.
    /// Called each time the keyboard appears, whether or not something changed. The ones it does not know are ignored
    func apply(_ settings: EngineSettings)
}

extension ConversionEngine {
    /// For an engine without settings of its own
    public func apply(_ settings: EngineSettings) {}

    /// For an engine that learns only from the candidates chosen
    public func commitAsTyped(_ reading: String, after leftContext: String, learns: Bool) {}
    public func unlearnLastCommit() {}
}

/// What the keyboard asks an engine to convert
public struct ConversionRequest: Sendable {
    /// What was typed (hiragana), from the start to the cursor
    public var reading: String
    /// The text before the reading, for engines that read the sentence so far or learn which word follows another
    public var leftContext: String
    /// Also offer predictions (words that go beyond the reading). Off while the range to convert is shrunk,
    /// because choosing one would overlap the remaining text
    public var allowsPrediction: Bool
    /// The model to use Zenzai with, nil for no Zenzai (an engine without it ignores this)
    public var zenzaiModel: URL?
    /// Off: give the candidates as if nothing had been learned. What was learned stays stored.
    /// It does not change during a composition
    public var usesLearning: Bool

    public init(
        reading: String, leftContext: String = "", allowsPrediction: Bool = true, zenzaiModel: URL? = nil, usesLearning: Bool = true
    ) {
        self.reading = reading
        self.leftContext = leftContext
        self.allowsPrediction = allowsPrediction
        self.zenzaiModel = zenzaiModel
        self.usesLearning = usesLearning
    }
}
