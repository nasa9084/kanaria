import Foundation

/// The last text committed, while it may still be deleted right away: a sign that it was not what the user wanted
struct RecentCommit {
    /// Deleting later than this is editing, not a sign that the conversion was wrong
    static let deletionWindow: TimeInterval = 60

    let text: String
    let date: Date
    /// How many of its characters were deleted
    private(set) var deleted = 0

    init(text: String, date: Date = Date()) {
        self.text = text
        self.date = date
    }

    var isDeleted: Bool { deleted >= text.count }

    /// A character (toLineStart: everything up to the start of the line) is about to be deleted.
    /// Returns whether it is one of this text. textBefore: the text before the cursor
    mutating func noteDeletion(toLineStart: Bool, textBefore: String, at now: Date = Date()) -> Bool {
        let left = text.count - deleted
        // Still deleting this commit's text? While the key repeats, iOS can be a few characters behind with the text
        guard left > 0, now.timeIntervalSince(date) <= Self.deletionWindow,
              (left...text.count).contains(where: { textBefore.hasSuffix(text.prefix($0)) })
        else { return false }
        deleted = toLineStart ? text.count : deleted + 1
        return true
    }
}
