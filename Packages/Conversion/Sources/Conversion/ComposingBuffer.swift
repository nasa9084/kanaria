/// The text being typed (kana not committed yet) and the cursor in it. Everything counts in Characters
public struct ComposingBuffer: Equatable, Sendable {
    public private(set) var text = ""
    /// How many characters are before the cursor
    public private(set) var cursor = 0

    public init() {}

    /// The text with the cursor at its end
    public init(_ text: String) {
        insert(text)
    }

    public var isEmpty: Bool { text.isEmpty }
    public var isAtStart: Bool { cursor == 0 }
    public var isAtEnd: Bool { cursor == text.count }
    public var textBeforeCursor: String { String(text.prefix(cursor)) }
    /// The part to convert: from the start to the cursor. All of it when nothing is before the cursor (the characters there were deleted)
    public var textToConvert: String { isAtStart ? text : textBeforeCursor }

    /// Inserts at the cursor, which ends up after what was inserted
    public mutating func insert(_ string: String) {
        let head = textBeforeCursor + string
        let tail = text.dropFirst(cursor)
        text = head + tail
        // A combining mark joins the character before it, so count again
        cursor = min(head.count, text.count)
    }

    /// Deletes up to `count` characters before the cursor
    public mutating func deleteBackward(_ count: Int = 1) {
        let kept = max(0, cursor - max(0, count))
        text = String(text.prefix(kept)) + text.dropFirst(cursor)
        cursor = kept
    }

    /// Moves the cursor, stopping at either end. Returns how far it moved
    @discardableResult
    public mutating func moveCursor(by offset: Int) -> Int {
        let target = min(max(0, cursor + offset), text.count)
        defer { cursor = target }
        return target - cursor
    }

    /// Removes the first `count` characters (committed). When nothing is left before the cursor, it goes to the end,
    /// so that all of the rest is converted next
    public mutating func removePrefix(_ count: Int) {
        let count = min(max(0, count), text.count)
        text.removeFirst(count)
        cursor = max(0, cursor - count)
        if cursor == 0 {
            cursor = text.count
        }
    }
}
