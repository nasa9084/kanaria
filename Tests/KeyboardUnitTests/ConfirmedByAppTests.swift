import XCTest
@testable import KeyboardTestHost

/// The app sets the field's text again while the user is typing, which leaves the composing text in it as ordinary text
final class ConfirmedByAppTests: KeyboardStateTestCase {
    /// What is committed replaces the reading, which the app had confirmed
    func testCommitAfterTheAppConfirmedTheReadingReplacesIt() {
        for isTold in [true, false] {
            proxy.reset(before: "前")
            type("あい")
            proxy.rewriteByHostApp()
            if isTold { state.handleExternalTextChange() }
            state.commitAsIs()
            XCTAssertEqual(proxy.committed, "前あい")
            XCTAssertFalse(state.isComposing)
        }
    }

    func testTypingAfterTheAppConfirmedTheReadingGoesOn() {
        proxy.reset(before: "前")
        type("あい")
        proxy.rewriteByHostApp()
        state.handleExternalTextChange()
        type("う")
        XCTAssertEqual(proxy.marked, "あいう")
        XCTAssertEqual(proxy.committed, "前")
    }

    /// The same text already stood before the composing text: it is not ours to delete
    func testSameTextBeforeTheComposingTextStays() {
        proxy.reset(before: "ああ")
        type("ああ")
        state.commitAsIs()
        XCTAssertEqual(proxy.committed, "ああああ")
    }

    /// iOS reports the field as empty for a moment in between: the composition goes on, by itself or at the next key
    func testFieldEmptyForAMomentGoesOnComposing() async {
        for waits in [true, false] {
            proxy.reset()
            type("あい")
            proxy.clearByHostApp()
            state.handleExternalTextChange()
            XCTAssertFalse(state.isComposing)
            proxy.insertText("あい")
            if waits {
                try? await Task.sleep(nanoseconds: 400_000_000)
                XCTAssertTrue(state.isComposing)
            }
            type("う")
            XCTAssertEqual(proxy.marked, "あいう")
            XCTAssertEqual(proxy.committed, "")
            state.commitAsIs()
        }
    }
}
