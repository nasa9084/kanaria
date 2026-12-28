import Romaji

/// Romaji on QWERTY (KeyboardState.makeLetterInput). In Kanaria Dev only for now
struct RomajiLetterInput: LetterInput {
    private var romaji = RomajiInput()
    /// Letters stay letters until the end of the composition, since a capital one was typed
    private var isLatin = false

    /// nil when it is turned off in the app
    static func makeIfOn() -> (any LetterInput)? { RomajiSetting.isOn ? RomajiLetterInput() : nil }

    var pending: String { romaji.pending }
    var pendingKana: String? { pending == "n" ? "ん" : nil }

    mutating func type(_ letter: Character) -> String {
        if letter.isUppercase { isLatin = true }
        if isLatin { return finish() + String(letter) }
        return Self.kana(romaji.type(letter))
    }

    mutating func finish() -> String { Self.kana(romaji.finish()) }

    mutating func deleteBackward() { romaji.deleteBackward() }

    mutating func reset() { self = RomajiLetterInput() }

    private static func kana(_ pieces: [RomajiInput.Piece]) -> String { pieces.map(\.kana).joined() }
}
