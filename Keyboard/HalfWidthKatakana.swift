import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary

/// Half-width katakana candidates ("いいはなしだなー" → "ｲｲﾊﾅｼﾀﾞﾅｰ"), added after the engine's candidates whichever engine is used.
///
/// - Offered only when every character of the reading has a half-width form (kana, "ー", "、" "。" "「」" "・").
///   A reading with letters or digits ("かn" while typing romaji) gets none
/// - Placed right after the full-width katakana candidate of the whole reading, so it never comes first.
///   If the engine did not give that candidate, it goes at the end
/// - It covers the whole reading and is not learned (it stays at the back however often it is chosen)
enum HalfWidthKatakana {
    /// The half-width form of the reading, or nil if a character has none (or there is no kana at all)
    static func convert(_ reading: String) -> String? {
        var result = ""
        var hasKana = false
        for scalar in reading.unicodeScalars {
            let katakana = toKatakana(scalar)
            guard let half = table[katakana] else { return nil }
            if katakana.value != 0x30FC, !punctuation.contains(katakana) {
                hasKana = true
            }
            result += half
        }
        return hasKana ? result : nil
    }

    /// The candidates with the half-width katakana one added (unchanged if the reading has no half-width form)
    static func adding(to candidates: [ConversionCandidate], reading: String) -> [ConversionCandidate] {
        guard let half = convert(reading), !candidates.contains(where: { $0.text == half }) else { return candidates }
        let candidate = ConversionCandidate(
            text: half,
            composingCount: .surfaceCount(reading.count),
            source: .halfWidthKatakana
        )
        var result = candidates
        let fullWidth = String(String.UnicodeScalarView(reading.unicodeScalars.map(toKatakana)))
        if let index = result.firstIndex(where: { $0.text == fullWidth }) {
            result.insert(candidate, at: index + 1)
        } else {
            result.append(candidate)
        }
        return result
    }

    /// Hiragana to katakana ("ゔ" too); anything else as it is
    private static func toKatakana(_ scalar: Unicode.Scalar) -> Unicode.Scalar {
        switch scalar.value {
        case 0x3041...0x3096, 0x309D...0x309E:
            return Unicode.Scalar(scalar.value + 0x60) ?? scalar
        default:
            return scalar
        }
    }

    private static let punctuation: Set<Unicode.Scalar> = ["。", "「", "」", "、", "・", "゛", "゜"]

    /// Full-width katakana (and the marks that have a half-width form) to half width.
    /// Voiced and semi-voiced kana become the base kana followed by "ﾞ" or "ﾟ".
    /// Kana with no half-width form ("ヰ" "ヱ" "ヮ" "ヵ" "ヶ") are not in it
    private static let table: [Unicode.Scalar: String] = {
        var table: [Unicode.Scalar: String] = [:]
        let plain = Array("ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン".unicodeScalars)
        for (offset, scalar) in plain.enumerated() {
            table[scalar] = String(Character(Unicode.Scalar(0xFF66 + UInt32(offset))!))
        }
        for (full, half) in zip("。「」、・".unicodeScalars, "｡｢｣､･".unicodeScalars) {
            table[full] = String(Character(half))
        }
        table["゛"] = "ﾞ"
        table["゜"] = "ﾟ"
        let voiced = Array("ガギグゲゴザジズゼゾダヂヅデドバビブベボ".unicodeScalars)
        let voicedBase = Array("カキクケコサシスセソタチツテトハヒフヘホ".unicodeScalars)
        for (full, base) in zip(voiced, voicedBase) {
            table[full] = table[base]! + "ﾞ"
        }
        for (full, base) in zip("パピプペポ".unicodeScalars, "ハヒフヘホ".unicodeScalars) {
            table[full] = table[base]! + "ﾟ"
        }
        table["ヴ"] = "ｳﾞ"
        table["ヷ"] = "ﾜﾞ"
        table["ヺ"] = "ｦﾞ"
        return table
    }()
}
