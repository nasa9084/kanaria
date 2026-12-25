import Conversion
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
        XCTAssertEqual(result.last?.kind, .added)
        XCTAssertNil(result.last?.token)
    }

    func testNotAddedTwiceOrForOtherReadings() {
        let candidates = ["ｶﾝｼﾞ", "漢字"].map(Self.candidate)
        XCTAssertEqual(HalfWidthKatakana.adding(to: candidates, reading: "かんじ").map(\.text), ["ｶﾝｼﾞ", "漢字"])
        XCTAssertEqual(HalfWidthKatakana.adding(to: candidates, reading: "かn").map(\.text), ["ｶﾝｼﾞ", "漢字"])
    }

    private static func candidate(_ text: String) -> ConversionCandidate {
        ConversionCandidate(text: text, coveredCount: text.count, kind: .conversion)
    }
}
