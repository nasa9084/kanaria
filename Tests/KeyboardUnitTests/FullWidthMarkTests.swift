import XCTest
@testable import KeyboardTestHost

/// Which candidates get the "全角" mark
final class FullWidthMarkTests: XCTestCase {
    func testFullWidthLettersDigitsAndSymbols() {
        for text in ["１", "１２３", "Ａ", "ａｂｃ", "！", "？", "～", "－", "＠", "＃", "（）", "￥", "\u{3000}"] {
            XCTAssertTrue(FullWidthMark.needsMark(text), text)
        }
    }

    /// Within a sentence or with kana or kanji, no mark (only a candidate of the characters alone gets it)
    func testMixedWithOtherCharactersHasNoMark() {
        for text in ["１個", "ＡＢＣ順", "はい！", "えっ？", "１０：３０から", "Ａさん", "１a", "！!"] {
            XCTAssertFalse(FullWidthMark.needsMark(text), text)
        }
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
