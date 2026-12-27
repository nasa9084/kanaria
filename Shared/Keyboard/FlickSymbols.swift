import Foundation

/// The symbols of the flick keyboard's keys and the flicks of the QWERTY letter keys, where changed in the settings.
/// - Kana: 「 and 」 on や, and everything on the 、 key. The kana stay where they are
/// - English: everything on the keys of symbols (@ ' .). The letters stay where they are
/// - Numbers: the four directions of the digits, and everything on the keys of symbols (( and .). The digits stay where they are
/// - QWERTY: all four directions of every letter key, and everything on "." and "," ("," is only on wide screens)
///
/// (The symbols of the QWERTY numbers/symbols pages are in SymbolLayout)
struct FlickSymbols: Equatable {
    /// One direction of one key, or its tap
    struct Place: Hashable {
        /// FlickSensitivity.keyID ("kana/や", "qwerty/q")
        let keyID: String
        /// In the order of FlickKey's labels (0: tap, 1: left, 2: up, 3: right, 4: down)
        let direction: Int

        /// The key used when saving ("kana/や/1")
        var id: String { "\(keyID)/\(direction)" }
    }

    /// The directions of a key that can be changed. Empty for a key that has none
    static func directions(of keyID: String) -> [Int] {
        switch keyID {
        case "kana/や": [1, 3]
        case _ where symbolKeyIDs.contains(keyID): [0, 1, 2, 3, 4]
        case _ where characterKeyIDs.contains(keyID): [1, 2, 3, 4]
        default: []
        }
    }

    /// The keys that have only symbols: the tap can be changed too
    private static let symbolKeyIDs: Set<String> = [
        "kana/、", "english/@", "english/'", "english/.", "number/(", "number/.", "qwerty/.", "qwerty/,",
    ]

    /// The keys whose tap stays (a QWERTY letter or a digit), with any symbol on the flicks
    private static let characterKeyIDs = Set(
        (FlickSensitivity.rows(of: .qwerty) + FlickSensitivity.rows(of: .number)).joined().compactMap(\.id)
    ).subtracting(symbolKeyIDs)

    static let allPlaces: [Place] = (["kana/や"] + symbolKeyIDs.sorted() + characterKeyIDs.sorted()).flatMap { keyID in
        directions(of: keyID).map { Place(keyID: keyID, direction: $0) }
    }

    /// The symbols chosen, by the ID of their place. "" is a flick that was removed. A place not in it is as it was at first
    private(set) var changes: [String: String] = [:]

    init() {}

    /// From saved or imported changes. Unknown places and texts that cannot be put on a key are ignored
    init(changes: [String: String]) {
        for place in Self.allPlaces {
            if let symbol = changes[place.id], Self.allows(symbol, at: place) {
                self.changes[place.id] = symbol
            }
        }
    }

    /// A flick can be left without a symbol, a tap cannot
    private static func allows(_ symbol: String, at place: Place) -> Bool {
        symbol.isEmpty ? place.direction != 0 : SymbolLayout.isSymbol(symbol)
    }

    /// Put a symbol on a flick, or remove the flick with "". original is the text there without any change:
    /// choosing it again leaves no change
    mutating func set(_ symbol: String, at place: Place, original: String) {
        guard Self.directions(of: place.keyID).contains(place.direction), Self.allows(symbol, at: place) else { return }
        changes[place.id] = symbol == original ? nil : symbol
    }

    func isChanged(_ keyID: String) -> Bool {
        Self.directions(of: keyID).contains { changes[Place(keyID: keyID, direction: $0).id] != nil }
    }

    mutating func reset(_ keyID: String) {
        for direction in Self.directions(of: keyID) {
            changes[Place(keyID: keyID, direction: direction).id] = nil
        }
    }

    // MARK: - Punctuation

    /// The pairs of punctuation offered as one choice: the tap of the 、 key, then its flick to the left
    static let punctuationPairs = ["、。", "，．", "，。", ",."]

    /// The characters on those two places now (not one of the pairs, if they were changed one by one)
    var punctuation: String {
        labels(KanaTable.punctuation, page: .kana).prefix(2).joined()
    }

    mutating func setPunctuation(_ pair: String) {
        let keyID = FlickSensitivity.keyID(page: .kana, center: KanaTable.punctuation[0])
        for (direction, symbol) in pair.enumerated().prefix(2) {
            set(String(symbol), at: Place(keyID: keyID, direction: direction), original: KanaTable.punctuation[direction])
        }
    }

    // MARK: - Labels of the keys, [center, left, up, right, down]

    /// The key's labels with the changes put in
    func labels(_ original: [String], page: FlickSensitivity.Page) -> [String] {
        let keyID = FlickSensitivity.keyID(page: page, center: original[0])
        var labels = original
        for direction in Self.directions(of: keyID) {
            if let symbol = changes[Place(keyID: keyID, direction: direction).id] {
                labels[direction] = symbol
            }
        }
        return labels
    }

    /// The labels a QWERTY letter key has without any change: "." has its punctuation, and letters have what is
    /// turned on in the settings (the digit down on the top row, the uppercase letter up)
    static func qwertyOriginal(key: String, digits: Bool, uppercase: Bool) -> [String] {
        if key == "." {
            return [".", ",", ":", "", ";"]
        }
        let digit = digits ? topRowDigits[key] ?? "" : ""
        let upper = uppercase && key.first?.isLetter == true ? key.uppercased() : ""
        return [key, "", upper, "", digit]
    }

    /// The digit of each key of the top letter row
    private static let topRowDigits = Dictionary(
        uniqueKeysWithValues: zip("qwertyuiop", "1234567890").map { (String($0), String($1)) }
    )

    /// The title of the 、 key: the characters it enters, the wide ？ and ！ drawn narrow to fit
    static func punctuationTitle(_ labels: [String]) -> String {
        labels.map { ["？": "?", "！": "!"][$0] ?? $0 }.joined()
    }

    /// The title of a key of symbols on the English and numbers pages: the characters it enters.
    /// Without any change, the ".,-/" key leaves out its "_"
    static func symbolKeyTitle(_ labels: [String]) -> String {
        labels == KanaTable.dots ? ".,-/" : labels.joined()
    }

    /// The small characters in a key's corner: the symbols its flicks enter, without the uppercase letter
    /// (the key's own letter tells that one). nil when there is none
    static func hint(_ labels: [String]) -> String? {
        let symbols = labels.dropFirst().filter { !$0.isEmpty && $0 != labels[0].uppercased() }
        return symbols.isEmpty ? nil : symbols.joined()
    }

    /// The same for a kana key: only the places that have a symbol, not the kana
    static func kanaHint(_ labels: [String]) -> String? {
        let keyID = FlickSensitivity.keyID(page: .kana, center: labels[0])
        let symbols = directions(of: keyID).map { labels[$0] }.joined()
        return symbols.isEmpty ? nil : symbols
    }
}
