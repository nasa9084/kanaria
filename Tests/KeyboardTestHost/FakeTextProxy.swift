import UIKit

/// A text field for tests. It imitates, on a string, the operations the keyboard performs on an iOS text field
/// (entering text, deleting, showing composing text)
final class FakeTextProxy: NSObject, UITextDocumentProxy, ObservableObject {
    /// Committed text before the cursor
    @Published private(set) var before = ""
    /// Text after the cursor
    @Published private(set) var after = ""
    /// Composing (underlined) text
    @Published private(set) var marked = ""

    var committed: String { before + after }

    /// What the field says it is for (a password and so on)
    var textContentType: UITextContentType! = nil
    var keyboardType: UIKeyboardType = .default

    /// Mimics a field in the middle of an autocompletion rewrite (e.g. the Firefox address bar):
    /// the field has text (hasText stays true), but the text before and after the cursor is momentarily empty
    var hidesContextDuringCompletion = false

    func reset(before: String = "", after: String = "") {
        self.before = before
        self.after = after
        marked = ""
        markedCaret = nil
        selection = ""
    }

    /// The app side empties the field (for example, when sent in LINE). The composing text is erased with it
    func clearByHostApp() {
        hidesContextDuringCompletion = false
        before = ""
        after = ""
        marked = ""
        markedCaret = nil
    }

    /// The app sets the field's text again, to the same: the composing text stays in it, confirmed
    func rewriteByHostApp() {
        before += marked
        marked = ""
        markedCaret = nil
    }

    /// The text of a field that the user left
    struct Field {
        var before = "", after = "", marked = ""
    }

    /// Between two fields: nothing can be read, and what is sent reaches the field being entered
    private var isBetweenFields = false
    private var unmarksOnEntering = false

    /// The user moves to another field. iOS leaves the composing text unconfirmed in the one left behind
    func leaveField() -> Field {
        let field = Field(before: before, after: after, marked: marked)
        reset()
        isBetweenFields = true
        unmarksOnEntering = false
        return field
    }

    /// The field moved to is connected. iOS deletes unconfirmed text it finds there, unless it was confirmed by then
    func enter(_ field: Field) {
        isBetweenFields = false
        documentIdentifier = UUID()
        reset(before: field.before, after: field.after)
        if unmarksOnEntering { before += field.marked }
    }

    // MARK: - UITextDocumentProxy

    /// The cursor inside the composing text after the user tapped there (characters of the composing text before it).
    /// nil: the cursor is at the end of the composing text
    private(set) var markedCaret: Int?

    /// The user taps inside the composing text: the field keeps the composing text and moves its cursor there
    func tapInMarkedText(at position: Int) {
        markedCaret = min(max(position, 0), marked.count)
    }

    /// As in iOS, the composing text is not part of the text around the cursor (only after tapInMarkedText)
    var documentContextBeforeInput: String? {
        hidesContextDuringCompletion ? "" : before + String(marked.prefix(markedCaret ?? 0))
    }
    var documentContextAfterInput: String? {
        hidesContextDuringCompletion ? "" : String(marked.dropFirst(markedCaret ?? marked.count)) + after
    }
    /// Selected text (it sits right after the cursor, and entering text replaces it, as in a text field)
    var selection = ""
    var selectedText: String? { selection.isEmpty ? nil : selection }
    var documentInputMode: UITextInputMode? { nil }
    var documentIdentifier = UUID()

    /// As in a real text field, the amounts to move are counted in UTF-16 units (an emoji counts as 2 or more for one character)
    func adjustTextPosition(byCharacterOffset offset: Int) {
        var remaining = abs(offset)
        if offset < 0 {
            while let character = before.last, remaining >= character.utf16.count {
                remaining -= character.utf16.count
                after.insert(before.removeLast(), at: after.startIndex)
            }
        } else {
            while let character = after.first, remaining >= character.utf16.count {
                remaining -= character.utf16.count
                before.append(after.removeFirst())
            }
        }
    }

    func setMarkedText(_ markedText: String, selectedRange: NSRange) {
        marked = markedText
        markedCaret = nil
    }

    func unmarkText() {
        if isBetweenFields { unmarksOnEntering = true }
        before += marked
        marked = ""
        markedCaret = nil
    }

    // MARK: - UIKeyInput

    var hasText: Bool { !before.isEmpty || !marked.isEmpty || !after.isEmpty }

    /// If there is composing text, replace it (same as an iOS text field)
    func insertText(_ text: String) {
        marked = ""
        markedCaret = nil
        selection = ""
        before += text
    }

    func deleteBackward() {
        if !marked.isEmpty {
            markedCaret = nil
            marked.removeLast()
        } else if !before.isEmpty {
            before.removeLast()
        }
    }
}
