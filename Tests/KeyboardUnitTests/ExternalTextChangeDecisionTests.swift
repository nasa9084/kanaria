import XCTest
@testable import KeyboardTestHost

/// Every branch of ExternalTextChange.decide (issue #13)
final class ExternalTextChangeDecisionTests: XCTestCase {
    private func decide(
        before: Int = 0, after: Int = 0, selected: Int = 0, hasText: Bool = false, composing: Int = 2
    ) -> ExternalTextChange.Decision {
        ExternalTextChange.decide(
            .init(beforeLength: before, afterLength: after, selectedLength: selected, hasText: hasText, composingLength: composing)
        )
    }

    func testEmptyContextWithoutTextIsDiscarded() {
        XCTAssertEqual(decide(), .discard)
    }

    func testEmptyContextWithTextIsRechecked() {
        XCTAssertEqual(decide(hasText: true), .recheck)
    }

    func testEmptyContextWithSelectionIsRechecked() {
        XCTAssertEqual(decide(selected: 3), .recheck)
        XCTAssertEqual(decide(selected: 3, hasText: true), .recheck)
    }

    func testTextBeforeCursorIsKept() {
        XCTAssertEqual(decide(before: 1), .keep)
        XCTAssertEqual(decide(before: 1, hasText: true), .keep)
        XCTAssertEqual(decide(before: 1, selected: 2, hasText: true), .keep)
    }

    func testTextAfterCursorIsKept() {
        XCTAssertEqual(decide(after: 1), .keep)
        XCTAssertEqual(decide(after: 1, hasText: true), .keep)
    }

    func testTextOnBothSidesIsKept() {
        XCTAssertEqual(decide(before: 4, after: 5, hasText: true), .keep)
    }

    func testComposingLengthDoesNotChangeTheDecision() {
        XCTAssertEqual(decide(composing: 0), .discard)
        XCTAssertEqual(decide(composing: 50), .discard)
    }

    func testObservationSummaryHasLengthsOnly() {
        let summary = ExternalTextChange.Observation(
            beforeLength: 1, afterLength: 2, selectedLength: 3, hasText: true, composingLength: 4
        ).summary
        XCTAssertTrue(summary.contains("前1"))
        XCTAssertTrue(summary.contains("後2"))
        XCTAssertTrue(summary.contains("選択3"))
        XCTAssertTrue(summary.contains("入力中4"))
    }
}
