import Foundation

/// Whether a candidate needs a "全角" mark: it has a full-width character that looks almost the same as a half-width one
/// (full-width letters, digits and symbols such as "Ａ" "１" "！" "～", the full-width space, and "￥" "￠" and so on).
/// Without the mark, "1" and "１" or "~" and "～" side by side in the candidates are hard to tell apart (like the [全] of the iOS keyboard).
/// Characters that only exist as full width (kana, kanji, "、" "。" "〜" "「」") do not count.
/// Only a candidate made of such characters alone ("１" "！" "ＡＢＣ") gets the mark: in a sentence or with kana or kanji ("１個" "ＡＢＣ順")
/// it reads as a full-width candidate anyway, and the mark would only be noise
enum FullWidthMark {
    static let label = "全角"

    static func needsMark(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy(isLookalike)
    }

    /// A full-width character that has a half-width counterpart of almost the same shape
    static func isLookalike(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0xFF01...0xFF5E: // Full-width forms of ASCII "！" to "～" (letters, digits, symbols)
            return true
        case 0xFFE0...0xFFE6: // "￠" "￡" "￢" "￣" "￤" "￥" "￦"
            return true
        case 0x3000: // Full-width space
            return true
        default:
            return false
        }
    }
}
