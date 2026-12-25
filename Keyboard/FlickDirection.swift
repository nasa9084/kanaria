import Foundation

/// Which way a finger flicked (independent of the screen, so it can be unit tested)
enum FlickDirection {
    /// The distance beyond which moving the finger counts as a flick, when nothing is set
    static let defaultThreshold = CGFloat(FlickSensitivity.defaultDistance)

    /// The index in `labels` ([center, left, up, right, down]) that the finger's movement chooses
    static func index(
        from start: CGPoint, to location: CGPoint, labels: [String], threshold: CGFloat = defaultThreshold
    ) -> Int {
        let (dx, dy) = (location.x - start.x, location.y - start.y)
        guard max(abs(dx), abs(dy)) >= threshold else { return 0 }
        let index: Int
        if abs(dx) > abs(dy) {
            index = dx < 0 ? 1 : 3
        } else {
            index = dy < 0 ? 2 : 4
        }
        // Use the center character for directions with no assignment
        return labels[index].isEmpty ? 0 : index
    }
}
