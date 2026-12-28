import Conversion
import XCTest
@testable import KeyboardTestHost

/// Romaji put into the composing text (LetterInput, RomajiLetterInput)
final class LetterInputTests: XCTestCase {
    private var input: any LetterInput = RomajiLetterInput()
    private var composing = ComposingBuffer()

    private func type(_ letters: String) {
        for letter in letters { input.insert(letter, into: &composing) }
    }

    func testLettersBecomeKanaInTheComposingText() {
        type("k")
        XCTAssertEqual(composing.text, "k")
        type("a")
        XCTAssertEqual(composing.text, "か")
        type("nnji")
        XCTAssertEqual(composing.text, "かんじ")
        XCTAssertEqual(input.pending, "")
    }

    func testReadsNAsKanaAndLeavesOutOtherLetters() {
        type("hon")
        XCTAssertEqual(composing.text, "ほn")
        XCTAssertEqual(input.reading(of: composing).text, "ほん")
        XCTAssertTrue(input.reading(of: composing).allowsPrediction)
        type("k")
        XCTAssertEqual(composing.text, "ほんk")
        XCTAssertEqual(input.reading(of: composing).text, "ほん")
        XCTAssertFalse(input.reading(of: composing).allowsPrediction)
    }

    func testFinishing() {
        type("hon")
        XCTAssertTrue(input.finish(in: &composing))
        XCTAssertEqual(composing.text, "ほん")
        XCTAssertFalse(input.finish(in: &composing))
        type("ky")
        XCTAssertFalse(input.finish(in: &composing))
        XCTAssertEqual(composing.text, "ほんky")
        // The letters are settled now
        type("a")
        XCTAssertEqual(composing.text, "ほんkyあ")
    }

    func testDeleting() {
        type("kaky")
        input.deleteBackward(in: &composing)
        XCTAssertEqual(composing.text, "かk")
        type("i")
        XCTAssertEqual(composing.text, "かき")
        input.deleteBackward(in: &composing)
        XCTAssertEqual(composing.text, "か")
    }

    func testTypingInTheMiddle() {
        type("kasa")
        composing.moveCursor(by: -1)
        type("kya")
        XCTAssertEqual(composing.text, "かきゃさ")
        XCTAssertEqual(composing.textBeforeCursor, "かきゃ")
    }

    func testLettersAreForgottenWhenTheCursorLeavesThem() {
        type("kak")
        composing.moveCursor(by: -1)
        type("a")
        XCTAssertEqual(composing.text, "かあk")
    }

    func testCapitalLetterStartsLetters() {
        type("nSwift")
        XCTAssertEqual(composing.text, "んSwift")
        input.reset()
        composing = ComposingBuffer()
        type("de")
        XCTAssertEqual(composing.text, "で")
    }
}
