import Carbon
import Cocoa
import Composition

/// Reads a key press of the Mac
enum KeyMap {
    /// nil when it is no key for typing
    static func key(for event: NSEvent) -> Key? {
        if event.modifierFlags.contains(.control) { return controlKey(for: event) }
        switch Int(event.keyCode) {
        case kVK_Space: return .space
        case kVK_Return, kVK_ANSI_KeypadEnter: return .enter
        case kVK_Escape: return .escape
        case kVK_Tab: return .tab
        case kVK_Delete: return .backspace
        case kVK_ForwardDelete: return .delete
        case kVK_LeftArrow: return .left
        case kVK_RightArrow: return .right
        case kVK_UpArrow: return .up
        case kVK_DownArrow: return .down
        case kVK_Home: return .home
        case kVK_End: return .end
        case kVK_PageUp: return .pageUp
        case kVK_PageDown: return .pageDown
        case kVK_JIS_Kana: return .kana
        case kVK_JIS_Eisu: return .eisu
        case kVK_F6: return .convert(to: .hiragana)
        case kVK_F7: return .convert(to: .katakana)
        case kVK_F8: return .convert(to: .halfWidthKatakana)
        case kVK_F9: return .convert(to: .fullWidthLetters)
        case kVK_F10: return .convert(to: .halfWidthLetters)
        default: break
        }
        guard let characters = event.characters, characters.count == 1, let character = characters.first,
            let scalar = character.unicodeScalars.first,
            // Not control characters, nor the ones that stand for the other function keys
            scalar.value > 0x20, scalar.value != 0x7F, !(0xF700...0xF8FF).contains(scalar.value)
        else { return nil }
        return .character(character)
    }

    /// The same keys as in the Mac's own Japanese input
    private static func controlKey(for event: NSEvent) -> Key? {
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "j": .convert(to: .hiragana)
        case "k": .convert(to: .katakana)
        case ";": .convert(to: .halfWidthKatakana)
        case "l": .convert(to: .fullWidthLetters)
        case "'", ":": .convert(to: .halfWidthLetters)
        case "h": .backspace
        case "d": .delete
        case "m": .enter
        case "g": .escape
        case "b": .left
        case "f": .right
        case "p": .up
        case "n": .down
        case "a": .home
        case "e": .end
        default: nil
        }
    }

    /// Control-I and -O make a phrase shorter and longer, like the arrows with shift
    static func resizingKey(for event: NSEvent) -> Key? {
        guard event.modifierFlags.contains(.control) else { return nil }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "i": return .left
        case "o": return .right
        default: return nil
        }
    }
}
