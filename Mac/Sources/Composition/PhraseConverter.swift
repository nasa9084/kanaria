/// The conversion engine, as the input method needs it: phrase by phrase. `context` is the text before the reading.
public protocol PhraseConverter: AnyObject {
    /// The best conversion, cut into phrases. Their readings together make up the reading
    func phrases(for reading: String, after context: String) -> [ConvertedPhrase]
    /// Ways to write the whole reading, the best first
    func candidates(for reading: String, after context: String) -> [String]
    /// What the user may be about to type, or meant to
    func suggestions(for reading: String, after context: String) -> [ConvertedPhrase]
    /// The user chose the text
    func learn(_ phrase: ConvertedPhrase, after context: String)
}

public struct ConvertedPhrase: Hashable, Sendable {
    public var text: String
    public var reading: String

    public init(text: String, reading: String) {
        self.text = text
        self.reading = reading
    }
}
