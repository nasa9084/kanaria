import CoreGraphics
import XCTest
@testable import KeyboardTestHost

/// A field that is being rewritten by autocompletion must not lose what the user is typing (issue #13)
final class CompletionInProgressTests: KeyboardStateTestCase {
    /// The recheck runs after 0.15 s; wait well past it
    private func waitForRecheck() async {
        try? await Task.sleep(nanoseconds: 600_000_000)
    }

    @MainActor
    func testTransientEmptyContextKeepsComposition() async {
        type("あい")
        proxy.hidesContextDuringCompletion = true
        state.handleExternalTextChange()
        XCTAssertTrue(state.isComposing)
        XCTAssertEqual(proxy.marked, "あい")
        await waitForRecheck()
        XCTAssertTrue(state.isComposing, "the recheck must not discard text while the field still has text")
        XCTAssertEqual(proxy.marked, "あい")
    }

    @MainActor
    func testRepeatedChangesDuringCompletionKeepComposition() async {
        type("あい")
        proxy.hidesContextDuringCompletion = true
        for _ in 0..<5 {
            state.handleExternalTextChange()
        }
        await waitForRecheck()
        XCTAssertTrue(state.isComposing)
        XCTAssertEqual(proxy.marked, "あい")
    }

    @MainActor
    func testCompletionEndsAndContextReturnsKeepsComposition() async {
        type("あい")
        proxy.hidesContextDuringCompletion = true
        state.handleExternalTextChange()
        // The rewrite finishes before the recheck: the context is visible again
        proxy.hidesContextDuringCompletion = false
        await waitForRecheck()
        XCTAssertTrue(state.isComposing)
        XCTAssertEqual(proxy.marked, "あい")
    }

    @MainActor
    func testTypingContinuesAfterCompletion() async {
        type("あい")
        proxy.hidesContextDuringCompletion = true
        state.handleExternalTextChange()
        await waitForRecheck()
        proxy.hidesContextDuringCompletion = false
        state.inputKana("う")
        XCTAssertEqual(proxy.marked, "あいう")
        state.commitAsIs()
        XCTAssertEqual(proxy.committed, "あいう")
    }

    @MainActor
    func testFieldReallyClearedAfterRecheckIsDiscarded() async {
        type("あい")
        proxy.hidesContextDuringCompletion = true
        state.handleExternalTextChange()
        // The host app then really empties the field (without calling the keyboard again)
        proxy.clearByHostApp()
        await waitForRecheck()
        XCTAssertFalse(state.isComposing)
        state.inputKana("う")
        XCTAssertEqual(proxy.marked, "う")
        XCTAssertEqual(proxy.committed, "")
    }

    @MainActor
    func testRecheckDoesNothingAfterCompositionEnded() async {
        type("あい")
        proxy.hidesContextDuringCompletion = true
        state.handleExternalTextChange()
        state.commitAsIs()
        proxy.hidesContextDuringCompletion = false
        await waitForRecheck()
        XCTAssertFalse(state.isComposing)
        XCTAssertEqual(proxy.committed, "あい")
    }
}
