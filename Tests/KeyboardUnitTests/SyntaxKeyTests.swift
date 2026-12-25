import UIKit
import XCTest
@testable import KeyboardTestHost

/// Entering syntax keys into the text field, and showing the row
@MainActor
final class SyntaxInputTests: XCTestCase {
    private var state: KeyboardState!
    private var proxy: FakeTextProxy!

    override func setUp() async throws {
        KeyboardState.convertsInBackground = false
        state = KeyboardState()
        proxy = FakeTextProxy()
        state.proxyOverride = proxy
    }

    override func tearDown() async throws {
        state.commitAsIs()
    }

    /// Line edits wait briefly for the cursor movement to reach the text field
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(300))
    }

    func testBoldLeavesCursorBetweenMarks() {
        proxy.reset(before: "a", after: "b")
        state.inputSyntax(.template("**{sel}**"))
        XCTAssertEqual(proxy.before, "a**")
        XCTAssertEqual(proxy.after, "**b")
    }

    func testLinkWrapsSelectedText() {
        proxy.reset(before: "見て", after: "")
        proxy.selection = "ここ"
        state.inputSyntax(.template("[{sel}]({|})"))
        XCTAssertEqual(proxy.before, "見て[ここ](")
        XCTAssertEqual(proxy.after, ")")
    }

    func testListPrefixGoesToLineStartAndCursorStays() async throws {
        proxy.reset(before: "1行目\nりん", after: "ご\n3行目")
        state.inputSyntax(.toggleLinePrefix("- ", family: SyntaxProfiles.blocks))
        try await settle()
        XCTAssertEqual(proxy.before, "1行目\n- りん")
        XCTAssertEqual(proxy.after, "ご\n3行目")
    }

    func testHeadingCycleReplacesPrefix() async throws {
        proxy.reset(before: "## 見出し", after: "")
        state.inputSyntax(.cycleLinePrefix(["## ", "### "], family: SyntaxProfiles.headings))
        try await settle()
        XCTAssertEqual(proxy.committed, "### 見出し")
        XCTAssertEqual(proxy.after, "")
    }

    func testSyntaxKeyCommitsComposingTextFirst() async throws {
        state.inputKana("あ")
        state.inputSyntax(.template("`{sel}`"))
        XCTAssertFalse(state.isComposing)
        XCTAssertEqual(proxy.before, "あ`")
        XCTAssertEqual(proxy.after, "`")
    }

    func testRowFollowsTheFieldsContentType() {
        XCTAssertFalse(state.showsSyntaxRow)
        XCTAssertEqual(state.keyboardHeight, KeyboardView.totalHeight)
        var heights: [CGFloat] = []
        state.onHeightChange = { heights.append($0) }

        state.prepareSyntax(for: "markdown+hugo")
        XCTAssertTrue(state.showsSyntaxRow)
        XCTAssertEqual(state.syntaxProfile?.id, "hugo")
        XCTAssertEqual(state.syntaxKeys.last?.id, "hugo-shortcode")
        XCTAssertEqual(state.keyboardHeight, KeyboardView.totalHeight + KeyboardView.syntaxRowHeight)
        XCTAssertEqual(heights, [state.keyboardHeight])
        XCTAssertEqual(state.snippetMenu.keyboardHeight, state.keyboardHeight)

        // Moving to an ordinary field hides it again
        state.prepareSyntax(for: UITextContentType.emailAddress.rawValue)
        XCTAssertFalse(state.showsSyntaxRow)
        XCTAssertEqual(heights.last, KeyboardView.totalHeight)
        state.prepareSyntax(for: nil)
        XCTAssertEqual(heights.count, 2)
    }
}
