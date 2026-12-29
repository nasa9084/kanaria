import XCTest
@testable import KeyboardTestHost

/// Japanese on QWERTY in romaji, as in Kanaria Dev
final class RomajiKeyboardTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        RomajiSetting.isOn = true
        KeyboardState.makeLetterInput = RomajiLetterInput.makeIfOn
        state = KeyboardState()
        state.proxyOverride = proxy
        state.toggleLayout()
    }

    override func tearDown() async throws {
        try await super.tearDown()
        RomajiSetting.isOn = false
    }

    private func press(_ letters: String) {
        for letter in letters { state.inputQwerty(String(letter)) }
    }

    func testQwertyStartsInJapaneseAndCyclesThroughThree() {
        XCTAssertEqual(state.layout, .qwerty)
        XCTAssertEqual(state.tab, .kana)
        XCTAssertEqual(KeyboardState().tab, .kana)
        state.switchTab()
        XCTAssertEqual(state.tab, .english)
        state.switchTab()
        XCTAssertEqual(state.tab, .number)
        state.switchTab()
        XCTAssertEqual(state.tab, .kana)
    }

    func testAsciiFieldsStartInEnglish() {
        state.prepare(for: .emailAddress)
        XCTAssertEqual(state.tab, .english)
        state.prepare(for: .default)
        XCTAssertEqual(state.tab, .kana)
    }

    func testTurningItOffAndOn() {
        RomajiSetting.isOn = false
        state.reloadSettings()
        XCTAssertEqual(state.tab, .english)
        XCTAssertEqual(state.nextTab, .number)
        press("ka")
        XCTAssertEqual(proxy.committed, "ka")
        RomajiSetting.isOn = true
        state.reloadSettings()
        XCTAssertEqual(state.tab, .kana)
    }

    // Needs the words of azooKey
    #if os(iOS)
    func testTypingAndConverting() {
        press("kanji")
        XCTAssertEqual(proxy.marked, "かんじ")
        XCTAssertTrue(state.barItems.contains("漢字"))
        state.space()
        XCTAssertTrue(state.isCandidatePanelOpen)
        let first = state.barItems[0]
        state.enter()
        XCTAssertTrue(proxy.committed.hasPrefix(first))
    }
    #endif

    func testFirstLetterHasNoCandidates() {
        press("k")
        XCTAssertEqual(proxy.marked, "k")
        XCTAssertTrue(state.isComposing)
        XCTAssertEqual(state.barItems, [])
        state.delete()
        XCTAssertFalse(state.isComposing)
        XCTAssertEqual(proxy.marked, "")
        press("a")
        XCTAssertEqual(proxy.marked, "あ")
    }

    // Needs the words of azooKey
    #if os(iOS)
    func testCandidatesReadNAsKana() throws {
        press("hon")
        XCTAssertEqual(proxy.marked, "ほn")
        let index = try XCTUnwrap(state.barItems.firstIndex(of: "本"))
        state.tapBarItem(index)
        XCTAssertEqual(proxy.committed, "本")
        XCTAssertFalse(state.isComposing)
    }
    #endif

    // Needs the words of azooKey
    #if os(iOS)
    func testChoosingLeavesThePendingLetter() throws {
        press("kikaik")
        XCTAssertEqual(proxy.marked, "きかいk")
        let index = try XCTUnwrap(state.barItems.firstIndex(of: "機械"))
        state.tapBarItem(index)
        XCTAssertEqual(proxy.before, "機械")
        XCTAssertEqual(proxy.marked, "k")
        press("a")
        XCTAssertEqual(proxy.marked, "か")
    }
    #endif

    func testEnterAndSwitchingFinishN() {
        press("hon")
        state.enter()
        XCTAssertEqual(proxy.committed, "ほん")
        press("hon")
        state.switchTab()
        XCTAssertEqual(proxy.committed, "ほんほん")
        press("hon")
        XCTAssertEqual(proxy.committed, "ほんほんhon")
    }

    func testCursorKeyFinishesN() {
        press("kan")
        state.moveCursor(-1)
        XCTAssertEqual(proxy.marked, "かん")
        XCTAssertEqual(state.targetText, "か")
        press("ki")
        XCTAssertEqual(proxy.marked, "かきん")
    }

    func testTappingInTheTextFinishesN() {
        press("sakan")
        proxy.tapInMarkedText(at: 1)
        press("ki")
        XCTAssertEqual(proxy.marked, "さきかん")
    }

    func testKanaKeysGoOnWithTheText() {
        press("ra")
        state.inputKana("ー")
        press("men")
        state.inputKana("、")
        XCTAssertEqual(proxy.marked, "らーめん、")
    }

    func testDigitsCommit() {
        press("dai1")
        XCTAssertEqual(proxy.committed, "だい1")
        XCTAssertFalse(state.isComposing)
    }

    func testShiftTypesLetters() {
        state.toggleShift()
        press("swift")
        XCTAssertEqual(proxy.marked, "Swift")
        XCTAssertEqual(state.shift, .off)
        state.enter()
        XCTAssertEqual(proxy.committed, "Swift")
        press("de")
        XCTAssertEqual(proxy.marked, "で")
    }
}
