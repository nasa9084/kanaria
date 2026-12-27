import Conversion
import CoreText
import Foundation

/// Leaves out candidates that iOS has no font for, which it shows as a box with a question mark.
/// The engines' dictionaries list the hentaigana (old forms of kana: 𛃭 for ゆ), and iOS cannot show them
struct MissingGlyphs {
    /// Kana Supplement, Kana Extended-A and Small Kana Extension. Other characters are not looked up
    private static let block: ClosedRange<UInt32> = 0x1B000...0x1B16F

    private let font = CTFontCreateWithName("HiraginoSans-W3" as CFString, 17, nil)
    /// What was looked up so far (looking for a font is slow, and ゆ is typed often)
    private var isMissing: [Unicode.Scalar: Bool] = [:]

    mutating func removed(from candidates: [ConversionCandidate]) -> [ConversionCandidate] {
        candidates.filter { !hasMissingGlyph($0.text) }
    }

    mutating func hasMissingGlyph(_ text: String) -> Bool {
        for scalar in text.unicodeScalars where Self.block.contains(scalar.value) {
            if let known = isMissing[scalar] {
                if known { return true }
                continue
            }
            let missing = Self.isMissing(scalar, font: font)
            isMissing[scalar] = missing
            if missing { return true }
        }
        return false
    }

    /// iOS picks the font "LastResort", which has only the box, when no other font has the character
    static func isMissing(_ scalar: Unicode.Scalar, font: CTFont) -> Bool {
        let text = String(scalar) as CFString
        let found = CTFontCreateForString(font, text, CFRange(location: 0, length: CFStringGetLength(text)))
        return CTFontCopyPostScriptName(found) as String == "LastResort"
    }
}
