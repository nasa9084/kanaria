import Foundation

/// The form that readings are compared and registered in: hiragana
public enum KanaReading {
    /// Trims surrounding whitespace, converts half-width katakana to full-width, and katakana to hiragana
    public static func normalized(_ text: String) -> String {
        let fullWidth: String
        if text.unicodeScalars.allSatisfy({ isReadingCharacter($0) || (0x30A1...0x30F6).contains($0.value) }) {
            // Every candidate's reading passes here, and almost all are plain kana: only katakana is left to convert
            fullWidth = text
        } else {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            // Half-width katakana with a voiced mark also combines into one character
            fullWidth = trimmed.applyingTransform(.fullwidthToHalfwidth, reverse: true) ?? trimmed
        }
        var scalars = String.UnicodeScalarView()
        for scalar in fullWidth.unicodeScalars {
            // Katakana (ァ〜ヶ) to hiragana (ぁ〜ゖ)
            if (0x30A1...0x30F6).contains(scalar.value), let hiragana = Unicode.Scalar(scalar.value - 0x60) {
                scalars.append(hiragana)
            } else {
                scalars.append(scalar)
            }
        }
        return String(scalars)
    }

    /// Whether the character can be used in a reading. While composing (in a convertible state) on the keyboard, only hiragana and "ー" can be typed.
    /// Letters, digits, and symbols do not become composing text and are entered as is, so even as a reading they could not appear as conversion candidates
    public static func isReadingCharacter(_ scalar: Unicode.Scalar) -> Bool {
        (0x3041...0x3096).contains(scalar.value) || scalar == "ー"
    }
}
