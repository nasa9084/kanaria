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

    /// The row between the candidates and the keys: the keys keep their size, it is there while typing, and a tap on it does nothing
    func testRow() async throws {
        KeyboardSettings.cursorHandlePlace = .row
        state.reloadSettings()
        try await show()
        let row = try XCTUnwrap(cursorHandle, "つまみがない")
        XCTAssertEqual(row.convert(row.bounds, to: nil), CGRect(x: 0, y: 34, width: 390, height: 18))
        proxy.reset(before: "abcdef")
        row.press(at: CGPoint(x: 30, y: 9))
        row.release(at: CGPoint(x: 30, y: 9))
        XCTAssertEqual(proxy.before, "abcdef")
        row.press(at: CGPoint(x: 300, y: 9))
        row.release(at: CGPoint(x: 273, y: 70))
        XCTAssertEqual([proxy.before, proxy.after], ["abc", "def"])

        proxy.reset()
        type("かんじ")
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(cursorHandle === row, "入力中に消えた")
        row.press(at: CGPoint(x: 300, y: 9))
        row.release(at: CGPoint(x: 293, y: 9))
        XCTAssertEqual(state.targetText, "かん")
        state.commitAsIs()
    }
}
