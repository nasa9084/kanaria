/// Makes kana of letters typed one after another, keeping those that do not make a kana yet
public struct RomajiInput: Equatable, Sendable {
    /// Some kana (or a letter that cannot be part of any), and the letters that made it
    public struct Piece: Equatable, Sendable {
        public let kana: String
        public let typed: String

        public init(kana: String, typed: String) {
            self.kana = kana
            self.typed = typed
        }
    }

    /// The letters that do not make a kana yet
    public private(set) var pending = ""

    public init() {}

    /// Whether a character is for this: a letter, or a symbol that goes on from the pending letters (n' and z-)
    public func takes(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || RomajiTable.kana(for: pending + String(character)) != nil)
    }

    /// Adds a character that this takes. Returns what became certain with it
    public mutating func type(_ character: Character) -> [Piece] {
        pending.append(character)
        var pieces: [Piece] = []
        while !pending.isEmpty {
            if let kana = RomajiTable.kana(for: pending) {
                pieces.append(Piece(kana: kana, typed: pending))
                pending = ""
                break
            }
            if RomajiTable.isPrefix(pending) { break }
            let first = pending.removeFirst()
            if first == "n" {
                pieces.append(Piece(kana: "ん", typed: "n"))
            } else if first == pending.first || (first == "t" && pending.first == "c"), first.isLetter {
                // kitte, and matcha
                pieces.append(Piece(kana: "っ", typed: String(first)))
            } else {
                pieces.append(Piece(kana: String(first), typed: String(first)))
            }
        }
        return pieces
    }

    /// No more letters will follow. Returns what the pending ones become
    public mutating func finish() -> [Piece] {
        defer { pending = "" }
        return pending == "n" ? [Piece(kana: "ん", typed: "n")] : pending.map { Piece(kana: String($0), typed: String($0)) }
    }

    /// Takes back the last pending letter
    public mutating func deleteBackward() {
        if !pending.isEmpty { pending.removeLast() }
    }
}
