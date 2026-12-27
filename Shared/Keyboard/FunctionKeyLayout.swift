import Foundation

/// Where the function keys are: the left and right columns of the flick keyboard, and the bottom row of QWERTY.
/// Keys only trade places, so every key (above all the globe and delete) is always on the keyboard. The one exception
/// is the key that stops learning: it is on the keyboard only when put there, and then takes the place of another key
struct FunctionKeyLayout: Equatable {
    enum Board: String, CaseIterable, Identifiable {
        case flick, qwerty

        var id: String { rawValue }

        var title: String {
            switch self {
            case .flick: "フリック"
            case .qwerty: "QWERTY"
            }
        }

        /// The keys in their default places. Flick: the left column from the top, then the right column.
        /// QWERTY: the bottom row from the left
        var defaultKeys: [Key] {
            switch self {
            case .flick: [.dismiss, .cursorLeft, .switchTab, .globe, .delete, .cursorRight, .space, .enter]
            case .qwerty: [.switchTab, .globe, .dismiss, .space, .cursorLeft, .cursorRight, .enter]
            }
        }
    }

    /// The raw values are saved; do not change them
    enum Key: String {
        case dismiss
        case cursorLeft = "left"
        case cursorRight = "right"
        /// Kana → English → numbers (QWERTY: letters ⇄ numbers)
        case switchTab = "switch"
        case globe, delete, space, enter
        /// Stops learning for a while, and starts it again
        case learning

        /// The keys whose place the learning key can take. The keyboard can be used without them
        static let replaceable: [Key] = [.cursorLeft, .cursorRight, .dismiss]

        /// The key's name in the settings
        var title: String {
            switch self {
            case .dismiss: "閉じる"
            case .cursorLeft: "左の矢印"
            case .cursorRight: "右の矢印"
            case .switchTab: "文字の切り替え"
            case .globe: "地球儀"
            case .delete: "削除"
            case .space: "空白"
            case .enter: "改行"
            case .learning: "学習を止める"
            }
        }

        var isArrow: Bool { self == .cursorLeft || self == .cursorRight }
    }

    private var flick = Board.flick.defaultKeys
    private var qwerty = Board.qwerty.defaultKeys

    init() {}

    /// From saved or imported changes (`changes`). An arrangement that does not have each key exactly once is ignored
    init(changes: [String: [String]]) {
        for board in Board.allCases {
            let keys = (changes[board.rawValue] ?? []).compactMap(Key.init(rawValue:))
            if Self.isValid(keys, on: board) {
                self[board] = keys
            }
        }
    }

    /// Each key exactly once, with the learning key instead of one that can be left out
    private static func isValid(_ keys: [Key], on board: Board) -> Bool {
        let set = Set(keys), missing = Set(board.defaultKeys).subtracting(set)
        guard keys.count == board.defaultKeys.count, set.count == keys.count else { return false }
        return missing.isEmpty || (set.contains(.learning) && missing.isSubset(of: Key.replaceable))
    }

    /// The keys of a keyboard, in the order of Board.defaultKeys
    private(set) subscript(board: Board) -> [Key] {
        get {
            switch board {
            case .flick: flick
            case .qwerty: qwerty
            }
        }
        set {
            switch board {
            case .flick: flick = newValue
            case .qwerty: qwerty = newValue
            }
        }
    }

    /// What to save: only the keyboards whose keys are not in their default places
    var changes: [String: [String]] {
        var changes: [String: [String]] = [:]
        for board in Board.allCases where isChanged(board) {
            changes[board.rawValue] = self[board].map(\.rawValue)
        }
        return changes
    }

    func isChanged(_ board: Board) -> Bool { self[board] != board.defaultKeys }

    mutating func reset(_ board: Board) { self[board] = board.defaultKeys }

    /// The key that gave its place to the learning key (nil: the learning key is not on this keyboard)
    func replacedByLearning(on board: Board) -> Key? {
        board.defaultKeys.first { !self[board].contains($0) }
    }

    /// Put the learning key in the place of another key, or take it off (nil). The key it replaced so far comes back in its place
    mutating func replaceByLearning(_ key: Key?, on board: Board) {
        var keys = self[board]
        if let replaced = replacedByLearning(on: board), let index = keys.firstIndex(of: .learning) {
            keys[index] = replaced
        }
        if let key, Key.replaceable.contains(key), let index = keys.firstIndex(of: key) {
            keys[index] = .learning
        }
        self[board] = keys
    }

    mutating func swap(_ first: Key, _ second: Key, on board: Board) {
        var keys = self[board]
        guard let a = keys.firstIndex(of: first), let b = keys.firstIndex(of: second) else { return }
        keys.swapAt(a, b)
        self[board] = keys
    }

    /// Exchange the left and right sides (for the left hand). Doing it twice returns to the same arrangement.
    /// The arrows trade places once more, so that the one pointing left does not end up on the right
    mutating func mirror(_ board: Board) {
        switch board {
        case .flick:
            let (left, right) = (leftColumn, rightColumn)
            flick = right + left
            if left.contains(.cursorLeft) != left.contains(.cursorRight) {
                swap(.cursorLeft, .cursorRight, on: .flick)
            }
        case .qwerty:
            qwerty.reverse()
            swap(.cursorLeft, .cursorRight, on: .qwerty)
        }
    }

    // MARK: - Flick

    var leftColumn: [Key] { Array(flick.prefix(4)) }
    var rightColumn: [Key] { Array(flick.suffix(4)) }

    // MARK: - QWERTY

    /// The bottom row on a wide screen, where return is in the second row instead.
    /// While the dismiss key is in its usual place, it takes the end of the row that return leaves (also when mirrored);
    /// moved elsewhere, it stays where it was put
    var wideBottomRow: [Key] {
        var keys = qwerty
        if let enter = keys.firstIndex(of: .enter), let dismiss = keys.firstIndex(of: .dismiss),
           dismiss == 2 || (dismiss == 4 && enter == 0) {
            keys.swapAt(enter, dismiss)
        }
        keys.removeAll { $0 == .enter }
        return keys
    }

    /// The bottom row split for a keyboard with keys on both sides. Each half has a space key toward the middle.
    /// The row is split at the space key, but never with more than 3 other keys on one half, which would leave no room for it
    var halvedBottomRow: (left: [Key], right: [Key]) {
        let row = wideBottomRow
        let others = row.filter { $0 != .space }
        let count = min(max(row.firstIndex(of: .space) ?? 2, 2), 3)
        let left = Array(others.prefix(count)), right = Array(others.dropFirst(count))
        return (left + [.space], [.space] + right)
    }

    /// The keys of a row with neighboring arrows put together, as they are drawn as one unit
    static func groupingArrows(_ keys: [Key]) -> [[Key]] {
        keys.reduce(into: []) { groups, key in
            if key.isArrow, let last = groups.last?.last, last.isArrow {
                groups[groups.count - 1].append(key)
            } else {
                groups.append([key])
            }
        }
    }
}
