import UIKit
import XCTest
@testable import KeyboardTestHost

/// Syntax profiles: building a profile on another one
final class SyntaxProfileTests: XCTestCase {
    func testHugoBuildsOnMarkdown() {
        let markdown = SyntaxProfiles.keys(for: "markdown").map(\.id)
        let hugo = SyntaxProfiles.keys(for: "hugo").map(\.id)
        // The base's keys stay in place, and the new key comes after them
        XCTAssertEqual(hugo, markdown + ["hugo-shortcode"])
        // The heading key is replaced: in Hugo the page title is in the front matter, so the cycle starts at H2
        let heading = SyntaxProfiles.keys(for: "hugo").first { $0.id == "heading" }
        XCTAssertEqual(
            heading?.center.action, .cycleLinePrefix(["## ", "### ", "#### "], family: SyntaxProfiles.headings)
        )
    }

    func testContentTypeChoosesProfile() {
        XCTAssertEqual(SyntaxProfiles.profile(forContentType: "markdown")?.id, "markdown")
        XCTAssertEqual(SyntaxProfiles.profile(forContentType: "net.daringfireball.markdown")?.id, "markdown")
        XCTAssertEqual(SyntaxProfiles.profile(forContentType: "Markdown+Hugo")?.id, "hugo")
        XCTAssertNil(SyntaxProfiles.profile(forContentType: nil))
        XCTAssertNil(SyntaxProfiles.profile(forContentType: ""))
        XCTAssertNil(SyntaxProfiles.profile(forContentType: UITextContentType.URL.rawValue))
    }

    func testUnknownProfileHasNoKeys() {
        XCTAssertEqual(SyntaxProfiles.keys(for: "nothing"), [])
    }

    /// The flick key finds the action by the label it entered, so labels must not repeat within a key
    func testLabelsAreUniqueWithinEachKey() {
        for profile in SyntaxProfiles.all {
            let keys = SyntaxProfiles.keys(for: profile.id)
            XCTAssertFalse(keys.isEmpty, profile.id)
            XCTAssertEqual(Set(keys.map(\.id)).count, keys.count, profile.id)
            for key in keys {
                let labels = key.labels.filter { !$0.isEmpty }
                XCTAssertEqual(Set(labels).count, labels.count, "\(profile.id)/\(key.id)")
            }
        }
    }

    func testProfilesRoundTripThroughJSON() throws {
        let data = try JSONEncoder().encode(SyntaxProfiles.all)
        XCTAssertEqual(try JSONDecoder().decode([SyntaxProfile].self, from: data), SyntaxProfiles.all)
    }
}

/// Working out the text change (no text field involved)
final class SyntaxEditorTests: XCTestCase {
    func testTemplateLeavesCursorAtSelectionMarkerWhenNothingSelected() {
        XCTAssertEqual(SyntaxEditor.expand("**{sel}**", selection: nil), .init(text: "****", cursorOffset: -2))
        XCTAssertEqual(SyntaxEditor.expand("[{sel}]({|})", selection: nil), .init(text: "[]()", cursorOffset: -3))
        XCTAssertEqual(SyntaxEditor.expand("{{< {sel} >}}", selection: ""), .init(text: "{{<  >}}", cursorOffset: -4))
    }

    func testTemplateWrapsSelection() {
        XCTAssertEqual(SyntaxEditor.expand("**{sel}**", selection: "強調"), .init(text: "**強調**", cursorOffset: 0))
        // With a selection the cursor goes to the cursor marker: into the link's parentheses
        XCTAssertEqual(SyntaxEditor.expand("[{sel}]({|})", selection: "リンク"), .init(text: "[リンク]()", cursorOffset: -1))
    }

    func testTemplateWithoutMarkers() {
        XCTAssertEqual(SyntaxEditor.expand("<!--more-->", selection: nil), .init(text: "<!--more-->", cursorOffset: 0))
    }

    /// The cursor moves in UTF-16 units, as in a text field
    func testCursorOffsetCountsUTF16() {
        XCTAssertEqual(SyntaxEditor.expand("{|}😀", selection: nil).cursorOffset, -2)
    }

    private let blocks = SyntaxProfiles.blocks
    private let headings = SyntaxProfiles.headings

    func testTogglePrefixAddsAtLineStart() {
        let edit = SyntaxEditor.lineEdit(.toggleLinePrefix("- ", family: blocks), before: "abc", after: "def")
        XCTAssertEqual(edit, .init(moveBefore: -3, deleteCount: 0, insert: "- ", moveAfter: 3))
    }

    func testTogglePrefixRemovesSamePrefix() {
        let edit = SyntaxEditor.lineEdit(.toggleLinePrefix("- ", family: blocks), before: "- abc", after: "")
        XCTAssertEqual(edit, .init(moveBefore: -3, deleteCount: 2, insert: "", moveAfter: 3))
    }

    func testTogglePrefixReplacesLongestPrefixOfFamily() {
        // "- [ ] " is taken as a whole, not as "- "
        let edit = SyntaxEditor.lineEdit(.toggleLinePrefix("> ", family: blocks), before: "- [ ] a", after: "")
        XCTAssertEqual(edit, .init(moveBefore: -1, deleteCount: 6, insert: "> ", moveAfter: 1))
    }

    func testCursorInsidePrefixEndsAfterNewPrefix() {
        let edit = SyntaxEditor.lineEdit(.toggleLinePrefix("# ", family: headings), before: "", after: "## title")
        XCTAssertEqual(edit, .init(moveBefore: 3, deleteCount: 3, insert: "# ", moveAfter: 0))
    }

    func testCycleGoesThroughListThenNone() {
        let cycle = SyntaxAction.cycleLinePrefix(["## ", "### "], family: headings)
        XCTAssertEqual(SyntaxEditor.lineEdit(cycle, before: "a", after: "")?.insert, "## ")
        XCTAssertEqual(SyntaxEditor.lineEdit(cycle, before: "## a", after: "")?.insert, "### ")
        XCTAssertEqual(SyntaxEditor.lineEdit(cycle, before: "### a", after: "")?.insert, "")
        // A heading outside the cycle (H1 when the cycle starts at H2) goes to the first, replacing it
        let fromH1 = SyntaxEditor.lineEdit(cycle, before: "# a", after: "")
        XCTAssertEqual(fromH1?.insert, "## ")
        XCTAssertEqual(fromH1?.deleteCount, 2)
    }

    func testTemplateIsNotLineEdit() {
        XCTAssertNil(SyntaxEditor.lineEdit(.template("*"), before: "", after: ""))
    }
}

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
