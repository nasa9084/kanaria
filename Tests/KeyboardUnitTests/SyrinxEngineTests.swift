import Conversion
import XCTest
@testable import KeyboardTestHost

/// Syrinx as the keyboard's engine. Needs its dictionary, bundled by .github/scripts/fetch-syrinx-dictionary.sh
@MainActor
final class SyrinxEngineTests: KeyboardStateTestCase {
    private var engine: SyrinxEngine!

    override func setUp() async throws {
        try await super.setUp()
        try? FileManager.default.removeItem(at: SyrinxEngine.historyURL)
        let engine = try XCTUnwrap(SyrinxEngine())
        self.engine = engine
        EngineFactory.available = [EngineFactory(descriptor: .syrinx) { _ in engine }, .azooKey, .mozc]
        KeyboardSettings.conversionEngine = .syrinx
        state.reloadSettings()
    }

    override func tearDown() async throws {
        state.commitAsIs()
        engine.resetLearning()
        engine = nil
        UserDictionaryStore.save([])
        KeyboardSettings.conversionEngine = .azooKey
        EngineFactory.available = [.syrinx, .azooKey, .mozc]
        state.reloadSettings()
        try await super.tearDown()
    }

    func testConvertsASentence() throws {
        type("きょうはいいてんきですね")
        // The rest is what the keyboard added
        let fromEngine = state.candidates.filter { $0.token != nil }.map(\.text)
        XCTAssertEqual(fromEngine, engine.candidates(for: ConversionRequest(reading: "きょうはいいてんきですね")).map(\.text))
        XCTAssertEqual(state.candidates.first?.text, "今日はいい天気ですね")
        state.tapCandidate(0)
        XCTAssertEqual(proxy.committed, "今日はいい天気ですね")
    }

    /// Dakuten left out: ありかとう for ありがとう
    func testPutsBackForgottenMarks() throws {
        type("ありかとう")
        let index = try XCTUnwrap(state.candidates.firstIndex { $0.text == "ありがとう" }, "\(state.candidates.map(\.text))")
        XCTAssertLessThan(index, 3)
        XCTAssertEqual(state.candidates[index].kind, .correction)
        state.tapCandidate(index)
        XCTAssertEqual(proxy.committed, "ありがとう")
        XCTAssertFalse(state.isComposing)
    }

    /// 25日 for にじゅうごにち, and the date for きょう, which is not learned
    func testWritesNumbersAndDatesInDigits() throws {
        XCTAssertEqual(
            engine.candidates(for: ConversionRequest(reading: "にじゅうごにち")).prefix(2).map(\.text), ["25日", "二十五日"])
        let day = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: Date())
        let date = "\(try XCTUnwrap(day.month))月\(try XCTUnwrap(day.day))日"
        type("きょう")
        state.tapCandidate(try XCTUnwrap(state.candidates.firstIndex { $0.text == date }, "\(state.candidates.map(\.text))"))
        XCTAssertEqual(proxy.committed, date)
        XCTAssertEqual(engine.candidates(for: ConversionRequest(reading: "きょう")).first?.text, "今日")
    }

    /// 2十五日 and 二重5日 came first after some texts, or once learned
    func testKeepsANumberWholeWhateverComesBefore() {
        engine.resetLearning()
        let mistake = ConversionRequest(reading: "に")
        if let two = engine.candidates(for: mistake).first(where: { $0.text == "2" }) { engine.commit(two, learns: true) }
        for context in ["", "。", "\n", "前の文です。\n", "日常とかも変だし"] {
            let texts = engine.candidates(for: ConversionRequest(reading: "にじゅうごにち", leftContext: context)).map(\.text)
            XCTAssertEqual(Array(texts.prefix(2)), ["25日", "二十五日"], context)
            XCTAssertFalse(texts.contains { $0.contains("重") || $0.contains("2十") || $0.hasSuffix("日常") }, "\(texts)")
        }
    }

    func testReadsAndPredictsAmounts() {
        engine.resetLearning()
        func texts(_ reading: String) -> [String] { engine.candidates(for: ConversionRequest(reading: reading)).map(\.text) }
        XCTAssertEqual(texts("ごぜんくじ").first, "午前9時")
        XCTAssertEqual(texts("にさんにち").first, "2、3日")
        // In both forms, though neither was learned
        let predictions = texts("にじゅうごに")
        XCTAssertTrue(predictions.contains("25日") && predictions.contains("二十五日"), "\(predictions)")
    }

    /// Not even further back
    func testLeavesOutUnlikelyCandidates() {
        engine.resetLearning()
        func texts(_ reading: String) -> [String] { engine.candidates(for: ConversionRequest(reading: reading)).map(\.text) }
        XCTAssertEqual(texts("さすがに。").first, "さすがに。")
        XCTAssertFalse(texts("さすがに。").contains { ["さすが2。", "さすが似。", "さすが荷。", "さすが煮。"].contains($0) })
        XCTAssertEqual(texts("ぶらうさひらくけど、").first, "ブラウザ開くけど、")
        XCTAssertFalse(texts("ぶらうさひらくけど、").contains { $0.contains("うさ開") || $0.contains("差開") })
        XCTAssertTrue(texts("に").contains("2"))
    }

    /// Choosing the first phrase leaves the rest to convert
    func testCommitsTheFirstPhraseAndConvertsTheRest() throws {
        type("きょうはいいてんきですね")
        let index = try XCTUnwrap(state.candidates.firstIndex { $0.text == "今日は" }, "\(state.candidates.map(\.text))")
        state.tapCandidate(index)
        XCTAssertEqual(state.candidates.first?.text, "いい天気ですね")
    }

    func testUsesTheUserDictionaryInASentence() {
        UserDictionaryStore.save([UserDictionaryEntry(word: "Kanaria", reading: "かなりあ")])
        state.reloadSettings()
        type("かなりあのせってい")
        XCTAssertEqual(state.candidates.first?.text, "Kanariaの設定")
    }

    /// Syrinx converts the sentence with another word, before the keyboard drops what is left (SuppressedWords)
    func testLeavesOutASuppressedWord() {
        UserDictionaryStore.save([UserDictionaryEntry(word: "雨", reading: "あめ", partOfSpeech: .suppressed)])
        state.reloadSettings()
        type("あしたはあめがふるらしい")
        let texts = engine.candidates(for: ConversionRequest(reading: "あしたはあめがふるらしい")).map(\.text)
        XCTAssertFalse(texts.contains { $0.contains("雨") }, "\(texts)")
        XCTAssertTrue(texts.first?.hasPrefix("明日は") == true && texts.first?.hasSuffix("らしい") == true, "\(texts)")
    }

    func testOffersSymbols() {
        type("ー")
        XCTAssertTrue(state.candidates.contains { $0.text == "〜" }, "\(state.candidates.map(\.text))")
    }

    func testInflectsTheUserDictionarysVerbs() {
        UserDictionaryStore.save([UserDictionaryEntry(word: "ググる", reading: "ぐぐる", partOfSpeech: .godanVerb)])
        state.reloadSettings()
        type("じぶんでぐぐった")
        XCTAssertEqual(state.candidates.first?.text, "自分でググった")
    }

    func testOffersAShortcutOnlyForItsWholeReading() {
        UserDictionaryStore.save([UserDictionaryEntry(word: "よろしくお願いします", reading: "よろ", partOfSpeech: .shortcut)])
        state.reloadSettings()
        type("よろ")
        XCTAssertEqual(state.candidates.first?.text, "よろしくお願いします")
        type("こぶ")
        XCTAssertFalse(state.candidates.contains { $0.text.hasPrefix("よろしくお願いします") })
    }

    func testPredictsAndCommitsAWholeWord() throws {
        type("ありが")
        let index = try XCTUnwrap(state.candidates.firstIndex { $0.text == "ありがとう" }, "\(state.candidates.map(\.text))")
        state.tapCandidate(index)
        XCTAssertEqual(proxy.committed, "ありがとう")
        XCTAssertFalse(state.isComposing)
    }

    /// What was chosen comes first next time, also for another engine that reads the saved file
    func testLearnsAndSavesWhatWasChosen() throws {
        type("はし")
        let index = try XCTUnwrap(state.candidates.lastIndex { $0.text == "端" }, "\(state.candidates.map(\.text))")
        XCTAssertNotEqual(index, 0)
        state.tapCandidate(index)
        type("はし")
        XCTAssertEqual(state.candidates.first?.text, "端")
        state.commitAsIs()

        engine.saveLearning()
        let other = try XCTUnwrap(SyrinxEngine())
        XCTAssertEqual(other.candidates(for: ConversionRequest(reading: "はし")).first?.text, "端")

        engine.resetLearning()
        XCTAssertFalse(FileManager.default.fileExists(atPath: SyrinxEngine.historyURL.path))
    }

    /// ・ chosen once for 、 came first for good, though 、 was committed again and again
    func testPutsBackWhatIsCommittedAsTyped() throws {
        type("、")
        XCTAssertEqual(state.candidates.first?.text, "、")
        state.tapCandidate(try XCTUnwrap(state.candidates.firstIndex { $0.text == "・" }, "\(state.candidates.map(\.text))"))
        type("、")
        XCTAssertEqual(state.candidates.first?.text, "・")
        state.commitAsIs()
        type("、")
        XCTAssertEqual(state.candidates.first?.text, "、")
    }

    /// Chosen by mistake and deleted right away
    func testForgetsWhatWasDeletedRightAway() throws {
        type("はし")
        let first = try XCTUnwrap(state.candidates.first?.text)
        state.tapCandidate(try XCTUnwrap(state.candidates.lastIndex { $0.text == "端" }))
        state.delete()
        XCTAssertEqual(proxy.committed, "")
        type("はし")
        XCTAssertEqual(state.candidates.first?.text, first)
        state.commitAsIs()

        engine.saveLearning()
        let other = try XCTUnwrap(SyrinxEngine())
        XCTAssertEqual(other.candidates(for: ConversionRequest(reading: "はし")).first?.text, first)
    }
}
