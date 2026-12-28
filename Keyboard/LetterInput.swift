import Conversion

/// Makes Japanese of the letters typed on QWERTY (KeyboardState.makeLetterInput). The kana, and after them the letters that do
/// not make a kana yet, are in the composing text; this keeps track of which letters those are
protocol LetterInput {
    /// The letters right before the cursor that do not make a kana yet
    var pending: String { get }
    /// What they would be if nothing followed, if that is a kana ("ん" for "n")
    var pendingKana: String? { get }
    /// Adds a letter. Returns the kana that became certain, which go in the place of the old `pending`, before the new one
    mutating func type(_ letter: Character) -> String
    /// No more letters follow. Returns what goes in the place of `pending`, which is then empty
    mutating func finish() -> String
    /// Takes back the last letter of `pending`, if there is one
    mutating func deleteBackward()
    /// The composing text is gone, or the cursor is no longer after `pending`
    mutating func reset()
}

extension LetterInput {
    mutating func insert(_ letter: Character, into composing: inout ComposingBuffer) {
        checkPending(in: composing)
        composing.deleteBackward(pending.count)
        composing.insert(type(letter) + pending)
    }

    /// Returns whether the composing text changed
    @discardableResult
    mutating func finish(in composing: inout ComposingBuffer) -> Bool {
        checkPending(in: composing)
        guard !pending.isEmpty else { return false }
        let letters = pending
        let finished = finish()
        composing.deleteBackward(letters.count)
        composing.insert(finished)
        return finished != letters
    }

    mutating func deleteBackward(in composing: inout ComposingBuffer) {
        checkPending(in: composing)
        composing.deleteBackward()
        deleteBackward()
    }

    /// The part to convert: what is before the cursor, with "n" read as "ん" (as long, so that what a candidate covers stays right)
    /// and without other pending letters. Nothing can be predicted when there are such letters: the prediction would not go on with them
    func reading(of composing: ComposingBuffer) -> (text: String, allowsPrediction: Bool) {
        let before = composing.textBeforeCursor
        guard !pending.isEmpty, before.hasSuffix(pending) else { return (before, true) }
        return (before.dropLast(pending.count) + (pendingKana ?? ""), pendingKana != nil)
    }

    private mutating func checkPending(in composing: ComposingBuffer) {
        if !composing.textBeforeCursor.hasSuffix(pending) { reset() }
    }
}
