import XCTest
@testable import KeyboardTestHost

final class FlickDirectionTests: XCTestCase {
    private let labels = ["あ", "い", "う", "え", "お"]

    private func direction(dx: CGFloat, dy: CGFloat, labels: [String]? = nil) -> Int {
        FlickDirection.index(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100 + dx, y: 100 + dy), labels: labels ?? self.labels)
    }

    func testSmallMovementIsCenter() {
        XCTAssertEqual(direction(dx: 0, dy: 0), 0)
        XCTAssertEqual(direction(dx: 15, dy: 0), 0)
        XCTAssertEqual(direction(dx: 10, dy: -15), 0)
    }

    func testFourDirections() {
        XCTAssertEqual(direction(dx: -16, dy: 0), 1)
        XCTAssertEqual(direction(dx: 0, dy: -16), 2)
        XCTAssertEqual(direction(dx: 16, dy: 0), 3)
        XCTAssertEqual(direction(dx: 0, dy: 16), 4)
    }

    func testLargerAxisWins() {
        XCTAssertEqual(direction(dx: 30, dy: 20), 3)
        XCTAssertEqual(direction(dx: 20, dy: 30), 4)
    }

    func testThresholdFromSettings() {
        let start = CGPoint(x: 100, y: 100)
        // Duller: 20pt stays a tap at 24pt
        XCTAssertEqual(FlickDirection.index(from: start, to: CGPoint(x: 120, y: 100), labels: labels, threshold: 24), 0)
        XCTAssertEqual(FlickDirection.index(from: start, to: CGPoint(x: 124, y: 100), labels: labels, threshold: 24), 3)
        // More sensitive: 10pt is already a flick at 8pt
        XCTAssertEqual(FlickDirection.index(from: start, to: CGPoint(x: 100, y: 90), labels: labels, threshold: 8), 2)
        XCTAssertEqual(FlickDirection.defaultThreshold, CGFloat(FlickSensitivity.defaultDistance))
    }

    func testDirectionWithoutLabelFallsBackToCenter() {
        XCTAssertEqual(direction(dx: 0, dy: 30, labels: ["や", "（", "ゆ", "）", ""]), 0)
    }

    func testQuickTapIsOffByDefault() {
        XCTAssertEqual(QuickTap.defaultTime, 0)
        XCTAssertEqual(QuickTap.flickDistance(8, elapsed: 0.01, time: 0), 8)
    }

    func testQuickPressAllowsALittleMoreMovement() {
        // A sensitive 8pt: a 12pt slip let go within 80ms is a tap, a 16pt flick still flicks
        let quick = QuickTap.flickDistance(8, elapsed: 0.05, time: 80)
        XCTAssertEqual(quick, 16)
        let start = CGPoint(x: 100, y: 100)
        XCTAssertEqual(FlickDirection.index(from: start, to: CGPoint(x: 112, y: 100), labels: labels, threshold: CGFloat(quick)), 0)
        XCTAssertEqual(FlickDirection.index(from: start, to: CGPoint(x: 100, y: 84), labels: labels, threshold: CGFloat(quick)), 2)
    }

    func testLongerPressUsesTheFlickDistance() {
        XCTAssertEqual(QuickTap.flickDistance(8, elapsed: 0.08, time: 80), 8)
        XCTAssertEqual(QuickTap.flickDistance(8, elapsed: 0.2, time: 80), 8)
    }

    func testQuickTapTimeRange() {
        XCTAssertTrue(QuickTap.isValid(0))
        XCTAssertTrue(QuickTap.isValid(80))
        XCTAssertFalse(QuickTap.isValid(85))
        XCTAssertFalse(QuickTap.isValid(300))
        XCTAssertEqual(QuickTap.clamped(300), 200)
        XCTAssertEqual(QuickTap.description(0), "使わない")
        XCTAssertEqual(QuickTap.description(80), "0.08秒")
    }
}
