import Conversion
import XCTest
@testable import KeyboardTestHost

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
