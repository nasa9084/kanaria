import Foundation

/// Looks for what goes wrong only on a real iPhone (in split view, among others) while Kanaria Dev is used as usual.
/// Something wrong for a moment is normal while iOS moves the keyboard, so it counts only when it is still so a little later
struct KeyboardSelfCheck {
    enum Problem: String, CaseIterable {
        case empty = "キーがない"
        case height = "高さが違う"
        case field = "入力中なのに欄が空"
    }

    /// Between something happening and looking, and between looking and looking again
    static let wait: TimeInterval = 1
    /// An empty flick keyboard has none, and the smallest page of keys has more than this
    static let minimumKeys = 10

    private var suspected: Set<Problem> = []
    /// Said once each time the keyboard is shown
    private var reported: Set<Problem> = []

    mutating func keyboardShown() {
        suspected = []
        reported = []
    }

    static func problems(_ snapshot: KeyboardSnapshot) -> Set<Problem> {
        guard snapshot.isOnScreen, snapshot.width > 0, snapshot.height > 0 else { return [] }
        var problems: Set<Problem> = []
        if !snapshot.isCovered, snapshot.keyCount < minimumKeys { problems.insert(.empty) }
        if abs(snapshot.height - snapshot.wantedHeight) > 1 { problems.insert(.height) }
        // Whether the text itself is there cannot be told: iOS usually leaves it out of what is around the cursor
        if let composition = snapshot.composition, composition.fieldLength == 0, !composition.fieldHasText { problems.insert(.field) }
        return problems
    }

    /// The problems to report now, and whether to look again
    mutating func look(at snapshot: KeyboardSnapshot) -> (problems: [Problem], looksAgain: Bool) {
        let found = Self.problems(snapshot).subtracting(reported)
        let confirmed = found.intersection(suspected)
        reported.formUnion(confirmed)
        suspected = found.subtracting(confirmed)
        return (Problem.allCases.filter(confirmed.contains), !suspected.isEmpty)
    }

    static func describe(_ problem: Problem, _ snapshot: KeyboardSnapshot) -> String {
        let field = snapshot.composition.map { "、入力中\($0.length)文字、欄の文字\($0.fieldLength)文字" } ?? ""
        return "\(problem.rawValue)（キー\(snapshot.keyCount)個、\(Int(snapshot.width))×\(Int(snapshot.height))pt、高さの指定は\(Int(snapshot.wantedHeight))pt\(field)）"
    }
}
