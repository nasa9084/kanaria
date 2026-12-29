import XCTest
@testable import KeyboardTestHost

/// Japanese on QWERTY in romaji, as in Kanaria Dev
final class RomajiKeyboardTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        RomajiSetting.isOn = true
        KeyboardState.makeLetterInput = RomajiLetterInput.makeIfOn
        KeyboardState.boardOrder = { RomajiSetting.boardOrder }
        state = KeyboardState()
        state.proxyOverride = proxy
        state.toggleLayout()
        state.toggleLayout()
    }

    override func tearDown() async throws {
        try await super.tearDown()
        RomajiSetting.isOn = false
        RomajiSetting.boardOrder = KeyboardBoard.allCases
        KeyboardSettings.layouts = .both
    }

    private func press(_ letters: String) {
        for letter in letters { state.inputQwerty(String(letter)) }
    }

    /// The boards of the next presses of the globe key
    private func boards(_ count: Int) -> [KeyboardBoard] {
        (0..<count).map { _ in
            state.toggleLayout()
            return state.board
        }
    }

    func testGlobeKeyGoesFromFlickToEnglishToRomaji() {
        XCTAssertEqual(state.board, .romaji)
        XCTAssertEqual(state.tab, .kana)
        XCTAssertEqual(boards(3), [.flick, .qwerty, .romaji])
        // The one last used is used again
        XCTAssertEqual(KeyboardState().board, .romaji)
        XCTAssertEqual(KeyboardState().tab, .kana)
    }

    func testSwitchKeyGoesBackToTheSameLetters() {
        for (board, tab) in [(KeyboardBoard.romaji, KeyboardState.Tab.kana), (.qwerty, .english)] {
            while state.board != board { state.toggleLayout() }
            XCTAssertEqual(state.tab, tab)
            state.switchTab()
            XCTAssertEqual(state.tab, .number)
            state.switchTab()
            XCTAssertEqual(state.tab, tab)
        }
    }

    func testEnglishStaysEnglish() {
        while state.board != .qwerty { state.toggleLayout() }
        press("kanji")
        XCTAssertEqual(proxy.committed, "kanji")
        XCTAssertFalse(state.isComposing)
    }

    func testOrderCanBeChanged() {
        RomajiSetting.boardOrder = [.romaji, .flick, .qwerty]
        state.reloadSettings()
        XCTAssertEqual(state.board, .romaji)
        XCTAssertEqual(boards(3), [.flick, .qwerty, .romaji])
        RomajiSetting.boardOrder = [.qwerty, .flick, .romaji]
        state.reloadSettings()
        XCTAssertEqual(boards(3), [.qwerty, .flick, .romaji])
        // Without iOS's own globe, the next keyboard comes after the last one, and Kanaria comes back with the first
        var advanced = 0
        state.advanceToNextInputModeOverride = { advanced += 1 }
        state.needsGlobeKey = true
        XCTAssertEqual(boards(3), [.qwerty, .flick, .romaji])
        XCTAssertEqual(advanced, 1)
    }

    func testSavedOrderIsCompleted() {
        XCTAssertEqual(KeyboardBoard.order([.romaji, .romaji]), [.romaji, .flick, .qwerty])
        RomajiSetting.boardOrder = [.romaji, .qwerty, .flick]
        XCTAssertEqual(RomajiSetting.boardOrder, [.romaji, .qwerty, .flick])
        RomajiSetting.boardOrder = KeyboardBoard.allCases
        XCTAssertEqual(RomajiSetting.boardOrder, KeyboardBoard.allCases)
    }

    func testWithOnlyQwertyTheGlobeKeyGoesBetweenTheTwo() {
        KeyboardSettings.layouts = .qwerty
        state.reloadSettings()
        XCTAssertEqual(state.board, .romaji)
        XCTAssertEqual(boards(2), [.qwerty, .romaji])
    }

    func testAsciiFieldsStartInEnglish() {
        state.prepare(for: .emailAddress)
        XCTAssertEqual(state.board, .qwerty)
        state.prepare(for: .default)
        XCTAssertEqual(state.board, .romaji)
        XCTAssertEqual(state.tab, .kana)
    }

    func testTurningItOffAndOn() {
        RomajiSetting.isOn = false
        state.reloadSettings()
        XCTAssertEqual(state.board, .qwerty)
        XCTAssertEqual(boards(2), [.flick, .qwerty])
        press("ka")
        XCTAssertEqual(proxy.committed, "ka")
        // English stays; romaji is one more press away
        RomajiSetting.isOn = true
        state.reloadSettings()
        XCTAssertEqual(state.board, .qwerty)
        XCTAssertEqual(boards(1), [.romaji])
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
        state.toggleLayout()
        XCTAssertEqual(proxy.committed, "ほんほん")
        state.toggleLayout()
        XCTAssertEqual(state.board, .qwerty)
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
