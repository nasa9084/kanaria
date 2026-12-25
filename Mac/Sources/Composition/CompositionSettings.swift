/// What the user can choose about typing
public struct CompositionSettings: Codable, Equatable, Sendable {
    public enum Comma: String, Codable, CaseIterable, Sendable {
        case ideographic = "、"
        case fullWidth = "，"
    }

    public enum Period: String, Codable, CaseIterable, Sendable {
        case ideographic = "。"
        case fullWidth = "．"
    }

    public var comma = Comma.ideographic
    public var period = Period.ideographic
    /// Digits typed with kana
    public var usesFullWidthDigits = false
    /// ！ and （ rather than ! and (
    public var usesFullWidthSymbols = true
    /// The space bar with nothing being typed. Shift gives the other one
    public var usesFullWidthSpace = true
    /// Show the conversion while typing (ライブ変換)
    public var convertsWhileTyping = false
    /// Offer words that go on past what was typed
    public var predicts = true
    public var learns = true

    public init() {}

    public init(from decoder: any Decoder) throws {
        // Settings saved by another version may lack some
        let container = try decoder.container(keyedBy: CodingKeys.self)
        comma = (try? container.decode(Comma.self, forKey: .comma)) ?? comma
        period = (try? container.decode(Period.self, forKey: .period)) ?? period
        usesFullWidthDigits = (try? container.decode(Bool.self, forKey: .usesFullWidthDigits)) ?? usesFullWidthDigits
        usesFullWidthSymbols = (try? container.decode(Bool.self, forKey: .usesFullWidthSymbols)) ?? usesFullWidthSymbols
        usesFullWidthSpace = (try? container.decode(Bool.self, forKey: .usesFullWidthSpace)) ?? usesFullWidthSpace
        convertsWhileTyping = (try? container.decode(Bool.self, forKey: .convertsWhileTyping)) ?? convertsWhileTyping
        predicts = (try? container.decode(Bool.self, forKey: .predicts)) ?? predicts
        learns = (try? container.decode(Bool.self, forKey: .learns)) ?? learns
    }

    /// What a key other than a letter gives in kana
    func symbol(for character: Character) -> String {
        switch character {
        case ",": return comma.rawValue
        case ".": return period.rawValue
        case "-": return "ー"
        case "/": return "・"
        case "[": return "「"
        case "]": return "」"
        case "~": return "〜"
        case "0"..."9": return usesFullWidthDigits ? CharacterForms.fullWidth(String(character)) : String(character)
        default: return usesFullWidthSymbols ? CharacterForms.fullWidth(String(character)) : String(character)
        }
    }
}
