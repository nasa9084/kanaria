import XCTest
@testable import KeyboardTestHost

/// Which candidates get the "全角" mark
final class FullWidthMarkTests: XCTestCase {
    func testFullWidthLettersDigitsAndSymbols() {
        for text in ["１", "１２３", "Ａ", "ａｂｃ", "！", "？", "～", "－", "＠", "＃", "（）", "￥", "\u{3000}"] {
            XCTAssertTrue(FullWidthMark.needsMark(text), text)
        }
    }

    func testMixedWithKanaOrKanji() {
        XCTAssertTrue(FullWidthMark.needsMark("１個"))
        XCTAssertTrue(FullWidthMark.needsMark("ＡＢＣ順"))
    }

    func testHalfWidthHasNoMark() {
        for text in ["1", "123", "A", "abc", "!", "?", "~", "-", "@", "#", "()", "¥", " ", "1個"] {
            XCTAssertFalse(FullWidthMark.needsMark(text), text)
        }
    }

    /// Characters that only exist as full width are not confusing, so no mark
    func testJapaneseOnlyCharactersHaveNoMark() {
        for text in ["日本", "にほん", "ニホン", "、", "。", "〜", "「」", "…", "・", "ー", "😀", ""] {
            XCTAssertFalse(FullWidthMark.needsMark(text), text)
        }
    }
}
