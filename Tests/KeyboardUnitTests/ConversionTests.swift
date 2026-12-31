import Conversion
import XCTest
@testable import KeyboardTestHost

/// The candidate list opened with the "convert" key, and adjusting the conversion range
final class CandidatePanelTests: KeyboardStateTestCase {
    func testSpaceWhileComposingOpensPanelAndSelectsFirstCandidate() {
        type("かんじ")
        state.space()
        XCTAssertTrue(state.isCandidatePanelOpen)
        XCTAssertEqual(state.selectedCandidate, 0)
        // The selected candidate appears as the unconfirmed text
        XCTAssertEqual(proxy.marked, state.candidates[0].text)
        XCTAssertEqual(proxy.committed, "")
    }

    func testSpaceWithoutComposingInsertsSpace() {
        proxy.reset(before: "a")
        state.space()
        XCTAssertFalse(state.isCandidatePanelOpen)
        XCTAssertEqual(proxy.before, "a ")
    }

    func testNextCandidateAdvancesAndWraps() {
        type("かんじ")
        state.space()
        let count = state.candidates.count
        XCTAssertGreaterThan(count, 1)
        state.nextCandidate()
        XCTAssertEqual(state.selectedCandidate, 1)
        XCTAssertEqual(proxy.marked, state.candidates[1].text)
        for _ in 1..<count {
            state.nextCandidate()
        }
        XCTAssertEqual(state.selectedCandidate, 0)
    }

    func testSpaceAgainSelectsNextCandidate() {
        type("かんじ")
        state.space()
        state.space()
        XCTAssertEqual(state.selectedCandidate, 1)
    }

    func testEnterCommitsSelectedCandidate() {
        type("かんじ")
        state.space()
        state.nextCandidate()
        let expected = state.candidates[1].text
        state.enter()
        XCTAssertEqual(proxy.committed, expected)
        XCTAssertEqual(proxy.marked, "")
        XCTAssertFalse(state.isComposing)
        XCTAssertFalse(state.isCandidatePanelOpen)
    }

    func testClosePanelKeepsKana() {
        type("かんじ")
        state.space()
        state.closeCandidatePanel()
        XCTAssertFalse(state.isCandidatePanelOpen)
        XCTAssertNil(state.selectedCandidate)
        XCTAssertTrue(state.isComposing)
        XCTAssertEqual(proxy.marked, "かんじ")
    }

    func testEnterWithoutComposingInsertsNewline() {
        proxy.reset(before: "a")
        state.enter()
        XCTAssertEqual(proxy.before, "a\n")
    }

    func testEnterWhileComposingWithoutSelectionCommitsKana() {
        type("かんじ")
        state.enter()
        XCTAssertEqual(proxy.committed, "かんじ")
        XCTAssertFalse(state.isComposing)
    }
}

/// Arrow keys. While composing they shrink or extend the conversion range, otherwise they move the cursor
final class ConversionRangeTests: KeyboardStateTestCase {
    func testLeftArrowShrinksTarget() {
        type("かんじ")
        XCTAssertEqual(state.targetText, "かんじ")
        state.moveCursor(-1)
        XCTAssertEqual(state.targetText, "かん")
        XCTAssertEqual(state.composingText, "かんじ")
        // The composing text stays as is
        XCTAssertEqual(proxy.marked, "かんじ")
    }

    func testTargetNeverBecomesEmpty() {
        type("かん")
        state.moveCursor(-1)
        state.moveCursor(-1)
        state.moveCursor(-1)
        XCTAssertEqual(state.targetText, "か")
    }

    /// Correcting the first character: the rest used to have no candidates until something was typed before it
    func testDeletingUpToTheStartConvertsTheRest() {
        type("きかん")
        state.moveCursor(-2)
        state.delete()
        XCTAssertEqual(state.targetText, "かん")
        XCTAssertEqual(proxy.marked, "かん")
        XCTAssertFalse(state.candidates.isEmpty)
        // What is typed next still goes where the cursor is
        type("み")
        XCTAssertEqual(state.composingText, "みかん")
        XCTAssertEqual(state.targetText, "み")
    }

    func testRightArrowExtendsTargetUpToTheEnd() {
        type("かんじ")
        state.moveCursor(-2)
        XCTAssertEqual(state.targetText, "か")
        state.moveCursor(1)
        XCTAssertEqual(state.targetText, "かん")
        state.moveCursor(1)
        state.moveCursor(1)
        XCTAssertEqual(state.targetText, "かんじ")
    }

    func testArrowsMoveCursorWhenNotComposing() {
        proxy.reset(before: "ab", after: "c")
        state.moveCursor(-1)
        XCTAssertEqual(proxy.before, "a")
        XCTAssertEqual(proxy.after, "bc")
        state.moveCursor(1)
        state.moveCursor(1)
        XCTAssertEqual(proxy.before, "abc")
        XCTAssertEqual(proxy.after, "")
    }

    func testRangeAdjustmentInPanelKeepsSelectionOnFirstCandidate() {
        type("かんじ")
        state.space()
        state.nextCandidate()
        state.moveCursor(-1)
        XCTAssertTrue(state.isCandidatePanelOpen)
        XCTAssertEqual(state.selectedCandidate, 0)
        XCTAssertEqual(state.targetText, "かん")
        XCTAssertTrue(proxy.marked.hasSuffix("じ"), "範囲の外の「じ」がひらがなのまま残らない: \(proxy.marked)")
    }
}

/// When the candidate covers only part of the input (partial commit). Previously the remainder disappeared or was entered twice
final class PartialCommitTests: KeyboardStateTestCase {
    private let reading = "あいしゃせいしん"

    func testTappingCandidateForFirstPartKeepsRestComposing() {
        type(reading)
        state.moveCursor(-4)
        XCTAssertEqual(state.targetText, "あいしゃ")
        let candidate = state.candidates[0].text
        state.tapBarItem(0)
        XCTAssertEqual(proxy.committed, candidate)
        XCTAssertTrue(state.isComposing)
        // Only the trailing part of the reading remains as is (it does not disappear or get doubled)
        XCTAssertTrue(reading.hasSuffix(proxy.marked), "残りが読みの後ろの部分でない: \(proxy.marked)")
        XCTAssertTrue(proxy.marked.hasSuffix("せいしん"), "残りが失われた: \(proxy.marked)")
        let rest = proxy.marked
        state.commitAsIs()
        XCTAssertEqual(proxy.committed, candidate + rest)
        XCTAssertEqual(proxy.marked, "")
    }

    func testCommittingRestAfterPartialCommitConvertsOnlyTheRest() {
        type(reading)
        state.moveCursor(-4)
        let first = state.candidates[0].text
        state.tapBarItem(0)
        // The candidates for the remainder are made from the remaining reading
        XCTAssertEqual(state.targetText, proxy.marked)
        let second = state.candidates[0].text
        state.tapBarItem(0)
        XCTAssertEqual(proxy.committed, first + second)
        XCTAssertFalse(state.isComposing)
    }

    func testPartialCommitInPanelContinuesWithRest() {
        type(reading)
        state.space()
        state.moveCursor(-4)
        let first = state.candidates[0].text
        state.enter()
        XCTAssertEqual(proxy.committed, first)
        // The list stays open, with the first candidate of the remainder selected
        XCTAssertTrue(state.isCandidatePanelOpen)
        XCTAssertEqual(state.selectedCandidate, 0)
        let second = state.candidates[0].text
        XCTAssertEqual(proxy.marked, second)
        state.enter()
        XCTAssertEqual(proxy.committed, first + second)
        XCTAssertEqual(proxy.marked, "")
        XCTAssertFalse(state.isCandidatePanelOpen)
    }

    func testDeletingAfterPartialCommitOnlyTouchesTheRest() {
        type(reading)
        state.moveCursor(-4)
        let first = state.candidates[0].text
        state.tapBarItem(0)
        let rest = proxy.marked
        state.delete()
        XCTAssertEqual(proxy.committed, first)
        XCTAssertEqual(proxy.marked, String(rest.dropLast()))
    }
}

/// When the app empties the text field (for example, sent without committing in LINE)
final class ExternalTextChangeTests: KeyboardStateTestCase {
    func testClearedFieldDiscardsComposition() {
        type("あい")
        proxy.clearByHostApp()
        state.handleExternalTextChange()
        XCTAssertFalse(state.isComposing)
        // The next typed characters do not include the already-sent text again
        state.inputKana("う")
        XCTAssertEqual(proxy.marked, "う")
        XCTAssertEqual(proxy.committed, "")
        state.commitAsIs()
        XCTAssertEqual(proxy.committed, "う")
    }

    /// Moving to another field leaves the composing text unconfirmed in the first one: it is still there after coming back,
    /// from a field with or without text being composed
    func testTextLeftUnconfirmedInAnotherFieldIsKept() {
        for composesInTheOther in [true, false] {
            proxy.reset()
            type("あい")
            let first = proxy.leaveField()
            state.handleExternalTextChange()
            XCTAssertFalse(state.isComposing)
            proxy.enter(.init())
            state.handleExternalTextChange()
            if composesInTheOther { type("か") }
            _ = proxy.leaveField()
            state.handleExternalTextChange()
            proxy.enter(first)
            state.handleExternalTextChange()
            type("う")
            XCTAssertEqual(proxy.committed, "あい")
            XCTAssertEqual(proxy.marked, "う")
            state.commitAsIs()
        }
    }

    /// The app emptied the field without iOS telling the keyboard (seen in a chat app's input field):
    /// the next key starts over instead of putting the old composing text back
    func testFieldClearedWithoutNoticeIsNoticedAtTheNextKey() {
        type("あい")
        proxy.clearByHostApp()
        state.inputKana("う")
        XCTAssertEqual(proxy.marked, "う")
        XCTAssertEqual(proxy.committed, "")
    }

    func testDeleteAfterFieldClearedWithoutNoticePutsNothingBack() {
        type("あい")
        proxy.clearByHostApp()
        state.delete()
        XCTAssertFalse(state.isComposing)
        XCTAssertEqual(proxy.marked, "")
        XCTAssertEqual(proxy.committed, "")
    }

    func testModifierAfterFieldClearedWithoutNoticePutsNothingBack() {
        type("あい")
        proxy.clearByHostApp()
        state.modifyLastCharacter()
        XCTAssertFalse(state.isComposing)
        XCTAssertEqual(proxy.marked, "")
    }

    /// Tapping inside the composing text moves the field's cursor there: the next character goes to that place
    func testTapInsideComposingTextMovesTheCursorThere() {
        proxy.reset(before: "前", after: "後")
        type("こんにちは")
        proxy.tapInMarkedText(at: 2)
        state.handleExternalTextChange()
        state.inputKana("こ")
        XCTAssertEqual(proxy.marked, "こんこにちは")
        XCTAssertEqual(state.targetText, "こんこ")
        XCTAssertEqual(proxy.committed, "前後")
    }

    /// The same when iOS did not tell the keyboard about the tap: the key notices
    func testTapInsideComposingTextIsNoticedAtTheNextKey() {
        type("こんにちは")
        proxy.tapInMarkedText(at: 2)
        state.inputKana("こ")
        XCTAssertEqual(proxy.marked, "こんこにちは")
    }

    func testDeleteAfterTapInsideComposingTextDeletesBeforeTheCursor() {
        type("こんにちは")
        proxy.tapInMarkedText(at: 2)
        state.handleExternalTextChange()
        state.delete()
        XCTAssertEqual(proxy.marked, "こにちは")
    }

    func testCursorAtTheEndOfComposingTextChangesNothing() {
        proxy.reset(before: "ここ", after: "ここ")
        type("ここ")
        state.handleExternalTextChange()
        state.inputKana("に")
        XCTAssertEqual(proxy.marked, "ここに")
    }

    /// After the cursor keys shrank the range, a change in the field does not move the cursor back
    func testRangeShrunkWithTheCursorKeysStaysAfterAChange() {
        type("こんにちは")
        state.moveCursor(-2)
        state.handleExternalTextChange()
        XCTAssertEqual(state.targetText, "こんに")
    }

    func testTappedPosition() {
        XCTAssertEqual(ComposingCursor.tappedPosition(in: "こんにちは", before: "前こん", after: "にちは後", current: 5), 2)
        // The field agrees with us
        XCTAssertNil(ComposingCursor.tappedPosition(in: "こんにちは", before: "前こんにちは", after: "後", current: 5))
        XCTAssertNil(ComposingCursor.tappedPosition(in: "こんにちは", before: "前こん", after: "にちは後", current: 2))
        // The text around the cursor is not the composing text
        XCTAssertNil(ComposingCursor.tappedPosition(in: "こんにちは", before: "前", after: "後", current: 5))
        // The start and the end are left alone
        XCTAssertNil(ComposingCursor.tappedPosition(in: "こんにちは", before: "前", after: "こんにちは後", current: 5))
        XCTAssertNil(ComposingCursor.tappedPosition(in: "こんにちは", before: "こんにちは", after: "", current: 3))
        // Repeated characters: our own place also fits, so nothing moves
        XCTAssertNil(ComposingCursor.tappedPosition(in: "ここ", before: "ここ", after: "こ", current: 2))
        XCTAssertNil(ComposingCursor.tappedPosition(in: "あ", before: "", after: "あ", current: 1))
    }

    func testChangeWithTextStillInFieldKeepsComposition() {
        proxy.reset(before: "前")
        type("あい")
        state.handleExternalTextChange()
        XCTAssertTrue(state.isComposing)
        XCTAssertEqual(proxy.marked, "あい")
    }

    func testChangeWhileNotComposingDoesNothing() {
        proxy.reset(before: "abc")
        state.handleExternalTextChange()
        XCTAssertFalse(state.isComposing)
        XCTAssertEqual(proxy.committed, "abc")
    }
}

/// The "゛゜小" key
final class KanaModifierTests: KeyboardStateTestCase {
    func testVariantTable() {
        XCTAssertEqual(KanaTable.nextVariant(of: "つ"), "っ")
        XCTAssertEqual(KanaTable.nextVariant(of: "っ"), "づ")
        XCTAssertEqual(KanaTable.nextVariant(of: "づ"), "つ")
        XCTAssertEqual(KanaTable.nextVariant(of: "う"), "ぅ")
        XCTAssertEqual(KanaTable.nextVariant(of: "ぅ"), "ゔ")
        XCTAssertEqual(KanaTable.nextVariant(of: "や"), "ゃ")
        XCTAssertEqual(KanaTable.nextVariant(of: "ゃ"), "や")
        XCTAssertNil(KanaTable.nextVariant(of: "ん"))
        XCTAssertNil(KanaTable.nextVariant(of: "a"))
    }

    func testModifiesOnlyLastCharacter() {
        type("しよ")
        state.modifyLastCharacter()
        XCTAssertEqual(proxy.marked, "しょ")
        state.modifyLastCharacter()
        XCTAssertEqual(proxy.marked, "しよ")
    }

    /// The flicks of the key: the mark comes on whatever the character has now
    func testFlickedMarks() {
        type("は")
        state.modifyLastCharacter(mark: "゜")
        XCTAssertEqual(proxy.marked, "ぱ")
        state.modifyLastCharacter(mark: "゛")
        XCTAssertEqual(proxy.marked, "ば")
        state.modifyLastCharacter(mark: "゛")
        XCTAssertEqual(proxy.marked, "ば")
        type("か")
        state.modifyLastCharacter(mark: "゜")
        XCTAssertEqual(proxy.marked, "ばか")
    }

    func testCharacterWithoutVariantIsUnchanged() {
        type("ん")
        state.modifyLastCharacter()
        XCTAssertEqual(proxy.marked, "ん")
    }

    func testDoesNothingWhenNotComposing() {
        proxy.reset(before: "は")
        state.modifyLastCharacter()
        XCTAssertEqual(proxy.committed, "は")
        XCTAssertFalse(state.isComposing)
    }

    /// When the range was shrunk with an arrow, switch the character just before the cursor
    func testModifiesCharacterBeforeCursor() {
        type("はは")
        state.moveCursor(-1)
        state.modifyLastCharacter()
        XCTAssertEqual(proxy.marked, "ばは")
    }
}

/// Tests that record behaviors of concern (which may be product bugs)
final class SuspiciousConversionTests: KeyboardStateTestCase {
    /// Even when the range is shrunk to "かん" with an arrow, prediction candidates that include a reading beyond the range, such as "感じ" (じ), appear.
    /// Choosing one leaves the remaining "じ" composing, and committing gives "感じじ"
    func testPredictionBeyondNarrowedRangeDuplicatesRest() {
        type("かんじ")
        state.moveCursor(-1)
        XCTAssertEqual(state.targetText, "かん")
        // While the range is being shrunk, do not show prediction candidates that include beyond the range
        XCTAssertFalse(state.candidates.contains { $0.text == "感じ" })
        XCTAssertFalse(state.candidates.isEmpty)
        // Once the range is restored to the whole, they may appear again (whether they do depends on the dictionary)
        state.moveCursor(1)
        XCTAssertEqual(state.targetText, "かんじ")
    }
}

/// Check with logic alone the same steps as the UI test (KeyboardKanaUITests)
final class PanelRangeSequenceTests: KeyboardStateTestCase {
    func testShrinkTwiceThenConfirmKeepsPanelForRest() {
        type("かんじ")
        state.space()
        state.moveCursor(-1)
        state.moveCursor(-1)
        XCTAssertEqual(state.targetText, "か")
        XCTAssertTrue(proxy.marked.hasSuffix("んじ"), proxy.marked)
        state.enter()
        XCTAssertTrue(state.isComposing, "残りの変換に続かない（確定: \(proxy.committed)）")
        XCTAssertTrue(state.isCandidatePanelOpen)
        XCTAssertFalse(state.candidates.isEmpty)
        let prefix = proxy.committed
        state.enter()
        XCTAssertFalse(state.isComposing)
        XCTAssertTrue(proxy.committed.hasPrefix(prefix))
        XCTAssertGreaterThan(proxy.committed.count, prefix.count)
    }

    func testShrinkOnceThenConfirm() {
        type("かんじ")
        state.space()
        state.moveCursor(-1)
        XCTAssertEqual(state.targetText, "かん")
        let selected = state.candidates[0]
        state.enter()
        // When a candidate that includes beyond the range, such as "感じ", is first, the remaining "じ" is duplicated (SuspiciousConversionTests)
        XCTAssertTrue(state.isComposing, "残りの変換に続かない（確定: \(proxy.committed)、選んだ候補: \(selected.text)）")
    }
}

/// Candidate requests run on the converter queue, so typing does not wait for conversion
final class BackgroundConversionTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        KeyboardState.convertsInBackground = true
    }

    override func tearDown() async throws {
        try await super.tearDown()
        KeyboardState.convertsInBackground = false
    }

    /// Let the main queue run the blocks that show finished requests
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(300))
    }

    func testCandidatesArriveForTheLatestText() async throws {
        type("かんじ")
        // The composing text is shown right away; the candidates come when the request finishes
        XCTAssertEqual(proxy.marked, "かんじ")
        state.waitForCandidates()
        XCTAssertTrue(state.candidates.contains { $0.text == "漢字" }, "\(state.candidates.map(\.text))")
        try await settle()
        // A late block for an older request does not replace them
        XCTAssertTrue(state.candidates.contains { $0.text == "漢字" })
    }

    func testConvertRightAfterTypingSelectsACandidateForTheCurrentText() {
        type("かんじ")
        state.space()
        XCTAssertEqual(state.selectedCandidate, 0)
        XCTAssertTrue(state.candidates.contains { $0.text == "漢字" })
        XCTAssertEqual(proxy.marked, state.candidates[0].text)
    }

    func testCommitBeforeCandidatesArriveLeavesNothingBehind() async throws {
        type("かんじ")
        state.enter()
        XCTAssertEqual(proxy.committed, "かんじ")
        try await settle()
        // The request that was still running is not shown after the commit
        XCTAssertEqual(proxy.marked, "")
        XCTAssertTrue(state.candidates.isEmpty)
        XCTAssertFalse(state.isComposing)
    }

    func testTapOnAnOlderListChoosesTheSameCandidate() async throws {
        type("かんじ")
        state.waitForCandidates()
        let index = try XCTUnwrap(state.candidates.firstIndex { $0.text == "漢字" })
        // Typing more starts a new request; the tap lands on the list still on screen
        state.inputKana("を")
        state.tapCandidate(index)
        XCTAssertEqual(proxy.committed, "漢字")
        state.waitForCandidates()
        XCTAssertEqual(state.composingText, "を")
    }
}

/// Typo correction (dakuten the user may have forgotten) and the typed reading side by side
final class TypoCorrectionRankingTests: KeyboardStateTestCase {
    private func texts(_ count: Int) -> [String] {
        state.candidates.prefix(count).map(\.text)
    }

    /// Symbols the user put on the kana keys' flicks (FlickSymbols) are typed into the reading, whatever they are
    func testChosenSymbolsInTheReadingAreKept() {
        for (symbol, end) in [("(", ")"), ("（", "）"), ("→", "/"), ("👍", "1")] {
            type(symbol + "かんじ" + end)
            XCTAssertEqual(proxy.marked, symbol + "かんじ" + end)
            XCTAssertFalse(state.candidates.isEmpty, symbol)
            state.enter()
            XCTAssertEqual(proxy.committed, symbol + "かんじ" + end)
            proxy.reset(before: "")
        }
    }

    func testTypedReadingIsOfferedNearTheTop() {
        // "たった" was typed: the corrected "だった" may stay first, but conversions of "たった" come right after
        type("じかんたったから")
        XCTAssertTrue(texts(4).contains("時間経ったから"), "\(texts(6))")
        // The doubly corrected "がら" is no longer second
        XCTAssertNotEqual(state.candidates[1].text, "時間だったがら", "\(texts(6))")
    }

    func testForgottenDakutenIsStillCorrectedFirst() {
        type("ありかとう")
        XCTAssertEqual(state.candidates.first?.text, "ありがとう", "\(texts(6))")
        state.commitAsIs()
        type("てんしゃにのる")
        XCTAssertEqual(state.candidates.first?.text, "電車に乗る", "\(texts(6))")
    }

    func testNoDuplicateCandidates() {
        type("てがみをかいた")
        let all = state.candidates.map(\.text)
        XCTAssertEqual(all.count, Set(all).count, "\(all)")
        XCTAssertEqual(all.first, "手紙を書いた")
    }
}

/// Symbols offered for Japanese punctuation
final class PunctuationCandidateTests: KeyboardStateTestCase {
    func testCommaOffersMiddleDotButNotBullet() {
        type("、")
        let all = state.candidates.map(\.text)
        XCTAssertEqual(all.first, "、", "\(all)")
        XCTAssertTrue(all.contains("・"), "\(all)")
        XCTAssertFalse(all.contains { $0.contains("•") }, "\(all)")
    }

    func testPeriodDoesNotOfferBullet() {
        type("。")
        let all = state.candidates.map(\.text)
        XCTAssertFalse(all.contains { $0.contains("•") }, "\(all)")
    }
}

/// Zenzai (turned on in the settings; needs the model bundled by .github/scripts/fetch-zenzai-model.sh)
final class ZenzaiConversionTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        try XCTSkipIf(ZenzaiModel.small.url == nil, "このビルドには Zenzai のモデルがない")
        // Loading the model and running it on the simulator's CPU takes a while
        executionTimeAllowance = 600
        KeyboardSettings.zenzaiEnabled = true
        state.reloadSettings()
    }

    override func tearDown() async throws {
        KeyboardSettings.zenzaiEnabled = false
        try await super.tearDown()
    }

    func testZenzaiReadsWordCombinations() {
        type("じかんたったから")
        XCTAssertEqual(state.candidates.first?.text, "時間経ったから", "\(state.candidates.prefix(5).map(\.text))")
    }

    /// The other model takes over the next time the keyboard appears
    func testChangingTheModel() throws {
        try XCTSkipIf(ZenzaiModel.xsmall.url == nil, "このビルドには Zenzai の小さいモデルがない")
        defer { KeyboardSettings.zenzaiModel = .small }
        for model in [ZenzaiModel.small, .xsmall] {
            KeyboardSettings.zenzaiModel = model
            state.reloadSettings()
            type("じかんたったから")
            XCTAssertEqual(state.candidates.first?.text, "時間経ったから", "\(model.rawValue): \(state.candidates.prefix(5).map(\.text))")
            // Deleted, not committed: committed text would be the context of the next one, and decide its spelling
            while state.isComposing { state.delete() }
        }
    }

    func testForgottenDakutenStillOffered() {
        type("ありかとう")
        XCTAssertTrue(state.candidates.prefix(3).contains { $0.text == "ありがとう" }, "\(state.candidates.prefix(5).map(\.text))")
    }
}

/// Zenzai's first candidate is used only when its reading matches what was typed
final class ZenzaiReadingGuardTests: XCTestCase {
    func testReadingFitsTypedTextOrItsStart() {
        XCTAssertTrue(AzooKeyEngine.reading("ドウイウ", fits: "どういう"))
        XCTAssertTrue(AzooKeyEngine.reading("ジカン", fits: "じかんたったから"))
        XCTAssertFalse(AzooKeyEngine.reading("デキタッポイ", fits: "どういう"))
        XCTAssertFalse(AzooKeyEngine.reading("ソレダト", fits: "へんな"))
        XCTAssertFalse(AzooKeyEngine.reading("ドウイウコト", fits: "どういう"))
        XCTAssertFalse(AzooKeyEngine.reading("", fits: "どういう"))
    }

    /// A prediction (the reading goes beyond what was typed) is told apart from a reading that does not match at all
    func testPredictionIsToldApartFromMismatch() {
        XCTAssertEqual(AzooKeyEngine.fit("ドウイウ", typed: "どういう"), .fits)
        XCTAssertEqual(AzooKeyEngine.fit("ジカン", typed: "じかんたったから"), .fits)
        XCTAssertEqual(AzooKeyEngine.fit("ヘンカ", typed: "へん"), .prediction)
        XCTAssertEqual(AzooKeyEngine.fit("ドウイウコト", typed: "どういう"), .prediction)
        XCTAssertEqual(AzooKeyEngine.fit("デキタッポイ", typed: "どういう"), .mismatch)
        XCTAssertEqual(AzooKeyEngine.fit("ソレダト", typed: "へんな"), .mismatch)
        XCTAssertEqual(AzooKeyEngine.fit("", typed: "どういう"), .mismatch)
    }

    /// The log line has only lengths and flags, not the text typed or the candidate
    func testMismatchLogHasNoText() {
        let line = AzooKeyEngine.mismatchLog(
            ruby: "デキタッポイ",
            candidateCount: 6,
            origin: "辞書",
            typed: "どういう",
            detail: .init(requestNumber: 3, afterPartialCommit: true, wholeText: true, leftContextCount: 12, inCorrectedList: false, skippedPredictions: 2)
        )
        XCTAssertTrue(line.contains("入力4文字、読み6文字、先頭の一致0文字、候補6文字"), line)
        XCTAssertTrue(line.contains("辞書由来、入力を始めて3回目、部分確定の直後、全体を変換、左文脈12文字、誤り訂正側の候補にない、この間に予測で使わなかった1番目2回"), line)
        for text in ["どういう", "ドウイウ", "出来", "デキタ"] {
            XCTAssertFalse(line.contains(text), line)
        }
    }
}

/// The two converters share the learning files: the typo-correcting one writes them, the other only reads them.
/// The reading one must not keep the index of the files it read first (it pointed at other words after a save: それだと → できたっぽい)
final class SharedLearningTests: XCTestCase {
    func testLearnedCandidatesKeepTheirReadingsAfterLearningIsSaved() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("shared-learning-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        func learn(_ readings: [String], with engine: AzooKeyEngine) {
            for kana in readings {
                if let first = engine.candidates(for: ConversionRequest(reading: kana)).first {
                    engine.commit(first, learns: true)
                }
                engine.endComposition()
            }
        }

        // Learned in an earlier session (another process), so the files exist when the keyboard starts
        learn(["できたっぽい", "へんなかんじ", "じかんだった", "あしたのかいぎ", "それってどう"], with: AzooKeyEngine(learningDirectory: directory))

        let engine = AzooKeyEngine(learningDirectory: directory)
        // Both converters read the learning now
        _ = engine.candidates(for: ConversionRequest(reading: "それ"))
        engine.endComposition()
        // New words are learned and saved
        learn(["かいぎのしりょう", "しりょうをおくる", "りょうかいです", "ありがとうございます", "よろしくおねがいします", "きのうかったほん", "でんしゃがおくれてる"], with: engine)

        for kana in ["それだと", "かい", "きょうはいいてんき", "どういう", "へんな", "あした"] {
            for count in 1...kana.count {
                let typed = String(kana.prefix(count))
                for candidate in engine.candidates(for: ConversionRequest(reading: typed)) where engine.isLearned(candidate) {
                    let reading = candidate.reading ?? ""
                    XCTAssertEqual(Self.folded(reading.first), Self.folded(typed.first), "\(typed) → \(candidate.text)（\(reading)）")
                }
                engine.endComposition()
            }
        }
    }

    /// The first kana without dakuten and as a large kana (typo correction reads た as だ and つ as っ)
    private static func folded(_ character: Character?) -> String {
        guard let character else { return "" }
        let katakana = String(character).applyingTransform(.hiraganaToKatakana, reverse: false) ?? String(character)
        let base = String(katakana.decomposedStringWithCanonicalMapping.unicodeScalars.filter { $0 != "\u{3099}" && $0 != "\u{309A}" })
        let small: [String: String] = ["ァ": "ア", "ィ": "イ", "ゥ": "ウ", "ェ": "エ", "ォ": "オ", "ッ": "ツ", "ャ": "ヤ", "ュ": "ユ", "ョ": "ヨ", "ヮ": "ワ"]
        return small[base] ?? base
    }
}

/// Mozc chosen in the settings (needs mozc.data, bundled by .github/scripts/fetch-mozc.sh)
final class MozcConversionTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        KeyboardSettings.conversionEngine = .mozc
        state.reloadSettings()
    }

    override func tearDown() async throws {
        // The engine is switched only when not composing, so finish what was being typed first
        state.commitAsIs()
        KeyboardSettings.conversionEngine = .azooKey
        state.reloadSettings()
        try await super.tearDown()
    }

    func testConvertsWithMozc() {
        type("かんじ")
        let texts = state.candidates.prefix(8).map(\.text)
        XCTAssertTrue(state.candidates.contains { $0.text == "漢字" }, "\(texts)")
        // The reading itself is not near the front (the confirm key commits it as typed)
        XCTAssertFalse(state.candidates.prefix(3).contains { $0.text == "かんじ" }, "\(texts)")
    }

    /// A word written in hiragana comes first, also with a question mark (not ドレクライ？), with Zenzai too
    func testHiraganaWordComesFirst() {
        // Loading the Zenzai model and running it on the simulator's CPU takes a while
        executionTimeAllowance = 600
        for zenzai in [false, true] where !zenzai || ZenzaiModel.small.url != nil {
            KeyboardSettings.zenzaiEnabled = zenzai
            state.reloadSettings()
            for reading in ["どれくらい", "どれくらい？"] {
                type(reading)
                XCTAssertEqual(state.candidates.first?.text, reading, "Zenzai \(zenzai): \(state.candidates.prefix(5).map(\.text))")
                state.commitAsIs()
            }
        }
        KeyboardSettings.zenzaiEnabled = false
        state.reloadSettings()
    }

    func testCommitsAndContinuesWithTheRest() {
        type("かんじ")
        state.space()
        state.moveCursor(-1)
        XCTAssertEqual(state.targetText, "かん")
        XCTAssertFalse(state.candidates.isEmpty)
        state.enter()
        // The candidate covers かん only, so じ is still being typed
        XCTAssertTrue(state.isComposing, "確定: \(proxy.committed)")
    }
}
