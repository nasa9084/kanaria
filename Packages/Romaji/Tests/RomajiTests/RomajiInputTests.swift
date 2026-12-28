import XCTest
@testable import Romaji

final class RomajiInputTests: XCTestCase {
    /// The kana made of the letters, followed by the pending ones
    private func typed(_ letters: String) -> String {
        var input = RomajiInput()
        return letters.flatMap { input.type($0) }.map(\.kana).joined() + input.pending
    }

    func testMakesKana() {
        for (letters, kana) in [
            "konnnitiha": "こんにちは", "gakkou": "がっこう", "matcha": "まっちゃ", "hon": "ほn", "honwo": "ほんを", "kin'enn": "きんえん",
            "fairu": "ふぁいる", "xtu": "っ", "wwww": "っっっw", "kq": "kq", "kya": "きゃ", "ky": "ky", "zh": "←",
        ] {
            XCTAssertEqual(typed(letters), kana, letters)
        }
    }

    func testFinishTurnsOnlyNIntoKana() {
        var input = RomajiInput()
        _ = input.type("n")
        XCTAssertEqual(input.finish(), [.init(kana: "ん", typed: "n")])
        XCTAssertEqual(input.pending, "")
        _ = input.type("k")
        _ = input.type("y")
        XCTAssertEqual(input.finish().map(\.kana), ["k", "y"])
    }

    func testDeletesPendingLetters() {
        var input = RomajiInput()
        _ = input.type("k")
        _ = input.type("y")
        input.deleteBackward()
        XCTAssertEqual(input.pending, "k")
        XCTAssertEqual(input.type("a").map(\.kana), ["か"])
        input.deleteBackward()
        XCTAssertEqual(input.pending, "")
    }

    func testTakesLettersAndSymbolsThatGoOn() {
        var input = RomajiInput()
        XCTAssertTrue(input.takes("a"))
        XCTAssertFalse(input.takes("'"))
        XCTAssertFalse(input.takes("あ"))
        _ = input.type("n")
        XCTAssertTrue(input.takes("'"))
    }
}
