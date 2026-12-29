/// A set of keys the globe key goes to. Saved under these names as the one last used
enum KeyboardBoard: String, CaseIterable, Codable, Identifiable {
    case flick
    /// QWERTY for English
    case qwerty
    /// QWERTY for Japanese in romaji (needs KeyboardState.makeLetterInput)
    case romaji

    var id: Self { self }

    /// Whatever was saved, made into an order with each of them once: those missing go last
    static func order(_ boards: [Self]) -> [Self] {
        (boards + allCases).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}
