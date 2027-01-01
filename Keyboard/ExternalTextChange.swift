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

/// Composing text that the app took out of a search field while the user was still typing it: put it back, once.
/// Firefox's address bar sometimes does this before the first commit (https://github.com/mozilla-mobile/firefox-ios/issues/35971).
/// The clear button looks the same to a keyboard, so a second time the text is let go
struct SearchTextRestoration {
    private enum Step: Equatable {
        case none
        /// The field was emptied. Before putting the text back, wait to see whether the keyboard closes or the field changes
        case waiting
        case restored(at: Date)
    }

    enum Action: Equatable {
        case discard
        /// Look at the field again after this long, and put the text back if it is still empty
        case wait(TimeInterval)
        /// Already waiting
        case none
    }

    /// How long to wait before putting the text back
    static let delay: TimeInterval = 0.15
    /// iOS may still report the emptied field for a moment after the text was put back. That is not a second time
    static let settling: TimeInterval = 0.5

    private var step = Step.none

    /// The text is out of the field, and is to come back unless the keyboard closes first
    var isWaiting: Bool { step == .waiting }

    /// The field is empty although there is composing text. `mayRestore`: the setting is on, and it is the search field typed in
    mutating func fieldWasEmptied(mayRestore: Bool, now: Date = Date()) -> Action {
        guard mayRestore else { return .discard }
        switch step {
        case .none:
            step = .waiting
            return .wait(Self.delay)
        case .waiting:
            return .none
        case .restored(let date):
            return now.timeIntervalSince(date) < Self.settling ? .wait(Self.settling) : .discard
        }
    }

    /// The text is back in the field (also when a key pressed while waiting put it there)
    mutating func restored(now: Date = Date()) {
        step = .restored(at: now)
    }

    /// The composition ended, or the field turned out not to be empty
    mutating func reset() {
        step = .none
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
