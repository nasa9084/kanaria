import XCTest
@testable import KeyboardTestHost

/// What Kanaria Dev's keyboard reports about itself
final class KeyboardSelfCheckTests: XCTestCase {
    private let fine = KeyboardSnapshot(width: 390, height: 260, wantedHeight: 260, keyCount: 20)

    private func with(_ change: (inout KeyboardSnapshot) -> Void) -> KeyboardSnapshot {
        var snapshot = fine
        change(&snapshot)
        return snapshot
    }

    func testFindsEachProblem() {
        XCTAssertEqual(KeyboardSelfCheck.problems(fine), [])
        XCTAssertEqual(KeyboardSelfCheck.problems(with { $0.keyCount = 0 }), [.empty])
        XCTAssertEqual(KeyboardSelfCheck.problems(with { $0.height = 216 }), [.height])
        XCTAssertEqual(KeyboardSelfCheck.problems(with { $0.composition = .init(length: 3, fieldLength: 0, fieldHasText: false) }), [.field])
    }

    /// iOS leaves the text being composed out of what is around the cursor, so there may be nothing, or only the text typed before
    func testTextBeingComposedMayBeMissingAroundTheCursor() {
        XCTAssertEqual(KeyboardSelfCheck.problems(with { $0.composition = .init(length: 3, fieldLength: 0, fieldHasText: true) }), [])
        XCTAssertEqual(KeyboardSelfCheck.problems(with { $0.composition = .init(length: 3, fieldLength: 28, fieldHasText: true) }), [])
    }

    func testNothingIsWrongWithoutKeysWhenTheyAreCoveredOrOffScreen() {
        XCTAssertEqual(KeyboardSelfCheck.problems(with { ($0.keyCount, $0.isCovered) = (0, true) }), [])
        XCTAssertEqual(KeyboardSelfCheck.problems(with { ($0.keyCount, $0.isOnScreen) = (0, false) }), [])
    }

    func testReportsOnlyWhatLastsAndOnlyOnce() {
        var check = KeyboardSelfCheck()
        let empty = with { $0.keyCount = 0 }
        XCTAssertEqual(check.look(at: empty).problems, [])
        XCTAssertEqual(check.look(at: fine).problems, [])
        let first = check.look(at: empty)
        XCTAssertEqual(first.problems, [])
        XCTAssertTrue(first.looksAgain)
        let second = check.look(at: empty)
        XCTAssertEqual(second.problems, [.empty])
        XCTAssertFalse(second.looksAgain)
        XCTAssertEqual(check.look(at: empty).problems, [])
        // Another problem is still reported
        let both = with { ($0.keyCount, $0.height) = (0, 100) }
        XCTAssertTrue(check.look(at: both).looksAgain)
        XCTAssertEqual(check.look(at: both).problems, [.height])
        // Shown again
        check.keyboardShown()
        XCTAssertTrue(check.look(at: empty).looksAgain)
        XCTAssertEqual(check.look(at: empty).problems, [.empty])
    }
}
