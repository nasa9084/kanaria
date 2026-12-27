import Foundation

/// The main new features of a version, introduced once when the app is first opened after an update.
/// Only versions with something big are listed here; an update to any other version shows nothing.
/// Every change is in CHANGELOG.md, which the introduction links to
struct WhatsNew: Identifiable, Equatable {
    struct Feature: Equatable {
        /// SF Symbols name
        let symbol: String
        let title: String
        let detail: String
    }

    let version: String
    let features: [Feature]

    var id: String { version }

    /// Newest first
    static let all: [WhatsNew] = [
        WhatsNew(version: "1.5", features: [
            Feature(
                symbol: "character.cursor.ibeam", title: "新しい変換エンジン「Syrinx」",
                detail: "設定の「変換エンジン」で選べます。選ぶまでは、今の変換エンジンのままです。"
            ),
        ]),
    ]

    // MARK: - Which one to show

    /// In the app's own defaults, not the App Group: the version whose new features need no introduction any more
    static let seenVersionKey = "whatsNewSeenVersion"

    /// The newest introduction the user has not seen, or nil.
    /// Without a seen version, it is either a new user, to whom everything is new, or an update from a version before this
    /// existed. Only the latter has the keyboard added already
    static func unseen(in all: [WhatsNew] = all, seen: String?, current: String, isKeyboardAdded: Bool) -> WhatsNew? {
        if seen == nil, !isKeyboardAdded { return nil }
        return all.first { candidate in
            isNewer(candidate.version, than: seen ?? "0") && !isNewer(candidate.version, than: current)
        }
    }

    static func markSeen(current: String, in defaults: UserDefaults = .standard) {
        defaults.set(current, forKey: seenVersionKey)
    }

    private static func isNewer(_ version: String, than other: String) -> Bool {
        version.compare(other, options: .numeric) == .orderedDescending
    }
}
