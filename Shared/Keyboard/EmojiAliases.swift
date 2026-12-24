import Foundation

/// A name the user gave to an emoji. Typing ":name" offers the emoji, like the names that come with the keyboard (EmojiNames)
struct EmojiAlias: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Without the ":"
    var name: String
    var emoji: String

    func isSameAlias(as other: EmojiAlias) -> Bool {
        name == other.name && emoji == other.emoji
    }
}

/// The rules of the emoji aliases. Independent of both the screen and the keyboard, so it can be unit tested
enum EmojiAliases {
    static let maxCount = 500
    /// The keyboard shows no emoji until two characters have been typed after ":"
    static let minNameLength = 2
    static let maxNameLength = 50

    enum ValidationError: LocalizedError, Equatable {
        case notOneEmoji
        case nameTooShort
        case nameTooLong
        case nameCharacters
        case nameStartsWithDigit
        case duplicate
        case tooMany

        var errorDescription: String? {
            switch self {
            case .notOneEmoji: "絵文字を1つだけ入れてください。"
            case .nameTooShort: "別名は\(EmojiAliases.minNameLength)文字以上で入れてください。"
            case .nameTooLong: "別名は\(EmojiAliases.maxNameLength)文字までです。"
            case .nameCharacters: "別名に使えるのは、英字・数字と「_」「-」「+」です。"
            case .nameStartsWithDigit: "別名の最初の文字に数字は使えません（「12:30」のような時刻と区別するためです）。"
            case .duplicate: "同じ絵文字と別名が、もう登録されています。"
            case .tooMany: "登録できるのは\(EmojiAliases.maxCount)個までです。"
            }
        }
    }

    /// Whether the character can be part of a name typed after ":" (letters are compared in lowercase)
    static func isNameCharacter(_ scalar: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) || scalar == "_" || scalar == "+" || scalar == "-"
    }

    static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("0"..."9").contains(scalar)
    }

    /// Trim surrounding whitespace, make full-width letters half-width, lowercase, and drop the ":" around it (":ok:" → "ok")
    static func normalizedName(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let halfWidth = trimmed.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? trimmed
        return halfWidth.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ":"))
    }

    static func normalizedEmoji(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Exactly one emoji. Digits and the like count as emoji in Unicode, so a character that is shown as text
    /// unless told otherwise needs a mark that makes it an emoji (variation selector 16 or a skin tone)
    static func isOneEmoji(_ text: String) -> Bool {
        guard text.count == 1, let first = text.unicodeScalars.first, first.properties.isEmoji else { return false }
        return first.properties.isEmojiPresentation
            || text.unicodeScalars.contains { $0.value == 0xFE0F || $0.properties.isEmojiModifier }
    }

    /// Validate after normalizing (does not check duplicates or count)
    static func check(name: String, emoji: String) -> ValidationError? {
        if !isOneEmoji(emoji) { return .notOneEmoji }
        if !name.unicodeScalars.allSatisfy(isNameCharacter) { return .nameCharacters }
        if name.count < minNameLength { return .nameTooShort }
        if name.count > maxNameLength { return .nameTooLong }
        if name.unicodeScalars.first.map(isDigit) == true { return .nameStartsWithDigit }
        return nil
    }

    /// Turn the input into the form to register.
    /// editingID: the ID of the alias being edited (not treated as a duplicate of itself; nil when adding a new one)
    static func validate(
        name rawName: String, emoji rawEmoji: String, existing: [EmojiAlias], editingID: UUID? = nil
    ) -> Result<EmojiAlias, ValidationError> {
        let alias = EmojiAlias(id: editingID ?? UUID(), name: normalizedName(rawName), emoji: normalizedEmoji(rawEmoji))
        if let error = check(name: alias.name, emoji: alias.emoji) {
            return .failure(error)
        }
        let others = existing.filter { $0.id != editingID }
        if others.contains(where: { $0.isSameAlias(as: alias) }) {
            return .failure(.duplicate)
        }
        if editingID == nil, others.count >= maxCount {
            return .failure(.tooMany)
        }
        return .success(alias)
    }

    /// The current list followed by only the valid aliases not already in it (up to the limit). Also returns the number added
    static func merged(_ incoming: [EmojiAlias], into existing: [EmojiAlias]) -> (aliases: [EmojiAlias], added: Int) {
        var result = existing
        for alias in incoming {
            if case .success(let valid) = validate(name: alias.name, emoji: alias.emoji, existing: result) {
                result.append(valid)
            }
        }
        return (result, result.count - existing.count)
    }
}

/// Where the emoji aliases are saved (edited in the app and read by the keyboard extension; App Group UserDefaults)
enum EmojiAliasStore {
    private static let storage = KanariaStorage(prefix: "keyboard")
    private static let key = "emojiAliases"

    static func load() -> [EmojiAlias] { storage.decode([EmojiAlias].self, key) ?? [] }
    static func save(_ aliases: [EmojiAlias]) { storage.encode(aliases, key) }
}
