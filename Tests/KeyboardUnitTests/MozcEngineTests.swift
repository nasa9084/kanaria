import KanaKanjiConverterModuleWithDefaultDictionary
import XCTest
@testable import KeyboardTestHost

final class MozcEngineTests: XCTestCase {
    private func raw(_ id: Int32, _ value: String, _ key: String) -> MozcEngine.Raw {
        MozcEngine.Raw(id: id, value: value, key: key)
    }

    func testReadingItselfGoesAfterTheFirstConversion() {
        let result = MozcEngine.arrange(
            [raw(0, "かんじ", "かんじ"), raw(1, "感じ", "かんじ"), raw(4, "漢字", "かんじ")],
            reading: "かんじ", prediction: true
        )
        XCTAssertEqual(result.map(\.value), ["感じ", "かんじ", "漢字"])
        XCTAssertEqual(result.map(\.covered), [3, 3, 3])
    }

    func testShorterKeyCoversOnlyItsPart() {
        let result = MozcEngine.arrange([raw(6, "がん", "がん"), raw(9, "かん", "かん")], reading: "かんじ", prediction: true)
        XCTAssertEqual(result.map(\.covered), [2, 2])
    }

    func testValueEndingWithTheRestCoversTheWholeReading() {
        let result = MozcEngine.arrange(
            [raw(1, "私の名前は中野です", "わたしのなまえはなかの"), raw(4, "私の", "わたし")],
            reading: "わたしのなまえはなかのです", prediction: true
        )
        XCTAssertEqual(result.map(\.covered), [13, 3])
    }

    func testPredictionsAreDroppedWhenOff() {
        let candidates = [raw(1, "感じ", "かんじ"), raw(2, "感", "かん")]
        XCTAssertEqual(MozcEngine.arrange(candidates, reading: "かん", prediction: false).map(\.value), ["感"])
        XCTAssertEqual(MozcEngine.arrange(candidates, reading: "かん", prediction: true).map(\.covered), [2, 2])
    }

    func testDuplicatesKeepTheirFirstPlace() {
        let result = MozcEngine.arrange([raw(1, "漢字", "かんじ"), raw(2, "漢字", "かんじ"), raw(3, "幹事", "かんじ")], reading: "かんじ", prediction: true)
        XCTAssertEqual(result.map(\.id), [1, 3])
    }

    func testKanaSpellingAnotherReadingIsDropped() {
        // てすと also finds でず/てず (dakuten insensitive): their kana spellings go, words in kanji stay
        let result = MozcEngine.arrange(
            [raw(1, "テスト", "てすと"), raw(2, "てすと", "てすと"), raw(3, "デズ", "でず"), raw(4, "テズ", "てず"),
             raw(5, "出ず", "でず"), raw(6, "ﾃﾞｽﾞ", "でず"), raw(7, "テ", "て"), raw(8, "テストー", "てすとー")],
            reading: "てすと", prediction: true
        )
        XCTAssertEqual(result.map(\.value), ["テスト", "てすと", "出ず", "テ", "テストー"])
    }

    func testKanaPredictionMustStartWithTheReading() {
        let result = MozcEngine.arrange(
            [raw(1, "テスト", "てすと"), raw(2, "デスク", "ですく"), raw(3, "テスター", "てすたー")],
            reading: "てす", prediction: true
        )
        XCTAssertEqual(result.map(\.value), ["テスト", "テスター"])
    }

    func testUserDictionaryTSV() {
        let entries = [
            UserDictionaryEntry(word: "Kanaria", reading: "かなりあ"),
            UserDictionaryEntry(word: "タブ\tあり", reading: "たぶ"),
        ]
        XCTAssertEqual(MozcEngine.userDictionaryTSV(entries), "かなりあ\tKanaria\t名詞\n")
    }

    /// With the bundled mozc.data: conversion, partial cover, and the user dictionary
    func testConvertsWithTheBundledData() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MozcEngineTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: directory))
        var composing = ComposingText()
        composing.insertAtCursorPosition("かんじ", inputStyle: .direct)
        let candidates = engine.candidates(for: composing, request: ConversionRequest())
        XCTAssertTrue(candidates.contains { $0.text == "漢字" }, "\(candidates.prefix(8).map(\.text))")
        XCTAssertNotEqual(candidates.first?.text, "かんじ")
        engine.commit(candidates[0], learns: true)
        engine.endComposition()

        engine.setUserDictionary([UserDictionaryEntry(word: "Kanaria", reading: "かなりあ")])
        var word = ComposingText()
        word.insertAtCursorPosition("かなりあ", inputStyle: .direct)
        // Mozc loads the user dictionary on a thread of its own, so the word can take a moment to appear
        var found = false
        for _ in 0..<50 where !found {
            found = engine.candidates(for: word, request: ConversionRequest()).contains { $0.text == "Kanaria" }
            if !found {
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
        XCTAssertTrue(found)
    }
}
