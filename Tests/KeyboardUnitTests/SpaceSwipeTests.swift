import XCTest
@testable import KeyboardTestHost

/// Which way a press on a key is swiped, and how far
final class KeySwipeTests: XCTestCase {
    private func swipe(_ directions: Set<KeySwipe.Direction> = [.sideways]) -> KeySwipe {
        KeySwipe(from: CGPoint(x: 100, y: 100), directions: directions, step: 10)
    }

    func testShortMoveIsATap() {
        var swipe = swipe()
        XCTAssertEqual(swipe.move(to: CGPoint(x: 119, y: 100)), 0)
        XCTAssertNil(swipe.direction)
    }

    func testCountsCharactersBothWays() {
        var swipe = swipe()
        XCTAssertEqual(swipe.move(to: CGPoint(x: 80, y: 100)), -1)
        XCTAssertEqual(swipe.direction, .sideways)
        XCTAssertEqual(swipe.move(to: CGPoint(x: 71, y: 100)), 0)
        XCTAssertEqual(swipe.move(to: CGPoint(x: 49, y: 100)), -3)
        // Turning back needs a whole step from the last character
        XCTAssertEqual(swipe.move(to: CGPoint(x: 55, y: 100)), 0)
        XCTAssertEqual(swipe.move(to: CGPoint(x: 60, y: 100)), 1)
        XCTAssertEqual(swipe.move(to: CGPoint(x: 120, y: 100)), 6)
    }

    func testFastSwipeInOneMove() {
        var swipe = swipe()
        XCTAssertEqual(swipe.move(to: CGPoint(x: 160, y: 100)), 5)
    }

    func testDirectionWithoutAUseIsNotASwipe() {
        var swipe = swipe()
        XCTAssertEqual(swipe.move(to: CGPoint(x: 100, y: 150)), 0)
        XCTAssertNil(swipe.direction)
    }

    func testDirectionIsDecidedOnce() {
        var down = swipe([.sideways, .down])
        XCTAssertEqual(down.move(to: CGPoint(x: 105, y: 130)), 0)
        XCTAssertEqual(down.direction, .down)
        XCTAssertEqual(down.move(to: CGPoint(x: 200, y: 130)), 0)
        XCTAssertEqual(down.direction, .down)

        var sideways = swipe([.sideways, .down])
        XCTAssertEqual(sideways.move(to: CGPoint(x: 130, y: 105)), 2)
        XCTAssertEqual(sideways.move(to: CGPoint(x: 130, y: 200)), 0)
        XCTAssertEqual(sideways.direction, .sideways)
    }
}

/// What the space key's swipe does to the text
final class SpaceSwipeTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        KeyboardSettings.spaceSwipeMovesCursor = true
    }

    override func tearDown() async throws {
        KeyboardSettings.$spaceSwipeMovesCursor.reset()
        KeyboardSettings.$cursorSwipeStep.reset()
        try await super.tearDown()
    }

    func testMovesTheCursor() {
        proxy.reset(before: "abcd", after: "e")
        let swipe = state.spaceSwipe
        XCTAssertNotNil(swipe.begin(.zero))
        swipe.moveSideways(-3)
        XCTAssertEqual(proxy.before, "a")
        swipe.moveSideways(1)
        XCTAssertEqual(proxy.before, "ab")
        // Past the end, turning back moves at once
        swipe.moveSideways(10)
        XCTAssertEqual(proxy.after, "")
        swipe.moveSideways(-1)
        XCTAssertEqual(proxy.before, "abcd")
        XCTAssertEqual(proxy.after, "e")
    }

    func testMovesOverEmojiAsOneCharacter() {
        proxy.reset(before: "a👨‍👩‍👧b", after: "")
        let swipe = state.spaceSwipe
        _ = swipe.begin(.zero)
        swipe.moveSideways(-1)
        swipe.moveSideways(-1)
        XCTAssertEqual(proxy.before, "a")
        swipe.moveSideways(1)
        XCTAssertEqual(proxy.before, "a👨‍👩‍👧")
        state.moveCursor(-1)
        XCTAssertEqual(proxy.before, "a", "矢印キーでも同じ")
    }

    /// While composing it is the range to convert, as with the arrow keys
    func testChangesTheRangeWhileComposing() {
        type("かんじ")
        let swipe = state.spaceSwipe
        _ = swipe.begin(.zero)
        swipe.moveSideways(-5)
        XCTAssertEqual(state.targetText, "か")
        swipe.moveSideways(1)
        XCTAssertEqual(state.targetText, "かん")
        swipe.moveSideways(5)
        XCTAssertEqual(state.targetText, "かんじ")
        XCTAssertEqual(proxy.marked, "かんじ")
    }

    func testIsOffUnlessTurnedOn() {
        KeyboardSettings.$spaceSwipeMovesCursor.reset()
        XCTAssertNil(state.spaceSwipe.begin(.zero))
    }

    /// The handle is there only while the strip has nothing else to show, and stays under the finger
    func testHandleShowsWhileNothingIsTyped() {
        XCTAssertTrue(state.showsCursorHandle)
        type("か")
        XCTAssertFalse(state.showsCursorHandle)
        state.isDraggingCursor = true
        XCTAssertTrue(state.showsCursorHandle)
        state.isDraggingCursor = false
        state.commitAsIs()
        XCTAssertTrue(state.showsCursorHandle)
        KeyboardSettings.cursorRowHeight = 25
        defer {
            KeyboardSettings.$cursorHandlePlace.reset()
            KeyboardSettings.$cursorRowHeight.reset()
        }
        for place in [KeyboardSettings.CursorHandlePlace.none, .row] {
            KeyboardSettings.cursorHandlePlace = place
            state.reloadSettings()
            XCTAssertFalse(state.showsCursorHandle)
            XCTAssertEqual(state.keyboardHeight, KeyboardView.totalHeight + (place == .row ? 25 : 0))
        }
    }

    func testUsesTheDistanceThatWasSet() {
        KeyboardSettings.cursorSwipeStep = 20
        XCTAssertEqual(state.spaceSwipe.begin(.zero)?.step, 20)
    }
}
