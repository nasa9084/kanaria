import XCTest
@testable import KeyboardTestHost

/// Whether a new touch continues a cancelled (or about to be cancelled) one (issue #13)
final class KeyTouchLinkTests: XCTestCase {
    private let maxGap = KeyTouchLink.maxGap
    private let maxPrediction = KeyTouchLink.maxPrediction
    private let maxDistance = KeyTouchLink.maxDistance

    private func motion(at point: CGPoint = .zero, time: TimeInterval = 0, velocity: CGVector = .zero) -> KeyTouchLink.Motion {
        KeyTouchLink.Motion(point: point, time: time, velocity: velocity)
    }

    /// The distance if the decision links the touches, otherwise nil
    private func linkedDistance(_ decision: KeyTouchLink.Decision) -> CGFloat? {
        if case .link(let distance) = decision { return distance }
        return nil
    }

    private func isSeparate(_ decision: KeyTouchLink.Decision) -> Bool {
        if case .separate = decision { return true }
        return false
    }

    func testConstantsMatchTheDocumentedLimits() {
        XCTAssertEqual(maxGap, 0.05, accuracy: 1e-9)
        XCTAssertEqual(maxPrediction, 0.05, accuracy: 1e-9)
        XCTAssertEqual(maxDistance, 30, accuracy: 1e-9)
    }

    // MARK: Distance

    func testSamePointAtSameTimeLinks() {
        let decision = KeyTouchLink.decide(moving: motion(), newPoint: .zero, newTime: 0)
        XCTAssertEqual(linkedDistance(decision), 0)
    }

    func testExactlyMaxDistanceLinks() {
        // 30 pt away on the x axis, finger not moving
        let decision = KeyTouchLink.decide(moving: motion(), newPoint: CGPoint(x: maxDistance, y: 0), newTime: 0)
        XCTAssertEqual(linkedDistance(decision), maxDistance)
        // 18-24-30 triangle: still exactly 30 pt
        let diagonal = KeyTouchLink.decide(moving: motion(), newPoint: CGPoint(x: 18, y: 24), newTime: 0)
        XCTAssertEqual(linkedDistance(diagonal), 30)
    }

    func testJustBeyondMaxDistanceIsSeparate() {
        let decision = KeyTouchLink.decide(moving: motion(), newPoint: CGPoint(x: maxDistance + 0.01, y: 0), newTime: 0)
        XCTAssertTrue(isSeparate(decision))
    }

    func testFarAwayTouchIsSeparate() {
        XCTAssertTrue(isSeparate(KeyTouchLink.decide(moving: motion(), newPoint: CGPoint(x: 200, y: 200), newTime: 0)))
    }

    // MARK: Time

    func testNewTouchUpToMaxGapBeforeTheLastEventLinks() {
        // The new touch arrives first (negative elapsed), up to 50 ms ahead of the cancellation
        let at = KeyTouchLink.decide(moving: motion(), newPoint: .zero, newTime: -maxGap)
        XCTAssertEqual(linkedDistance(at), 0)
    }

    func testNewTouchMoreThanMaxGapBeforeIsSeparate() {
        let just = (-maxGap).nextDown
        XCTAssertTrue(isSeparate(KeyTouchLink.decide(moving: motion(), newPoint: .zero, newTime: just)))
        XCTAssertTrue(isSeparate(KeyTouchLink.decide(moving: motion(), newPoint: .zero, newTime: -0.5)))
    }

    func testNewTouchUpToGapPlusPredictionAfterLinks() {
        let limit = maxGap + maxPrediction
        XCTAssertEqual(linkedDistance(KeyTouchLink.decide(moving: motion(), newPoint: .zero, newTime: limit)), 0)
    }

    func testNewTouchLaterThanGapPlusPredictionIsSeparate() {
        let beyond = (maxGap + maxPrediction).nextUp
        XCTAssertTrue(isSeparate(KeyTouchLink.decide(moving: motion(), newPoint: .zero, newTime: beyond)))
        XCTAssertTrue(isSeparate(KeyTouchLink.decide(moving: motion(), newPoint: .zero, newTime: 1)))
    }

    // MARK: Prediction

    func testFastFingerLinksToPredictedPosition() {
        // 1000 pt/s for 50 ms: the finger should be 50 pt further. A new touch there is 0 pt from the prediction
        let moving = motion(velocity: CGVector(dx: 1000, dy: 0))
        let decision = KeyTouchLink.decide(moving: moving, newPoint: CGPoint(x: 50, y: 0), newTime: maxPrediction)
        XCTAssertEqual(try XCTUnwrap(linkedDistance(decision)), 0, accuracy: 0.001)
    }

    func testPredictedPositionStillHonoursMaxDistance() {
        let moving = motion(velocity: CGVector(dx: 1000, dy: 0))
        // Predicted x = 50 at 50 ms. 30 pt past it links, 31 pt past it does not
        XCTAssertEqual(
            try XCTUnwrap(linkedDistance(KeyTouchLink.decide(moving: moving, newPoint: CGPoint(x: 80, y: 0), newTime: maxPrediction))),
            30, accuracy: 0.001
        )
        XCTAssertTrue(isSeparate(KeyTouchLink.decide(moving: moving, newPoint: CGPoint(x: 81, y: 0), newTime: maxPrediction)))
    }

    func testPredictionIsCappedAtMaxPrediction() {
        // 100 ms after the last event the prediction still only counts 50 ms of motion (50 pt, not 100 pt)
        let moving = motion(velocity: CGVector(dx: 1000, dy: 0))
        let late = maxGap + maxPrediction
        let capped = KeyTouchLink.decide(moving: moving, newPoint: CGPoint(x: 50, y: 0), newTime: late)
        XCTAssertEqual(try XCTUnwrap(linkedDistance(capped)), 0, accuracy: 0.001)
        // 100 pt would be the uncapped prediction; it is 50 pt from the capped one and 100 pt from the last point
        XCTAssertTrue(isSeparate(KeyTouchLink.decide(moving: moving, newPoint: CGPoint(x: 100, y: 0), newTime: late)))
    }

    func testNewTouchBeforeLastEventUsesLastPointNotPrediction() {
        // A negative elapsed time must not predict backwards
        let moving = motion(velocity: CGVector(dx: 1000, dy: 0))
        let decision = KeyTouchLink.decide(moving: moving, newPoint: .zero, newTime: -maxGap)
        XCTAssertEqual(linkedDistance(decision), 0)
        // 50 pt behind would be where a backwards prediction lands; it is beyond max distance from the last point
        XCTAssertTrue(isSeparate(KeyTouchLink.decide(moving: moving, newPoint: CGPoint(x: -50, y: 0), newTime: -maxGap)))
    }

    func testDistanceIsTheSmallerOfPredictedAndLastPoint() {
        // Finger moving right; a new touch at the last point links through the last point even though the prediction is far
        let moving = motion(velocity: CGVector(dx: 1000, dy: 0))
        let decision = KeyTouchLink.decide(moving: moving, newPoint: .zero, newTime: maxPrediction)
        XCTAssertEqual(linkedDistance(decision), 0)
    }
}
