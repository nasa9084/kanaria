/// A key press, apart from how the Mac tells about it
public enum Key: Equatable, Sendable {
    case character(Character)
    case space, enter, escape, tab
    case backspace, delete
    case left, right, up, down, home, end, pageUp, pageDown
    /// The keys on both sides of the space bar of a Japanese keyboard
    case kana, eisu
    /// F6 to F10, and the control keys that do the same
    case convert(to: Form)

    public enum Form: Sendable {
        case hiragana, katakana, halfWidthKatakana, fullWidthLetters, halfWidthLetters
    }
}
