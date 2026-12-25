import Foundation

/// The decision when the text field changes on the app's side while composing (independent of the screen, so it can be unit tested)
enum ExternalTextChange {
    /// What could be read from iOS about the text field (not the text itself, only lengths)
    struct Observation: Equatable {
        var beforeLength: Int
        var afterLength: Int
        var selectedLength: Int
        /// Whether the text field has text (iOS tells us; includes the composing text)
        var hasText: Bool
        var composingLength: Int

        /// For logging (the text is not written)
        var summary: String {
            "前\(beforeLength)・後\(afterLength)・選択\(selectedLength)文字、文字あり: \(hasText ? "はい" : "いいえ")、入力中\(composingLength)文字"
        }
    }

    enum Decision: Equatable {
        /// Keep the composing text (an ordinary change)
        case keep
        /// The text field was really emptied (for example, sent without committing in LINE). Discard the composing text
        case discard
        /// It looks empty but the text field has text. It is unclear, so look again a little later
        case recheck
    }

    static func decide(_ observation: Observation) -> Decision {
        guard observation.beforeLength == 0, observation.afterLength == 0 else { return .keep }
        // If there is selected text (such as a part added by completion), it is not empty
        guard observation.selectedLength == 0, !observation.hasText else { return .recheck }
        return .discard
    }
}

/// Where the field's cursor sits inside the composing text (independent of the screen, so it can be unit tested)
enum ComposingCursor {
    /// The number of characters of `text` before the field's cursor, when the cursor is strictly inside the composing
    /// text and not where ours (`current`) already is. nil when the field agrees with us, or when it is not clear:
    /// the text around the cursor does not line up with the composing text, or lines up in more than one place
    static func tappedPosition(in text: String, before: String, after: String, current: Int) -> Int? {
        let characters = Array(text)
        guard characters.count > 1 else { return nil }
        var inside: [Int] = []
        for position in 0...characters.count {
            let head = String(characters[..<position])
            let tail = String(characters[position...])
            guard head.isEmpty || before.hasSuffix(head), tail.isEmpty || after.hasPrefix(tail) else { continue }
            if position == current {
                return nil
            }
            if position > 0, position < characters.count {
                inside.append(position)
            }
        }
        return inside.count == 1 ? inside[0] : nil
    }
}
