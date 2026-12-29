import SwiftUI

enum EmojiCategory: CaseIterable {
    case recent
    case smileys
    case animals
    case food
    case activities
    case travel
    case objects
    case symbols
    case flags

    var title: String {
        switch self {
        case .recent: "最近使った項目"
        case .smileys: "スマイリーと人々"
        case .animals: "動物と自然"
        case .food: "食べ物と飲み物"
        case .activities: "アクティビティ"
        case .travel: "旅行と場所"
        case .objects: "物"
        case .symbols: "記号"
        case .flags: "旗"
        }
    }

    /// SF Symbols name shown on the tab
    var symbol: String {
        switch self {
        case .recent: "clock"
        case .smileys: "face.smiling"
        case .animals: "pawprint"
        case .food: "fork.knife"
        case .activities: "soccerball"
        case .travel: "car"
        case .objects: "lightbulb"
        case .symbols: "number"
        case .flags: "flag"
        }
    }

    fileprivate var data: String {
        switch self {
        case .recent: ""
        case .smileys: EmojiData.smileys
        case .animals: EmojiData.animals
        case .food: EmojiData.food
        case .activities: EmojiData.activities
        case .travel: EmojiData.travel
        case .objects: EmojiData.objects
        case .symbols: EmojiData.symbols
        case .flags: EmojiData.flags
        }
    }
}

/// State of the emoji list (the selected category and recently used emoji)
final class EmojiModel: ObservableObject {
    @Published private(set) var category: EmojiCategory = .smileys
    @Published private(set) var emojis: [String] = []

    private static let recentsKey = "keyboard.recentEmoji"
    private static let maxRecents = 32

    private var recents = UserDefaults.standard.stringArray(forKey: recentsKey) ?? []
    /// Emoji that can be displayed on this iOS (checked and remembered when a category is opened)
    private var supported: [EmojiCategory: [String]] = [:]

    /// Drop the results of the displayability check (when memory is low or the keyboard is closed)
    func releaseCache() {
        supported = [:]
        if !emojis.isEmpty {
            emojis = []
        }
    }

    /// Open the list. If there are recently used emoji, start from there
    func open() {
        select(recents.isEmpty ? .smileys : .recent)
    }

    func select(_ category: EmojiCategory) {
        self.category = category
        emojis = category == .recent ? recents : supportedEmojis(in: category)
    }

    /// Remember the emoji that was used. Leave the displayed order as is so that the pressed emoji does not move
    func record(_ emoji: String) {
        recents.removeAll { $0 == emoji }
        recents.insert(emoji, at: 0)
        recents = Array(recents.prefix(Self.maxRecents))
        UserDefaults.standard.set(recents, forKey: Self.recentsKey)
    }

    private func supportedEmojis(in category: EmojiCategory) -> [String] {
        if let cached = supported[category] {
            return cached
        }
        let all = category.data.split(separator: " ").map(String.init)
        let filtered = all.filter(Self.isSupported)
        // If the check fails and filters out everything, show the list unfiltered
        let result = filtered.isEmpty ? all : filtered
        supported[category] = result
        return result
    }
}
