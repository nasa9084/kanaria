import Foundation

/// What the keyboard shows at one moment, for Kanaria Dev to check that nothing is wrong with it (KeyboardSelfCheck).
/// No typed text: only how long it is
struct KeyboardSnapshot: Equatable {
    /// In a window that is not hidden
    var isOnScreen = true
    var width: Double
    var height: Double
    /// The height we asked iOS for
    var wantedHeight: Double
    var keyCount: Int
    /// The candidate list or the emoji cover the keys
    var isCovered = false
    /// The text being composed, against what the field says is around its cursor. nil: not composing, or a candidate is shown in its place
    var composition: Composition?

    struct Composition: Equatable {
        var length: Int
        var fieldLength: Int
        var isInField: Bool
    }
}
