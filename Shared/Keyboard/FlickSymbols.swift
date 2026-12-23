import Foundation

/// The symbols entered by flicking the kana keys and the QWERTY letter keys, where changed in the settings.
/// - Kana: only the places that have a symbol can be changed (「 and 」 on や, and 。？！ on the 、 key). The kana stay where they are
/// - QWERTY: all four directions of every letter key and of "."
///
/// (The symbols of the QWERTY numbers/symbols pages are in SymbolLayout)
struct FlickSymbols: Equatable {
    /// One direction of one key
    struct Place: Hashable {
        /// FlickSensitivity.keyID ("kana/や", "qwerty/q")
        let keyID: String
        /// In the order of FlickKey's labels (1: left, 2: up, 3: right, 4: down)
        let direction: Int

        /// The key used when saving ("kana/や/1")
        var id: String { "\(keyID)/\(direction)" }
    }

    /// The directions of a key that can be changed. Empty for a key that has none
    static func directions(of keyID: String) -> [Int] {
        switch keyID {
        case "kana/や": [1, 3]
        case "kana/、": [1, 2, 3]
        default: qwertyKeyIDs.contains(keyID) ? [1, 2, 3, 4] : []
        }
    }

    private static let qwertyKeyIDs = Set(FlickSensitivity.rows(of: .qwerty).joined().compactMap(\.id))

    static let allPlaces: [Place] = (["kana/や", "kana/、"] + qwertyKeyIDs.sorted()).flatMap { keyID in
        directions(of: keyID).map { Place(keyID: keyID, direction: $0) }
    }

    /// The symbols chosen, by the ID of their place. "" is a flick that was removed. A place not in it is as it was at first
    private(set) var changes: [String: String] = [:]

    init() {}

    /// From saved or imported changes. Unknown places and texts that cannot be put on a key are ignored
    init(changes: [String: String]) {
        for place in Self.allPlaces {
            if let symbol = changes[place.id], symbol.isEmpty || SymbolLayout.isSymbol(symbol) {
                self.changes[place.id] = symbol
            }
        }
    }

    /// Put a symbol on a flick, or remove the flick with "". original is the text there without any change:
    /// choosing it again leaves no change
    mutating func set(_ symbol: String, at place: Place, original: String) {
        guard Self.directions(of: place.keyID).contains(place.direction),
              symbol.isEmpty || SymbolLayout.isSymbol(symbol)
        else { return }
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
