import Foundation

/// iOS sometimes cancels the touch of a fast-moving finger and delivers the same finger as a new touch (on a neighboring key).
/// Decide whether a new touch is the continuation of a cancelled (or about-to-be-cancelled) touch (independent of the screen, so it can be unit tested)
enum KeyTouchLink {
    /// State of a moving finger (screen coordinates)
    struct Motion: Equatable {
        /// The last position that arrived
        var point: CGPoint
        /// Its time (the touch's timestamp, in seconds)
        var time: TimeInterval
        /// Speed (pt/second)
        var velocity: CGVector
    }

    /// Upper bound on the time difference between the cancel and the new touch (either may arrive first)
    static let maxGap: TimeInterval = 0.05
    /// Upper bound on the distance from the predicted finger position to the new touch.
    /// Given the width of a finger, another finger is very unlikely to touch this close
    static let maxDistance: CGFloat = 30
    /// Upper bound on the time used for prediction (do not over-extrapolate far with an old speed)
    static let maxPrediction: TimeInterval = 0.05

    enum Decision: Equatable {
        /// Treat as a continuation (distance in pt from the predicted position)
        case link(distance: CGFloat)
        /// Treat as a different finger
        case separate(reason: String)
    }

    /// moving: the last state of the original touch. newPoint / newTime: the new touch
    static func decide(moving: Motion, newPoint: CGPoint, newTime: TimeInterval) -> Decision {
        let elapsed = newTime - moving.time
        guard elapsed <= maxGap + maxPrediction, elapsed >= -maxGap else {
            return .separate(reason: "時刻が離れている")
        }
        let ahead = min(max(elapsed, 0), maxPrediction)
        let predicted = CGPoint(
            x: moving.point.x + moving.velocity.dx * ahead,
            y: moving.point.y + moving.velocity.dy * ahead
        )
        let toPredicted = hypot(newPoint.x - predicted.x, newPoint.y - predicted.y)
        let toLast = hypot(newPoint.x - moving.point.x, newPoint.y - moving.point.y)
        let distance = min(toPredicted, toLast)
        guard distance <= maxDistance else {
            return .separate(reason: "\(Int(distance))pt 離れている")
        }
        return .link(distance: distance)
    }
}
