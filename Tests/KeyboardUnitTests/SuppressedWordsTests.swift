import KanaKanjiConverterModuleWithDefaultDictionary
import XCTest
@testable import KeyboardTestHost

/// Words registered as 抑制単語 stay out of the candidates
final class SuppressedWordsTests: XCTestCase {
    private func words(_ pairs: (String, String)...) -> SuppressedWords {
        SuppressedWords(pairs.map { UserDictionaryEntry(word: $0.0, reading: $0.1, partOfSpeech: .suppressed) })
    }

    func testFindsTheWordInsideASentence() {
        let suppressed = words(("哀", "あい"), ("方", "かた"), ("行く", "いく"))
        let cases: [(text: String, reading: String, isUsed: Bool)] = [
            ("哀", "あい", true), ("哀", "アイ", true), ("私は哀だ", "わたしはあいだ", true), ("学校に行くよ", "がっこうにいくよ", true),
            ("その方", "そのかた", true),
            // The same characters with another reading
            ("その方", "そのほう", false),
            // Part of another word
            ("哀愁", "あいしゅう", false), ("哀愁の愛", "あいしゅうのあい", false), ("哀愁の哀", "あいしゅうのあい", true),
            // Another word of the reading, and the reading in kana
            ("愛", "あい", false), ("あい", "あい", false), ("アイ", "あい", false),
        ]
        for (text, reading, isUsed) in cases {
            XCTAssertEqual(suppressed.isUsed(in: text, reading: reading), isUsed, "\(text)（\(reading)）")
        }
    }

    func testRangeOfConsecutiveWords() {
        let suppressed = words(("雲母坂", "きららざか"))
        XCTAssertEqual(suppressed.range(in: [("京都", "キョウト"), ("雲母", "キララ"), ("坂", "ザカ"), ("へ", "ヘ")]), 1..<3)
        XCTAssertNil(suppressed.range(in: [("雲母", "キララ"), ("の", "ノ"), ("坂", "ザカ")]))
    }

    func testOtherPartsOfSpeechAreNotSuppressed() {
        XCTAssertTrue(SuppressedWords([UserDictionaryEntry(word: "哀", reading: "あい")]).isEmpty)
    }

    /// With Mozc's data: the word is gone alone, inside a sentence and from the predictions, and comes back when it is removed
    func testMozcLeavesTheWordOut() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SuppressedWordsTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: directory))
        func texts(_ reading: String) -> [String] {
            var composing = ComposingText()
            composing.insertAtCursorPosition(reading, inputStyle: .direct)
            return engine.candidates(for: composing, request: ConversionRequest()).map(\.text)
        }
        /// Mozc loads the user dictionary on a thread of its own
        func waits(until condition: () -> Bool) -> Bool {
            for _ in 0..<50 where !condition() {
                Thread.sleep(forTimeInterval: 0.1)
            }
            return condition()
        }
        XCTAssertTrue(texts("きしゃ").contains("記者"))
        // Learned words are left out too
        var composing = ComposingText()
        composing.insertAtCursorPosition("きしゃ", inputStyle: .direct)
        let candidate = try XCTUnwrap(engine.candidates(for: composing, request: ConversionRequest()).first { $0.text == "記者" })
        engine.commit(candidate, learns: true)
        engine.endComposition()

        engine.setUserDictionary([UserDictionaryEntry(word: "記者", reading: "きしゃ", partOfSpeech: .suppressed)])
        XCTAssertTrue(waits { !texts("きしゃ").contains("記者") }, "\(texts("きしゃ").prefix(8))")
        XCTAssertFalse(texts("きし").contains("記者"))
        let sentence = texts("わたしはきしゃだ")
        XCTAssertFalse(sentence.contains { $0.contains("記者だ") }, "\(sentence.prefix(8))")
        XCTAssertFalse(sentence.isEmpty)

        // Mozc reads the file again only if its modification time (in seconds) changed
        Thread.sleep(forTimeInterval: 1.1)
        engine.setUserDictionary([])
        XCTAssertTrue(waits { texts("きしゃ").contains("記者") })
    }
}

/// The same through the keyboard, with azooKey
@MainActor
final class SuppressedWordsConversionTests: KeyboardStateTestCase {
    override func tearDown() async throws {
        state.commitAsIs()
        UserDictionaryStore.save([])
        state.reloadSettings()
        try await super.tearDown()
    }

    private func candidates(_ reading: String) -> [String] {
        type(reading)
        defer { state.commitAsIs() }
        return state.candidates.map(\.text)
    }

    private func suppress(_ word: String, _ reading: String) {
        UserDictionaryStore.save([UserDictionaryEntry(word: word, reading: reading, partOfSpeech: .suppressed)])
        state.reloadSettings()
    }

    func testWordIsGoneAloneAndFromPredictions() {
        XCTAssertTrue(candidates("へんかん").contains("変換"))
        suppress("変換", "へんかん")
        let after = candidates("へんかん")
        XCTAssertFalse(after.contains("変換"), "\(after.prefix(8))")
        XCTAssertTrue(after.contains("返還"))
        XCTAssertTrue(after.contains("へんかん"), "よみのままの候補は残す")
        XCTAssertFalse(candidates("へんか").contains("変換"))
        UserDictionaryStore.save([])
        state.reloadSettings()
        XCTAssertTrue(candidates("へんかん").contains("変換"), "登録を消したら、また候補に出る")
    }

    /// Every conversion azooKey gives of this sentence has 雨, so another word has to take its place
    func testSentenceIsConvertedWithAnotherWord() {
        suppress("雨", "あめ")
        let after = candidates("あしたはあめがふるらしい")
        XCTAssertFalse(after.contains { $0.contains("雨") }, "\(after.prefix(8))")
        XCTAssertTrue(after.first?.hasPrefix("明日は") == true && after.first?.contains("らしい") == true, "\(after.prefix(8))")
    }

    func testOtherWordsWithTheSameCharactersStay() {
        suppress("愛", "あい")
        XCTAssertTrue(candidates("あいちけん").contains("愛知県"))
    }
}
