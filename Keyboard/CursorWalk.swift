import Foundation

/// Converts characters to go into the amounts UITextDocumentProxy.adjustTextPosition moves by, which are UTF-16 units: an emoji
/// is one character but two units or more.
///
/// The text around the cursor is read once, and the walk keeps track of where it is by itself: what the proxy says is late
/// after the cursor moved, and a swipe moves it many times in a row
struct CursorWalk {
    /// The characters on each side, the nearest to the cursor last
    private var before: [Character]
    private var after: [Character]

    init(before: String?, after: String?) {
        self.before = Array(before ?? "")
        self.after = Array((after ?? "").reversed())
    }

    /// Whether the text on that side is known. iOS only gives the text near the cursor, so at its end there may be more
    func knows(_ characters: Int) -> Bool {
        (characters < 0 ? before : after).count >= abs(characters)
    }

    /// The amount to move by for this many characters (left is negative). One unit for each character that is not known
    mutating func move(_ characters: Int) -> Int {
        var units = 0
        for _ in 0..<abs(characters) {
            if characters < 0 {
                let character = before.popLast()
                if let character { after.append(character) }
                units -= character?.utf16.count ?? 1
            } else {
                let character = after.popLast()
                if let character { before.append(character) }
                units += character?.utf16.count ?? 1
            }
        }
        return units
    }
}
