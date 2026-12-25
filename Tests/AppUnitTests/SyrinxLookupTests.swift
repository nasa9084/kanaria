import Conversion
import Syrinx
import XCTest
@testable import AppTestHost

/// Kanaria Dev's screen for looking up Syrinx's candidates. Needs its dictionary (.github/scripts/fetch-syrinx-dictionary.sh)
final class SyrinxLookupTests: XCTestCase {
    private var copy: SyrinxLearningCopy!
    private var lookup: SyrinxLookup!
    private var dictionary: URL!

    override func setUpWithError() throws {
        copy = SyrinxLearningCopy(folder: FileManager.default.temporaryDirectory.appendingPathComponent("SyrinxLookupTests-\(UUID().uuidString)"))
        dictionary = try XCTUnwrap(SyrinxLookup.bundledDictionary, "辞書がない")
        lookup = try SyrinxLookup(dictionary: dictionary, learning: copy)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: copy.folder)
    }

    /// Put out learning in which these were chosen, as the keyboard does
    private func learn(_ chosen: [(text: String, reading: String, context: String)]) throws {
        let converter = Converter(dictionary: try ConversionDictionary(contentsOf: dictionary))
        for (text, reading, context) in chosen { converter.learn(text, for: reading, after: context) }
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("SyrinxLookupTests-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: source) }
        try JSONEncoder().encode(converter.history).write(to: source)
        try copy.update(from: source)
    }

    func testLearningOnAndOff() async throws {
        var query = SyrinxLookup.Query(reading: "はし")
        let before = await lookup.look(up: query, words: [])
        XCTAssertEqual(before.rows.map(\.rank), Array(1...before.rows.count))
        XCTAssertTrue(before.rows.allSatisfy(\.effects.isEmpty), "\(before.rows)")
        let other = try XCTUnwrap(before.rows.dropFirst().first { $0.kind == .conversion && $0.covered == 2 })

        // The copy is read again when the keyboard has written it
        try learn([(other.text, "はし", "")])
        let learned = await lookup.look(up: query, words: [])
        XCTAssertEqual(learned.rows.first?.text, other.text)
        XCTAssertEqual(learned.rows.first?.effects, [SyrinxLookup.Effect(factor: .learning, rankWithout: other.rank)])
        // The ones it was put before are not said to have changed
        XCTAssertEqual(learned.rows.first { $0.text == before.rows[0].text }?.effects, [])

        query.usesLearning = false
        let off = await lookup.look(up: query, words: [])
        XCTAssertEqual(off, before)
    }

    func testRegisteredAndSuppressedWords() async throws {
        var query = SyrinxLookup.Query(reading: "はし")
        let plain = await lookup.look(up: query, words: [])
        let first = try XCTUnwrap(plain.rows.first)
        let words = [
            UserDictionaryEntry(word: "HASHI", reading: "はし"),
            UserDictionaryEntry(word: first.text, reading: "はし", partOfSpeech: .suppressed),
        ]
        let result = await lookup.look(up: query, words: words)
        let registered = try XCTUnwrap(result.rows.first { $0.text == "HASHI" }, "\(result.rows)")
        XCTAssertEqual(registered.effects, [SyrinxLookup.Effect(factor: .userDictionary, rankWithout: nil)])
        XCTAssertFalse(result.rows.contains { $0.text == first.text && $0.covered == 2 })
        XCTAssertTrue(result.hidden.contains(SyrinxLookup.Hidden(text: first.text, factor: .userDictionary, rankWithout: 1)), "\(result.hidden)")

        query.usesUserDictionary = false
        let off = await lookup.look(up: query, words: words)
        XCTAssertEqual(off, plain)
    }

    func testTextBefore() async throws {
        let counted = await lookup.look(up: SyrinxLookup.Query(reading: "にち", context: "12月25"), words: [])
        XCTAssertEqual(counted.rows.first?.text, "日")
        XCTAssertTrue(counted.rows.contains { $0.effects.contains { $0.factor == .context } }, "\(counted.rows)")
    }

    /// Looking up leaves no trace in the learning, nor in the next lookup
    func testLearnsNothing() async throws {
        try learn([("橋", "はし", "")])
        let saved = try Data(contentsOf: copy.file)
        let query = SyrinxLookup.Query(reading: "きょうはいいてんき")
        let first = await lookup.look(up: query, words: [])
        _ = await lookup.look(up: SyrinxLookup.Query(reading: "はし", context: "長い"), words: [])
        let second = await lookup.look(up: query, words: [])
        XCTAssertEqual(first, second)
        XCTAssertEqual(try Data(contentsOf: copy.file), saved)
    }

    func testBrokenLearningIsLeftOut() async throws {
        try learn([("橋", "はし", "")])
        try Data("broken".utf8).write(to: copy.file)
        let result = await lookup.look(up: SyrinxLookup.Query(reading: "はし"), words: [])
        XCTAssertTrue(result.learningIsBroken)
        XCTAssertFalse(result.rows.isEmpty)
    }

    /// Only a candidate that passed another is marked, not those pushed down
    func testComparesTheOrder() {
        func rows(_ texts: String) -> [SyrinxLookup.Row] {
            texts.enumerated().map { SyrinxLookup.Row(rank: $0.offset + 1, text: String($0.element), reading: "あ", covered: 1, kind: .conversion) }
        }
        var result = SyrinxLookup.Result(rows: rows("CXAB"))
        SyrinxLookup.compare(&result, with: rows("ABCD"), without: .learning)
        XCTAssertEqual(result.rows.map(\.effects), [
            [SyrinxLookup.Effect(factor: .learning, rankWithout: 3)], [SyrinxLookup.Effect(factor: .learning, rankWithout: nil)], [], [],
        ])
        XCTAssertEqual(result.hidden, [SyrinxLookup.Hidden(text: "D", factor: .learning, rankWithout: 4)])
    }
}
