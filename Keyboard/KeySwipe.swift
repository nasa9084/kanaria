import Foundation

/// A swipe that begins on a key which also does something when tapped: on the space key, sideways moves the cursor.
/// Independent of the screen, so it can be unit tested.
///
/// Which way the finger goes is decided once for each press, and only among the directions the key has a use for. A press that
/// has not become a swipe is still a tap. A use for another direction (down to close the keyboard) is added by putting it in
/// `directions` and handling it in KeySwipeAction
struct KeySwipe {
    enum Direction {
        case sideways, up, down
    }

    /// How far the finger moves before the press is a swipe. Longer than a character key's flick (FlickSensitivity.defaultDistance),
    /// so that a hurried tap on the space key still enters a space
    static let startDistance: CGFloat = 20

    let directions: Set<Direction>
    /// The distance (pt) for each character when going sideways
    let step: CGFloat
    private let start: CGPoint
    private let startDistance: CGFloat
    /// nil: not a swipe (yet)
    private(set) var direction: Direction?
    /// Where the last character was counted
    private var counted: CGFloat = 0

    init(from start: CGPoint, directions: Set<Direction>, step: CGFloat, startDistance: CGFloat = Self.startDistance) {
        self.startDistance = startDistance
        self.start = start
        self.directions = directions
        self.step = step
    }

    /// The finger moved. Returns how many characters to go sideways (left is negative)
    mutating func move(to point: CGPoint) -> Int {
        guard direction == nil else { return direction == .sideways ? characters(to: point.x) : 0 }
        let (dx, dy) = (point.x - start.x, point.y - start.y)
        guard max(abs(dx), abs(dy)) >= startDistance else { return 0 }
        let new: Direction = abs(dx) > abs(dy) ? .sideways : dy < 0 ? .up : .down
        guard directions.contains(new) else { return 0 }
        direction = new
        guard new == .sideways else { return 0 }
        // The first character goes at once, to show that the swipe has begun
        let sign = dx < 0 ? -1 : 1
        counted = start.x + CGFloat(sign) * startDistance
        return sign + characters(to: point.x)
    }

    /// Counted from the last character, so a finger resting between two does not make the cursor go back and forth
    private mutating func characters(to x: CGFloat) -> Int {
        let count = Int((x - counted) / step)
        counted += CGFloat(count) * step
        return count
    }
}

/// What a swipe on a key does (PressKey)
struct KeySwipeAction {
    /// Called as each press begins, so a changed setting takes effect at once. nil: the key has no swipe
    let begin: (CGPoint) -> KeySwipe?
    /// Go this many characters sideways
    let moveSideways: (Int) -> Void
}
