import KanaKanjiConverterModuleWithDefaultDictionary
import XCTest
@testable import KeyboardTestHost

/// Syrinx as the keyboard's engine (only in Kanaria Dev). Needs its dictionary, bundled by .github/scripts/fetch-syrinx-dictionary.sh
@MainActor
final class SyrinxEngineTests: KeyboardStateTestCase {
    override func setUp() async throws {
        try await super.setUp()
        KeyboardSettings.ConversionEngineKind.available = [.azooKey, .mozc, .syrinx]
        KeyboardState.makeAdditionalEngine = { $0 == .syrinx ? SyrinxEngine() : nil }
        KeyboardSettings.conversionEngine = .syrinx
        state.reloadSettings()
    }

    override func tearDown() async throws {
        state.commitAsIs()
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

    /// Kanaria itself does not have it: a copied setting falls back to azooKey
    func testAppWithoutItUsesAzooKey() {
        KeyboardSettings.ConversionEngineKind.available = [.azooKey, .mozc]
        XCTAssertEqual(KeyboardSettings.conversionEngine, .azooKey)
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
