import Conversion
import XCTest

final class ComposingBufferTests: XCTestCase {
    func testAllOfItIsConvertedWhenNothingIsBeforeTheCursor() {
        var buffer = ComposingBuffer("きかん")
        buffer.moveCursor(by: -2)
        XCTAssertEqual(buffer.textToConvert, "き")
        buffer.deleteBackward()
        XCTAssertEqual(buffer.textBeforeCursor, "")
        XCTAssertEqual(buffer.textToConvert, "かん")
    }

    func testInsertsAtTheCursor() {
        var buffer = ComposingBuffer("かじ")
        XCTAssertTrue(buffer.isAtEnd)
        XCTAssertEqual(buffer.moveCursor(by: -1), -1)
        buffer.insert("ん")
        XCTAssertEqual(buffer.text, "かんじ")
        XCTAssertEqual(buffer.textBeforeCursor, "かん")
        XCTAssertFalse(buffer.isAtEnd)
    }

    func testDeletesBeforeTheCursor() {
        var buffer = ComposingBuffer("かんじ")
        buffer.moveCursor(by: -1)
        buffer.deleteBackward()
        XCTAssertEqual(buffer.text, "かじ")
        XCTAssertEqual(buffer.cursor, 1)
        buffer.deleteBackward(5)
        XCTAssertEqual(buffer.text, "じ")
        XCTAssertTrue(buffer.isAtStart)
        buffer.deleteBackward()
        XCTAssertEqual(buffer.text, "じ")
    }

    func testCursorStopsAtTheEnds() {
        var buffer = ComposingBuffer("かんじ")
        XCTAssertEqual(buffer.moveCursor(by: 1), 0)
        XCTAssertEqual(buffer.moveCursor(by: -5), -3)
        XCTAssertTrue(buffer.isAtStart)
        XCTAssertEqual(buffer.moveCursor(by: 5), 3)
    }

    /// With the range shrunk to きょう, committing きょ leaves う to convert, and committing きょう the rest up to the end
    func testRemovingThePrefixKeepsTheRangeOrTakesTheRest() {
        var buffer = ComposingBuffer("きょうはいい")
        buffer.moveCursor(by: -3)
        var part = buffer
        part.removePrefix(2)
        XCTAssertEqual(part.text, "うはいい")
        XCTAssertEqual(part.textBeforeCursor, "う")
        buffer.removePrefix(3)
        XCTAssertEqual(buffer.text, "はいい")
        XCTAssertTrue(buffer.isAtEnd)
        buffer.removePrefix(10)
        XCTAssertTrue(buffer.isEmpty)
        XCTAssertEqual(buffer.cursor, 0)
    }

    /// A combining voiced mark becomes one Character with the kana before it
    func testCursorStaysInsideWithCombiningMarks() {
        var buffer = ComposingBuffer("か")
        buffer.insert("\u{3099}")
        XCTAssertEqual(buffer.text.count, 1)
        XCTAssertEqual(buffer.cursor, 1)
        XCTAssertTrue(buffer.isAtEnd)
    }
}
