import Conversion
import UIKit
import XCTest
@testable import KeyboardTestHost

/// The candidates beside the keys on a wide screen: the widths, the rows, and typing on while one is selected
final class CandidatesBesideTests: KeyboardStateTestCase {
    private let descriptor = EngineDescriptor(id: EngineID(rawValue: "beside"), name: "Beside")

    override func setUp() async throws {
        ConversionEngines.available = [.azooKey, descriptor]
        EngineFactory.available = [EngineFactory(descriptor: descriptor) { _ in PartEngine() }]
        // The engine is shared: go through another one, so that this one is made anew
        KeyboardSettings.conversionEngine = .azooKey
        KeyboardState().reloadSettings()
        KeyboardSettings.conversionEngine = descriptor.id
        KeyboardSettings.wideAlignment = .candidatesRight
        try await super.setUp()
        state.reloadSettings()
        state.setRoom(width: 790, isShort: false)
    }

    override func tearDown() async throws {
        try await super.tearDown()
        KeyboardSettings.all.forEach { $0.reset() }
        KeyboardSettings.conversionEngine = .azooKey
        ConversionEngines.available = [.syrinx, .azooKey, .mozc]
        EngineFactory.available = [.syrinx, .azooKey, .mozc]
        KeyboardState().reloadSettings()
    }

    // MARK: - Widths

    private func beside(
        _ width: CGFloat, _ alignment: KeyboardSettings.WideAlignment = .candidatesRight, keys: CGFloat = 440, matches: Bool = false
    ) -> KeyboardView.Beside? {
        KeyboardView.placement(
            in: width, wide: alignment, wideWidth: keys, sideGap: 150, matchesKeyWidth: matches, outer: .stretch, outerWidth: 400
        ).beside
    }

    func testCandidatesUseTheRestOfTheScreen() {
        XCTAssertEqual(beside(790), .init(isCandidatesOnRight: true, keysWidth: 440, candidatesWidth: 350))
        XCTAssertEqual(beside(790, .candidatesLeft), .init(isCandidatesOnRight: false, keysWidth: 440, candidatesWidth: 350))
        // The keys give way before the candidates get too narrow
        XCTAssertEqual(beside(790, keys: 700), .init(isCandidatesOnRight: true, keysWidth: 590, candidatesWidth: 200))
        XCTAssertEqual(beside(601), .init(isCandidatesOnRight: true, keysWidth: 401, candidatesWidth: 200))
        XCTAssertNil(beside(790, .leading))
        XCTAssertNil(beside(466), "広い画面だけの配置")
    }

    func testCandidatesAsWideAsTheKeys() {
        XCTAssertEqual(beside(790, keys: 340, matches: true), .init(isCandidatesOnRight: true, keysWidth: 340, candidatesWidth: 340))
        // Two of 440pt do not fit
        XCTAssertEqual(beside(790, matches: true), .init(isCandidatesOnRight: true, keysWidth: 395, candidatesWidth: 395))
    }

    // MARK: - Rows

    func testLongCandidatesHaveTheirOwnRow() {
        let long = "今日はとてもいい天気ですね"
        let rows = CandidateRows.rows(["今日", "京", "強", long, "教", "きょう", "凶"], width: 340)
        XCTAssertEqual(rows.map(\.items), [0..<2, 2..<3, 3..<4, 4..<6, 6..<7])
        XCTAssertEqual(rows.map(\.emptyColumns), [0, 1, 0, 0, 1])
        XCTAssertEqual(CandidateRows.rows([], width: 340), [])
        XCTAssertEqual(CandidateRows.rows(["今日", "京"], width: 190).map(\.items), [0..<1, 1..<2])
    }

    // MARK: - Typing while a candidate is selected

    private func convert(_ kana: String) {
        type(kana)
        state.space()
        XCTAssertEqual(state.selectedCandidate, 0)
    }

    func testTypingCommitsTheSelectedCandidate() {
        convert("かんじ")
        XCTAssertEqual(proxy.marked, "〈かんじ〉")
        state.space()
        XCTAssertEqual(state.selectedCandidate, 1, "もう一度押すと、次の候補になる")
        state.space()
        XCTAssertEqual(proxy.marked, "かんじ")
        type("が")
        XCTAssertEqual(proxy.before, "かんじ")
        XCTAssertEqual(proxy.marked, "が")
        XCTAssertNil(state.selectedCandidate)
    }

    /// The rest of a candidate that covers only part goes on with what is typed
    func testTypingAfterAPartialCandidate() {
        convert("かんじ")
        state.nextCandidate()
        XCTAssertEqual(proxy.marked, "［かん］じ")
        type("が")
        XCTAssertEqual(proxy.before, "［かん］")
        XCTAssertEqual(proxy.marked, "じが")
        XCTAssertNil(state.selectedCandidate)
    }

    func testOtherKeysCommitTheSelectedCandidate() {
        convert("かんじ")
        state.inputDirect("1")
        XCTAssertEqual(proxy.before, "〈かんじ〉1")
        XCTAssertFalse(state.isComposing)
    }

    func testDeleteGoesBackToTheTextAsTyped() {
        convert("かんじ")
        state.delete()
        XCTAssertEqual(proxy.marked, "かんじ")
        XCTAssertNil(state.selectedCandidate)
        XCTAssertFalse(state.isCandidatePanelOpen)
        state.delete()
        XCTAssertEqual(proxy.marked, "かん")
    }

    func testModifyChangesTheTextAsTyped() {
        convert("かんし")
        state.modifyLastCharacter(mark: "゛")
        XCTAssertEqual(proxy.marked, "かんじ")
        XCTAssertNil(state.selectedCandidate)
    }

    /// Everywhere else the list covers the keys, and what is committed when the keyboard goes away stays as typed
    func testOtherPositionsAreUnchanged() {
        for (width, alignment) in [(CGFloat(790), KeyboardSettings.WideAlignment.leading), (466, .candidatesRight)] {
            proxy.reset()
            KeyboardSettings.wideAlignment = alignment
            state.reloadSettings()
            state.setRoom(width: width, isShort: false)
            convert("かんじ")
            state.delete()
            XCTAssertEqual(proxy.marked, "〈かん〉")
            state.commitAsIs()
            XCTAssertEqual(proxy.before, "かん")
        }
    }
}
