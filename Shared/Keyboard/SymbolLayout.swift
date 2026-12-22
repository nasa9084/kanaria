import Foundation

/// Which symbol each key of the QWERTY numbers/symbols pages ("123" and "#+=") enters, by tap and by flick.
/// The number of keys in each row is fixed. Only the keys changed from the default are saved
struct SymbolLayout: Equatable {
    /// A key's place: page (0: "123", 1: "#+="), row and column
    struct Position: Hashable {
        let page: Int
        let row: Int
        let column: Int

        /// The key used when saving ("1-0-7")
        var id: String { "\(page)-\(row)-\(column)" }
    }

    /// The symbols of one key
    struct Key: Equatable {
        /// [center, left, up, right, down], the same order as FlickKey. Empty where nothing is assigned; the center never is
        private(set) var labels: [String]

        init(_ center: String) {
            labels = [center, "", "", "", ""]
        }

        /// From saved or imported labels. nil unless they are valid
        init?(labels: [String]) {
            guard labels.count == 5, SymbolLayout.isSymbol(labels[0]),
                  labels.dropFirst().allSatisfy({ $0.isEmpty || SymbolLayout.isSymbol($0) })
            else { return nil }
            self.labels = labels
        }

        var center: String { labels[0] }
        /// The symbols entered by flicking (the assigned directions only)
        var flicks: [String] { labels.dropFirst().filter { !$0.isEmpty } }

        /// This key with the symbol in one direction replaced, or removed with "" (not the center). nil if not allowed
        func setting(_ symbol: String, direction: Int) -> Key? {
            var labels = labels
            labels[direction] = symbol
            return Key(labels: labels)
        }
    }

    static let defaultSymbols = [
        [
            ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
            ["-", "/", ":", ";", "(", ")", "¥", "&", "@", "\""],
            [".", ",", "?", "!", "'", "`"],
        ],
        [
            ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="],
            ["_", "\\", "|", "~", "<", ">", "$", "€", "£", "…"],
            [".", ",", "?", "!", "'", "§", "†"],
        ],
    ]

    /// Symbols offered when choosing, besides the default ones
    static let extraSymbols = [
        "、", "。", "・", "「", "」", "『", "』", "【", "】", "〜", "ー", "※", "→", "←", "↑", "↓",
        "°", "±", "×", "÷", "≠", "≤", "≥", "•", "–", "—", "«", "»", "¿", "¡", "©", "®", "™", "☆", "★", "♪",
    ]

    static let allPositions: [Position] = defaultSymbols.indices.flatMap { positions(page: $0).flatMap { $0 } }

    /// The places of a page's keys in rows, as on the keyboard
    static func positions(page: Int) -> [[Position]] {
        defaultSymbols[page].enumerated().map { row, symbols in
            symbols.indices.map { Position(page: page, row: row, column: $0) }
        }
    }

    /// Whether the text can be put on a key: one visible character
    static func isSymbol(_ text: String) -> Bool {
        guard text.count == 1, let character = text.first else { return false }
        return !character.isWhitespace && !character.unicodeScalars.contains {
            [.control, .format, .unassigned, .privateUse].contains($0.properties.generalCategory) && $0 != "\u{200D}"
        }
    }

    /// The changed keys, by the ID of their place. A key set back to its default is not in it
    private(set) var changes: [String: [String]] = [:]

    init() {}

    /// From saved or imported changes. Unknown places and invalid keys are ignored
    init(changes: [String: [String]]) {
        for position in Self.allPositions {
            if let key = changes[position.id].flatMap(Key.init(labels:)) {
                self[position] = key
            }
        }
    }

    private static func defaultKey(_ position: Position) -> Key {
        Key(defaultSymbols[position.page][position.row][position.column])
    }

    subscript(position: Position) -> Key {
        get { changes[position.id].flatMap(Key.init(labels:)) ?? Self.defaultKey(position) }
        set { changes[position.id] = newValue == Self.defaultKey(position) ? nil : newValue.labels }
    }

    func isChanged(_ position: Position) -> Bool { changes[position.id] != nil }

    mutating func reset(_ position: Position) { changes[position.id] = nil }

    /// Swap two keys (on the same page or not), with their flicks
    mutating func swap(_ first: Position, _ second: Position) {
        let key = self[first]
        self[first] = self[second]
        self[second] = key
    }

    /// The default symbols that are no longer on any key, in the default order
    var missingSymbols: [String] {
        let present = Set(Self.allPositions.flatMap { self[$0].labels })
        var seen: Set<String> = []
        return Self.defaultSymbols.joined().joined().filter { !present.contains($0) && seen.insert($0).inserted }
    }
}
