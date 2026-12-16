import XCTest
@testable import KeyboardTestHost

/// Turning a reading into half-width katakana, and where the candidate goes
final class HalfWidthKatakanaTests: XCTestCase {
    func testConvertsKanaWithMarksAndLongVowel() {
        XCTAssertEqual(HalfWidthKatakana.convert("いいはなしだなー"), "ｲｲﾊﾅｼﾀﾞﾅｰ")
        XCTAssertEqual(HalfWidthKatakana.convert("ぱんだ"), "ﾊﾟﾝﾀﾞ")
        XCTAssertEqual(HalfWidthKatakana.convert("ゔぁいおりん"), "ｳﾞｧｲｵﾘﾝ")
        XCTAssertEqual(HalfWidthKatakana.convert("きゃっと"), "ｷｬｯﾄ")
        XCTAssertEqual(HalfWidthKatakana.convert("をん"), "ｦﾝ")
        XCTAssertEqual(HalfWidthKatakana.convert("カタカナ"), "ｶﾀｶﾅ")
        XCTAssertEqual(HalfWidthKatakana.convert("はい、そう。"), "ﾊｲ､ｿｳ｡")
        XCTAssertEqual(HalfWidthKatakana.convert("「あ」・い"), "｢ｱ｣･ｲ")
    }

    /// All 46 plain kana and the small ones map to one half-width character each
    func testEveryPlainKanaHasOneCharacter() {
        let kana = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんぁぃぅぇぉゃゅょっ"
        let half = HalfWidthKatakana.convert(kana)
        XCTAssertEqual(half?.count, kana.count)
        XCTAssertTrue(half?.unicodeScalars.allSatisfy { (0xFF61...0xFF9F).contains($0.value) } ?? false)
    }

    /// A reading with letters, digits, kanji or kana that have no half-width form gets none
    func testNoCandidateWhenSomeCharacterHasNoHalfWidthForm() {
        for reading in ["かn", "あ1", "漢字", "ゐる", "ゑ", "ゕ", "ヶ", "ゎ", "", "ー", "、", "。ー"] {
            XCTAssertNil(HalfWidthKatakana.convert(reading), reading)
        }
    }

    func testPlacedRightAfterFullWidthKatakana() {
        let candidates = ["いい話だなー", "いいはなしだなー", "イイハナシダナー", "飯"].map(Self.candidate)
        let result = HalfWidthKatakana.adding(to: candidates, reading: "いいはなしだなー").map(\.text)
        XCTAssertEqual(result, ["いい話だなー", "いいはなしだなー", "イイハナシダナー", "ｲｲﾊﾅｼﾀﾞﾅｰ", "飯"])
    }

    func testAppendedWhenThereIsNoFullWidthKatakana() {
        let candidates = ["漢字", "感じ"].map(Self.candidate)
        let result = HalfWidthKatakana.adding(to: candidates, reading: "かんじ")
        XCTAssertEqual(result.map(\.text), ["漢字", "感じ", "ｶﾝｼﾞ"])
        guard case .halfWidthKatakana = result.last?.source else {
            return XCTFail("\(String(describing: result.last?.source))")
        }
    }

    func testNotAddedTwiceOrForOtherReadings() {
        let candidates = ["ｶﾝｼﾞ", "漢字"].map(Self.candidate)
        XCTAssertEqual(HalfWidthKatakana.adding(to: candidates, reading: "かんじ").map(\.text), ["ｶﾝｼﾞ", "漢字"])
        XCTAssertEqual(HalfWidthKatakana.adding(to: candidates, reading: "かn").map(\.text), ["ｶﾝｼﾞ", "漢字"])
    }

    private static func candidate(_ text: String) -> ConversionCandidate {
        ConversionCandidate(text: text, composingCount: .surfaceCount(text.count), source: .mozc(id: 0))
    }
}

/// Half-width katakana among the keyboard's candidates (on by default, off in the settings)
final class HalfWidthKatakanaConversionTests: KeyboardStateTestCase {
    override func tearDown() async throws {
        KeyboardSettings.halfWidthKatakana = true
        try await super.tearDown()
    }

    func testOfferedAfterFullWidthKatakanaAndNeverFirst() {
        type("いいはなしだなー")
        let texts = state.candidates.map(\.text)
        let index = texts.firstIndex(of: "ｲｲﾊﾅｼﾀﾞﾅｰ")
        XCTAssertNotNil(index, "\(texts)")
        XCTAssertNotEqual(index, 0, "\(texts)")
        if let katakana = texts.firstIndex(of: "イイハナシダナー") {
            XCTAssertEqual(index, katakana + 1, "\(texts)")
        }
    }

    func testChoosingItEntersHalfWidthKatakana() {
        type("かんじ")
        guard let index = state.candidates.firstIndex(where: { $0.text == "ｶﾝｼﾞ" }) else {
            return XCTFail("\(state.candidates.map(\.text))")
        }
        state.tapCandidate(index)
        XCTAssertEqual(proxy.committed, "ｶﾝｼﾞ")
        XCTAssertFalse(state.isComposing)
    }

    func testNotOfferedWhenTurnedOff() {
        KeyboardSettings.halfWidthKatakana = false
        state.reloadSettings()
        type("かんじ")
        XCTAssertFalse(state.candidates.contains { $0.text == "ｶﾝｼﾞ" }, "\(state.candidates.map(\.text))")
    }
}

/// Half-width katakana with Mozc too (needs mozc.data, bundled by .github/scripts/fetch-mozc.sh)
final class HalfWidthKatakanaMozcTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        KeyboardSettings.conversionEngine = .mozc
        state.reloadSettings()
    }

    override func tearDown() async throws {
        state.commitAsIs()
        KeyboardSettings.conversionEngine = .azooKey
        state.reloadSettings()
        try await super.tearDown()
    }

    func testOfferedAndEnteredWithMozc() {
        type("かんじ")
        let texts = state.candidates.map(\.text)
        guard let index = texts.firstIndex(of: "ｶﾝｼﾞ") else {
            return XCTFail("\(texts)")
        }
        XCTAssertNotEqual(index, 0, "\(texts)")
        state.tapCandidate(index)
        XCTAssertEqual(proxy.committed, "ｶﾝｼﾞ")
        // Mozc's composition was cleared: the next word converts on its own
        type("かんじ")
        XCTAssertTrue(state.candidates.contains { $0.text == "漢字" }, "\(state.candidates.map(\.text))")
    }
}
