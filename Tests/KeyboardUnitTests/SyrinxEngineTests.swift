import KanaKanjiConverterModuleWithDefaultDictionary
import XCTest
@testable import KeyboardTestHost

/// Syrinx as the keyboard's engine (only in Kanaria Dev). Needs its dictionary, bundled by .github/scripts/fetch-syrinx-dictionary.sh
@MainActor
final class SyrinxEngineTests: KeyboardStateTestCase {
    private var engine: SyrinxEngine!

    override func setUp() async throws {
        try await super.setUp()
        KeyboardSettings.ConversionEngineKind.available = [.azooKey, .mozc, .syrinx]
        try? FileManager.default.removeItem(at: SyrinxEngine.historyURL)
        let engine = try XCTUnwrap(SyrinxEngine())
        self.engine = engine
        KeyboardState.makeAdditionalEngine = { $0 == .syrinx ? engine : nil }
        KeyboardSettings.conversionEngine = .syrinx
        state.reloadSettings()
    }

    override func tearDown() async throws {
        state.commitAsIs()
        engine.resetLearning()
        engine = nil
        UserDictionaryStore.save([])
        KeyboardSettings.conversionEngine = .azooKey
        KeyboardSettings.ConversionEngineKind.available = [.azooKey, .mozc]
        KeyboardState.makeAdditionalEngine = nil
        state.reloadSettings()
        try await super.tearDown()
    }

    private func isFromSyrinx(_ candidate: ConversionCandidate) -> Bool {
        if case .syrinx = candidate.source { true } else { false }
    }

    func testConvertsASentence() throws {
        type("きょうはいいてんきですね")
        let first = try XCTUnwrap(state.candidates.first)
        XCTAssertTrue(isFromSyrinx(first))
        XCTAssertEqual(first.text, "今日はいい天気ですね")
        state.tapCandidate(0)
        XCTAssertEqual(proxy.committed, "今日はいい天気ですね")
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
        var composing = ComposingText()
        composing.insertAtCursorPosition("あしたはあめがふるらしい", inputStyle: .direct)
        let texts = engine.candidates(for: composing, request: ConversionRequest()).map(\.text)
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
        var composing = ComposingText()
        composing.insertAtCursorPosition("はし", inputStyle: .direct)
        let other = try XCTUnwrap(SyrinxEngine())
        XCTAssertEqual(other.candidates(for: composing, request: ConversionRequest()).first?.text, "端")

        engine.resetLearning()
        XCTAssertFalse(FileManager.default.fileExists(atPath: SyrinxEngine.historyURL.path))
    }

    /// Kanaria itself does not have it: a copied setting falls back to azooKey
    func testAppWithoutItUsesAzooKey() {
        KeyboardSettings.ConversionEngineKind.available = [.azooKey, .mozc]
        XCTAssertEqual(KeyboardSettings.conversionEngine, .azooKey)
    }
}

final class SlowConversionsTests: XCTestCase {
    func testReportsTheSlowestOfABatch() throws {
        var conversions = SlowConversions()
        var line: String?
        for index in 1...SlowConversions.batch {
            XCTAssertNil(line)
            let start = SlowConversions.Usage(time: Double(index), cpu: 0, reads: 0, faults: 0)
            let end = SlowConversions.Usage(time: Double(index) + Double(index) / 1000, cpu: 0.002, reads: 1, faults: 3)
            line = conversions.add(length: index, from: start, to: end)
        }
        let reported = try XCTUnwrap(line)
        XCTAssertTrue(
            reported.hasPrefix("syrinx の遅い変換: 100文字 100.0ms（CPU 2.0ms、読み込み1、フォールト3、間隔0.9秒）、99文字 99.0ms"), reported)
        XCTAssertFalse(reported.contains("95文字"))
    }
}

final class ConversionTimesTests: XCTestCase {
    func testReportsEveryBatchForOneEngine() {
        var times = ConversionTimes()
        XCTAssertNil(times.add(9, engine: .mozc))
        for index in 1..<ConversionTimes.batch {
            XCTAssertNil(times.add(Double(index) / 1000, engine: .syrinx))
        }
        let line = times.add(0.1, engine: .syrinx)
        XCTAssertEqual(line, "syrinx の変換100回: 中央値50.0ms、95%が95.0ms以内、最大100.0ms")
        XCTAssertNil(times.add(0.1, engine: .syrinx))
    }
}
