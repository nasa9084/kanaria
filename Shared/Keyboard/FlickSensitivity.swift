import Foundation

/// How far the finger must move before a press on a character key counts as a flick, for all keys and per key.
/// The app shows the keys as a picture (FlickSensitivityKeysView) and the keyboard looks the setting up by the same key IDs
enum FlickSensitivity {
    /// The distance (pt) used when nothing is set (the value FlickKey had before this setting existed)
    static let defaultDistance: Double = 16
    /// The range the slider allows. Values outside it are not saved or imported
    static let range: ClosedRange<Double> = 8...40
    static let step: Double = 2

    /// The delete key (on every page and in the emoji list): its flick deletes to the start or end of the line.
    /// It does not follow the setting for all keys: deleting a line by mistake costs more than a wrong character,
    /// so it keeps its own, longer default unless set on its own
    static let deleteKeyID = "delete"
    static let deleteDefaultDistance: Double = 32
    static let deleteRange: ClosedRange<Double> = 16...64
    static let deleteStep: Double = 4

    /// The slider's range, step and default for a key (the delete key has its own)
    static func range(for keyID: String?) -> ClosedRange<Double> {
        keyID == deleteKeyID ? deleteRange : range
    }

    static func step(for keyID: String?) -> Double {
        keyID == deleteKeyID ? deleteStep : step
    }

    static func defaultDistance(for keyID: String?) -> Double {
        keyID == deleteKeyID ? deleteDefaultDistance : defaultDistance
    }

    /// The keyboard pages that have flick keys. The raw value is the first part of the key ID, so do not rename
    enum Page: String, CaseIterable {
        case kana
        case english
        case number
        case qwerty

        var title: String {
            switch self {
            case .kana: "かな"
            case .english: "英字"
            case .number: "数字"
            case .qwerty: "QWERTY"
            }
        }
    }

    /// A key's ID: the page and the key's center character, lowercase ("kana/あ", "english/a", "qwerty/q").
    /// Shift does not change it, so an uppercase key shares the setting of its lowercase key
    static func keyID(page: Page, center: String) -> String {
        "\(page.rawValue)/\(center.lowercased())"
    }

    /// A key in the picture of the settings screen. id is nil for a key that does not flick (shown, but cannot be chosen)
    struct Key: Hashable {
        let id: String?
        let title: String
    }

    /// The keys of a page in rows, as on the keyboard (function keys at the sides are left out)
    static func rows(of page: Page) -> [[Key]] {
        func row(_ keys: [[String]], titles: ([String]) -> String = { $0[0] }) -> [Key] {
            keys.map { Key(id: keyID(page: page, center: $0[0]), title: titles($0)) }
        }
        func key(_ labels: [String], _ title: String) -> Key {
            Key(id: keyID(page: page, center: labels[0]), title: title)
        }
        switch page {
        case .kana:
            return KanaTable.kanaRows.map { row($0) } + [[
                key(KanaTable.modifier, KanaTable.modifier[0]),
                key(KanaTable.wa, "わ"),
                key(KanaTable.punctuation, "、。?!"),
            ]]
        case .english:
            return KanaTable.englishRows.map { row($0, titles: { $0.joined() }) } + [[
                Key(id: nil, title: "⇧"),
                key(KanaTable.quotes, "'\"()"),
                key(KanaTable.englishPunctuation, ".,?!"),
            ]]
        case .number:
            return KanaTable.numberRows.map { row($0) } + [[
                key(KanaTable.brackets, "()[]"),
                key(KanaTable.zero, "0"),
                key(KanaTable.dots, ".,-/"),
            ]]
        case .qwerty:
            // The letters flick when turned on (up for uppercase, down on the top row for digits) or given symbols (FlickSymbols)
            func letters(_ row: String) -> [Key] {
                row.map { Key(id: keyID(page: page, center: String($0)), title: String($0)) }
            }
            return [
                letters("qwertyuiop"),
                letters("asdfghjkl") + [Key(id: keyID(page: page, center: "."), title: ".")],
                letters("zxcvbnm"),
            ]
        }
    }

    /// The delete key is the same key on every page, so it shares one setting
    static let deleteKey = Key(id: deleteKeyID, title: "⌫ 削除")

    /// The rows of the picture: the page's keys, then the delete key
    static func pictureRows(of page: Page) -> [[Key]] {
        rows(of: page) + [[deleteKey]]
    }

    /// Every key ID that can have its own setting
    static let allKeyIDs: Set<String> = Set(Page.allCases.flatMap { pictureRows(of: $0).flatMap { $0.compactMap(\.id) } })

    /// Round to the slider's step and keep within the range (of the key's own, for the delete key)
    static func clamped(_ distance: Double, for keyID: String? = nil) -> Double {
        let range = range(for: keyID)
        let step = step(for: keyID)
        return min(max((distance / step).rounded() * step, range.lowerBound), range.upperBound)
    }

    /// Within the range and on a step of the slider
    static func isValid(_ distance: Double, for keyID: String? = nil) -> Bool {
        range(for: keyID).contains(distance) && clamped(distance, for: keyID) == distance
    }

    /// Words for a distance, shown next to the slider
    static func description(_ distance: Double, for keyID: String? = nil) -> String {
        let value = Int(distance)
        let normal = defaultDistance(for: keyID)
        if distance == normal {
            return "\(value)pt（ふつう）"
        }
        return distance < normal ? "\(value)pt（敏感）" : "\(value)pt（鈍め）"
    }
}

/// Telling a tap from a flick by how long the finger stayed on the key.
/// A tap is short, so a press let go within the set time counts as a tap even when the finger slipped a little past the
/// flick distance. This lets a sensitive flick distance (for fast flicks) live with a finger that slips while tapping
enum QuickTap {
    /// The time (ms) used when nothing is set: 0, off (the keyboard judged by distance alone before this setting existed)
    static let defaultTime: Double = 0
    /// The range the slider allows (0: off). Values outside it are not saved or imported
    static let range: ClosedRange<Double> = 0...200
    static let step: Double = 10
    /// How much further than the flick distance a quick press may move and still count as a tap.
    /// Kept small so that a short, fast flick still flicks (the same margin as a cancelled flick's, KeyTouchView.cancelledFlickDistance)
    static let extraDistance: Double = 8

    /// The distance that counts as a flick for a press that has lasted `elapsed` seconds so far
    static func flickDistance(_ distance: Double, elapsed: TimeInterval, time: Double) -> Double {
        time > 0 && elapsed * 1000 < time ? distance + extraDistance : distance
    }

    /// Round to the slider's step and keep within the range
    static func clamped(_ time: Double) -> Double {
        min(max((time / step).rounded() * step, range.lowerBound), range.upperBound)
    }

    /// Within the range and on a step of the slider
    static func isValid(_ time: Double) -> Bool {
        range.contains(time) && clamped(time) == time
    }

    /// Words for a time, shown next to the slider
    static func description(_ time: Double) -> String {
        time == 0 ? "使わない" : String(format: "%.2f秒", time / 1000)
    }
}
