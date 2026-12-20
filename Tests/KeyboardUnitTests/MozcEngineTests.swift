import KanaKanjiConverterModuleWithDefaultDictionary
import XCTest
@testable import KeyboardTestHost

final class MozcEngineTests: XCTestCase {
    private func raw(_ id: Int32, _ value: String, _ key: String) -> MozcEngine.Raw {
        MozcEngine.Raw(id: id, value: value, key: key)
    }

    func testReadingItselfGoesLast() {
        let result = MozcEngine.arrange(
            [raw(0, "かんじ", "かんじ"), raw(1, "感じ", "かんじ"), raw(4, "漢字", "かんじ"), raw(5, "かん", "かん")],
            reading: "かんじ", prediction: true
        )
        XCTAssertEqual(result.map(\.value), ["感じ", "漢字", "かん", "かんじ"])
        XCTAssertEqual(result.map(\.covered), [3, 3, 2, 3])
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

    func testTypingCorrectionKeepsOnlyKanaOfCorrectedWords() {
        // てすと as Mozc gives it (typing correction marked 0x10): でず and てず are no words in kana, です is
        let corrected: UInt32 = 1 << 4
        let candidates = [
            raw(0, "テスト", "てすと"), raw(1, "てすと", "てすと"),
            MozcEngine.Raw(id: 5, value: "です", key: "です", attributes: corrected),
            MozcEngine.Raw(id: 6, value: "デス", key: "です", attributes: corrected),
            MozcEngine.Raw(id: 9, value: "デズ", key: "でず", attributes: corrected),
            MozcEngine.Raw(id: 10, value: "テズ", key: "てず", attributes: corrected),
            MozcEngine.Raw(id: 11, value: "出津", key: "でず", attributes: corrected),
            raw(8, "テス", "てす"), raw(12, "手", "て"),
        ]
        let result = MozcEngine.arrange(candidates, reading: "てすと", prediction: true)
        XCTAssertEqual(result.map(\.value), ["テスト", "です", "デス", "出津", "テス", "手", "てすと"])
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

    /// A conversion committed as a whole comes first the next time (ending the composition must not undo what Mozc learned)
    func testCommittedConversionComesFirstNextTime() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MozcEngineTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: directory))
        var composing = ComposingText()
        composing.insertAtCursorPosition("かんじ", inputStyle: .direct)
        let before = engine.candidates(for: composing, request: ConversionRequest())
        let chosen = try XCTUnwrap(
            before.dropFirst(2).first { candidate in
                guard case .surfaceCount(3) = candidate.composingCount, case .mozc = candidate.source else {
                    return false
                }
                return candidate.text != "かんじ"
            },
            "\(before.prefix(8).map(\.text))"
        )
        engine.commit(chosen, learns: true)
        engine.endComposition()

        let after = engine.candidates(for: composing, request: ConversionRequest())
        XCTAssertEqual(after.first?.text, chosen.text, "\(after.prefix(8).map(\.text))")
    }

    /// Repeated characters are converted as typed, unless Mozc's toggle table is turned on ("、、" → "。", "かかく" → "菊")
    func testToggleTableIsOffUnlessTurnedOn() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MozcEngineTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: directory))
        func texts(_ reading: String) -> [String] {
            var composing = ComposingText()
            composing.insertAtCursorPosition(reading, inputStyle: .direct)
            defer { engine.endComposition() }
            return engine.candidates(for: composing, request: ConversionRequest()).map(\.text)
        }
        XCTAssertFalse(texts("、、").contains("。"), "\(texts("、、").prefix(8))")
        XCTAssertTrue(texts("かかく").contains("価格"), "\(texts("かかく").prefix(8))")

        engine.usesToggleTable = true
        XCTAssertTrue(texts("、、").contains("。"), "\(texts("、、").prefix(8))")
        XCTAssertTrue(texts("かかく").contains("菊"), "\(texts("かかく").prefix(8))")

        engine.usesToggleTable = false
        XCTAssertTrue(texts("かかく").contains("価格"), "\(texts("かかく").prefix(8))")
    }
}
