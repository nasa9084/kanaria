import Foundation
import XCTest
@testable import KeyboardTestHost

/// Composing text that a search field loses comes back once (Firefox's address bar empties itself now and then)
final class SearchTextRestorationTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        KeyboardSettings.restoresSearchText = true
        proxy.keyboardType = .webSearch
    }

    override func tearDown() async throws {
        KeyboardSettings.restoresSearchText = true
        try await super.tearDown()
    }

    private func emptyField() {
        proxy.clearByHostApp()
        state.handleExternalTextChange()
    }

    private func wait(_ seconds: TimeInterval) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    func testTextComesBackAndTypingGoesOn() async {
        type("てん")
        emptyField()
        XCTAssertEqual(proxy.marked, "")
        await wait(0.4)
        XCTAssertEqual(proxy.marked, "てん")
        type("き")
        XCTAssertEqual(proxy.marked, "てんき")
        state.commitAsIs()
        XCTAssertEqual(proxy.committed, "てんき")
    }

    func testKeyPressedBeforeTheTextIsBackKeepsIt() async {
        type("てん")
        emptyField()
        type("き")
        XCTAssertEqual(proxy.marked, "てんき")
        await wait(0.4)
        XCTAssertEqual(proxy.marked, "てんき")
    }

    /// Also how the clear button works: the second press empties the field
    func testSecondTimeIsLetGo() async {
        type("てん")
        emptyField()
        await wait(0.8)
        emptyField()
        await wait(0.8)
        XCTAssertFalse(state.isComposing)
        XCTAssertFalse(proxy.hasText)
        // The next composition is protected again
        type("か")
        emptyField()
        await wait(0.4)
        XCTAssertEqual(proxy.marked, "か")
    }

    /// iOS still reporting the emptied field just after the text was put back
    func testLateReportIsNotASecondTime() async {
        type("てん")
        emptyField()
        await wait(0.25)
        XCTAssertEqual(proxy.marked, "てん")
        let field = proxy.leaveField()
        state.handleExternalTextChange()
        proxy.enter(field)
        proxy.setMarkedText("てん", selectedRange: NSRange(location: 2, length: 0))
        await wait(0.8)
        XCTAssertTrue(state.isComposing)
        XCTAssertEqual(proxy.marked, "てん")
    }

    func testCommittedTextStaysCleared() async {
        type("てんき")
        state.commitAsIs()
        emptyField()
        await wait(0.4)
        XCTAssertFalse(proxy.hasText)
    }

    func testNotInOrdinaryFieldsOrWhenTurnedOff() async {
        proxy.keyboardType = .default
        type("てん")
        emptyField()
        XCTAssertFalse(state.isComposing)

        proxy.keyboardType = .webSearch
        KeyboardSettings.restoresSearchText = false
        type("てん")
        emptyField()
        XCTAssertFalse(state.isComposing)
        await wait(0.4)
        XCTAssertFalse(proxy.hasText)
    }

    func testNothingIsPutIntoAnotherField() async {
        type("てん")
        proxy.clearByHostApp()
        state.handleExternalTextChange()
        proxy.documentIdentifier = UUID()
        await wait(0.4)
        XCTAssertFalse(state.isComposing)
        XCTAssertFalse(proxy.hasText)
    }

    func testClosingTheKeyboardDoesNotPutItBack() async {
        type("てん")
        emptyField()
        state.keyboardWillClose()
        await wait(0.4)
        XCTAssertFalse(state.isComposing)
        XCTAssertFalse(proxy.hasText)
    }

    func testClosingTheKeyboardStillCommitsWhatIsInTheField() {
        type("てん")
        state.keyboardWillClose()
        XCTAssertEqual(proxy.committed, "てん")
    }
}
