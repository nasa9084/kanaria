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
    /// The text being composed, against what iOS says about the field. nil: not composing, or a candidate is shown in its place
    var composition: Composition?

    struct Composition: Equatable {
        var length: Int
        /// What is around the cursor. iOS usually leaves out the text being composed, so it may be 0 with nothing wrong
        var fieldLength: Int
        /// Includes the text being composed
        var fieldHasText: Bool
    }
}
