import XCTest
@testable import KeyboardTestHost

/// Pressing the space key on the real keyboard screen: a tap enters a space, a swipe moves the cursor and enters nothing
final class SpaceKeyTouchTests: HostedKeyboardTestCase {
    func testTapAndSwipe() async throws {
        for layout in [KeyboardState.Layout.flick, .qwerty] {
            open(layout: layout)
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
}
