import XCTest
@testable import KeyboardTestHost

/// Moving the cursor on the real keyboard screen, with the space key (a tap still enters a space) and with the handle above the keys
final class SpaceKeyTouchTests: HostedKeyboardTestCase {
    func testTapAndSwipe() async throws {
        for layout in [KeyboardState.Layout.flick, .qwerty] {
            open(layout: layout)
            KeyboardSettings.spaceSwipeMovesCursor = true
            try await show()
            proxy.reset(before: "abcdef")
            // Still inside the key, where letting go used to enter a space
            try press("space", dx: -20)
            XCTAssertEqual([proxy.before, proxy.after], ["abcde", "f"], "\(layout)")
            try press("space", dx: 60)
            XCTAssertEqual([proxy.before, proxy.after], ["abcdef", ""], "\(layout)")
            try press("space", dx: 10)
            XCTAssertEqual(proxy.before, "abcdef ", "\(layout)")
            // Down has no use yet
            try press("space", dy: 22)
            XCTAssertEqual(proxy.before, "abcdef  ", "\(layout)")
        }
    }

    func testHandle() async throws {
        try await show()
        proxy.reset(before: "abcdef")
        let handle = try XCTUnwrap(cursorHandle, "つまみがない")
        let frame = handle.convert(handle.bounds, to: nil)
        XCTAssertEqual(frame.midX, 195, accuracy: 1)
        let middle = CGPoint(x: handle.bounds.midX, y: handle.bounds.midY)

        handle.press(at: middle)
        XCTAssertTrue(state.isDraggingCursor)
        handle.drag(to: CGPoint(x: middle.x - 27, y: middle.y + 60))
        XCTAssertEqual([proxy.before, proxy.after], ["abc", "def"], "縦にずれても動く")
        handle.drag(to: CGPoint(x: middle.x - 16, y: middle.y))
        handle.release(at: CGPoint(x: middle.x - 16, y: middle.y))
        XCTAssertEqual([proxy.before, proxy.after], ["abcd", "ef"])
        XCTAssertFalse(state.isDraggingCursor)

        // The arrows at its ends, and nothing for a tap in the middle
        for (x, before) in [(10, "abc"), (handle.bounds.width - 10, "abcd"), (middle.x, "abcd")] {
            handle.press(at: CGPoint(x: x, y: middle.y))
            handle.release(at: CGPoint(x: x, y: middle.y))
            XCTAssertEqual(proxy.before, before, "x=\(x)")
        }
    }
}
