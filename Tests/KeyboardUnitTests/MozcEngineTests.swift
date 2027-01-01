import Conversion
import XCTest
import Zenz
@testable import KeyboardTestHost

final class MozcEngineTests: XCTestCase {
    private func raw(_ id: Int32, _ value: String, _ key: String) -> MozcEngine.Raw {
        MozcEngine.Raw(id: id, value: value, key: key)
    }

    /// Mozc makes "," into 。, so it gets the full-width ones instead
    func testHalfWidthPunctuationGoesToMozcInFullWidth() throws {
        let punctuation = try XCTUnwrap(MozcEngine.fullWidthPunctuation(in: "きょうは,3.5です."))
        XCTAssertEqual(punctuation.reading, "きょうは，3.5です．")
        XCTAssertEqual(punctuation.restore("今日は，3.5です．"), "今日は,3.5です.")
        // Only what was typed in half width comes back in half width
        XCTAssertEqual(MozcEngine.fullWidthPunctuation(in: "，です.")?.restore("，です．"), "，です.")
        for reading in ["きょうは、いいてんきです。", "きょうは，いいてんきです．", "3.5", ".", ""] {
            XCTAssertNil(MozcEngine.fullWidthPunctuation(in: reading), reading)
        }
    }

    func testReadingItselfGoesLast() {
        let result = MozcEngine.arrange(
            [raw(0, "かんじ", "かんじ"), raw(1, "感じ", "かんじ"), raw(4, "漢字", "かんじ"), raw(5, "かん", "かん")],
            reading: "かんじ", prediction: true
        )
        XCTAssertEqual(result.map(\.value), ["感じ", "漢字", "かん", "かんじ"])
        XCTAssertEqual(result.map(\.covered), [3, 3, 2, 3])
    }

    /// Mozc lists the reading first (id 0) and its best conversion right after it (id 1). When the best conversion is the
    /// reading itself, id 1 is left out, and the reading stays first (not ドレクライ？ for どれくらい？; ids as Mozc gives them)
    func testReadingStaysFirstWhenMozcHasNoOtherConversion() {
        let question = MozcEngine.arrange(
            [raw(0, "どれくらい？", "どれくらい？"), raw(2, "どれくらい?", "どれくらい？"), raw(3, "どれ", "どれ"),
             raw(4, "どれくらい", "どれ"), raw(5, "ドレクライ？", "どれくらい？")],
            reading: "どれくらい？", prediction: true
        )
        XCTAssertEqual(question.first?.value, "どれくらい？")
        let plain = MozcEngine.arrange(
            [raw(0, "どれくらい", "どれくらい"), raw(3, "どれぐらい", "どれ"), raw(4, "どれ", "どれ"), raw(5, "ドレクライ", "どれくらい")],
            reading: "どれくらい", prediction: true
        )
        XCTAssertEqual(plain.first?.value, "どれくらい")
        // With a conversion in kanji, the reading goes last as before
        let kanji = MozcEngine.arrange(
            [raw(0, "ほんとう？", "ほんとう？"), raw(1, "本当？", "ほんとう？"), raw(3, "ほんとう?", "ほんとう？")],
            reading: "ほんとう？", prediction: true
        )
        XCTAssertEqual(kanji.map(\.value), ["本当？", "ほんとう?", "ほんとう？"])
    }

    /// Only partial conversions besides the reading: the reading stays first
    func testReadingStaysFirstWithOnlyPartialConversions() {
        let result = MozcEngine.arrange([raw(0, "どれくらい", "どれくらい"), raw(4, "どれ", "どれ")], reading: "どれくらい", prediction: true)
        XCTAssertEqual(result.map(\.value), ["どれくらい", "どれ"])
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
        XCTAssertEqual(result.map(\.covered), [13, 4])
    }

    /// Mozc's key leaves out the particle or inflection at the end of the value. Without counting it, it would be typed twice
    func testParticlesAndInflectionsLeftOutOfTheKeyAreCovered() {
        for (value, key, reading, covered) in [
            ("今日は", "きょう", "きょうはいいてんき", 4),
            ("今日", "きょう", "きょうはいいてんき", 3),
            ("食べました", "たべ", "たべましたか", 5),
            // The key already has the ending
            ("書く", "かく", "かくくうかん", 2),
            ("はは", "はは", "ははははな", 2),
        ] {
            let result = MozcEngine.arrange([raw(1, value, key)], reading: reading, prediction: true)
            XCTAssertEqual(result.map(\.covered), [covered], "\(value) (\(key)) for \(reading)")
        }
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
            raw(0, "てすと", "てすと"), raw(1, "テスト", "てすと"),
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
        XCTAssertEqual(MozcEngine.userDictionaryTSV(entries), "かなりあ\tKanaria\t品詞なし\n")
    }

    func testUserDictionaryTSVPartsOfSpeech() {
        func name(_ word: String, _ reading: String, _ partOfSpeech: PartOfSpeech) -> String {
            MozcEngine.partOfSpeechName(UserDictionaryEntry(word: word, reading: reading, partOfSpeech: partOfSpeech))
        }
        XCTAssertEqual(name("佐藤", "さとう", .personName), "人名")
        XCTAssertEqual(name("雲母坂", "きららざか", .placeName), "地名")
        XCTAssertEqual(name("よろしく", "よろ", .shortcut), "短縮よみ")
        XCTAssertEqual(name("記者", "きしゃ", .suppressed), "抑制単語")
        XCTAssertEqual(name("具具る", "ぐぐる", .godanVerb), "動詞ラ行五段")
        XCTAssertEqual(name("書く", "かく", .godanVerb), "動詞カ行五段")
        XCTAssertEqual(name("模得る", "もえる", .ichidanVerb), "動詞一段")
        XCTAssertEqual(name("絵模い", "えもい", .adjective), "形容詞")
        XCTAssertEqual(name("具具", "ぐぐ", .godanVerb), "品詞なし", "活用できない語は名詞にする")
    }

    /// The names are ones Mozc knows, and it inflects the verbs and adjectives. The readings are made up: for a reading as long
    /// as the typed one Mozc gives only its best conversion, and a word already in its dictionary (ググった) would come before these
    func testPartsOfSpeechWithTheBundledData() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MozcEngineTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: directory))
        engine.setUserDictionary([
            UserDictionaryEntry(word: "模猪る", reading: "もちょる", partOfSpeech: .godanVerb),
            UserDictionaryEntry(word: "塗穂得る", reading: "ぬぽえる", partOfSpeech: .ichidanVerb),
            UserDictionaryEntry(word: "比呂模い", reading: "ぴろもい", partOfSpeech: .adjective),
            UserDictionaryEntry(word: "穂丹世", reading: "ぽにょせ", partOfSpeech: .personName),
            UserDictionaryEntry(word: "雲母坂", reading: "きららざか", partOfSpeech: .placeName),
            UserDictionaryEntry(word: "具露衣", reading: "ぐろい"),
            UserDictionaryEntry(word: "よろしくお願いします", reading: "よろ", partOfSpeech: .shortcut),
        ])
        let expected = [
            "もちょった": "模猪った", "もちょらない": "模猪らない", "ぬぽえない": "塗穂得ない", "ぬぽえた": "塗穂得た", "ぴろもかった": "比呂模かった",
            "ぽにょせさん": "穂丹世さん", "きららざか": "雲母坂", "ぐろいする": "具露衣する", "よろ": "よろしくお願いします",
        ]
        for (reading, word) in expected {
            var texts: [String] = []
            for _ in 0..<50 where !texts.contains(word) {
                texts = engine.candidates(for: ConversionRequest(reading: reading)).map(\.text)
                if !texts.contains(word) {
                    Thread.sleep(forTimeInterval: 0.1)
                }
            }
            XCTAssertTrue(texts.contains(word), "「\(reading)」で「\(word)」が出ない: \(texts.prefix(8))")
            engine.endComposition()
        }
    }

    /// With the bundled mozc.data: conversion, partial cover, and the user dictionary
    func testConvertsWithTheBundledData() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MozcEngineTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: directory))
        let candidates = engine.candidates(for: ConversionRequest(reading: "かんじ"))
        XCTAssertTrue(candidates.contains { $0.text == "漢字" }, "\(candidates.prefix(8).map(\.text))")
        XCTAssertNotEqual(candidates.first?.text, "かんじ")
        engine.commit(candidates[0], learns: true)
        engine.endComposition()

        engine.setUserDictionary([UserDictionaryEntry(word: "Kanaria", reading: "かなりあ")])
        // Mozc loads the user dictionary on a thread of its own, so the word can take a moment to appear
        var found = false
        for _ in 0..<50 where !found {
            found = engine.candidates(for: ConversionRequest(reading: "かなりあ")).contains { $0.text == "Kanaria" }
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
        let before = engine.candidates(for: ConversionRequest(reading: "かんじ"))
        let chosen = try XCTUnwrap(
            before.dropFirst(2).first { candidate in
                candidate.coveredCount == 3 && candidate.token != nil && candidate.text != "かんじ"
            },
            "\(before.prefix(8).map(\.text))"
        )
        engine.commit(chosen, learns: true)
        engine.endComposition()

        let after = engine.candidates(for: ConversionRequest(reading: "かんじ"))
        XCTAssertEqual(after.first?.text, chosen.text, "\(after.prefix(8).map(\.text))")
    }

    /// Repeated characters are converted as typed, unless Mozc's toggle table is turned on ("、、" → "。", "かかく" → "菊")
    func testToggleTableIsOffUnlessTurnedOn() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MozcEngineTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: directory))
        func texts(_ reading: String) -> [String] {
            defer { engine.endComposition() }
            return engine.candidates(for: ConversionRequest(reading: reading)).map(\.text)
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

/// Mozc with Zenzai: the model puts Mozc's best whole conversions in order
final class MozcZenzaiTests: XCTestCase {
    private func arranged(_ id: Int32, _ value: String, _ covered: Int) -> MozcEngine.Arranged {
        MozcEngine.Arranged(id: id, value: value, covered: covered)
    }

    func testTargetsAreWholeConversionsAsTyped() {
        let corrected: UInt32 = 1 << 4
        let raw = [
            MozcEngine.Raw(id: 1, value: "回答", key: "かいとう"),
            MozcEngine.Raw(id: 2, value: "解答", key: "かいとう"),
            MozcEngine.Raw(id: 3, value: "回答者", key: "かいとうしゃ"),
            MozcEngine.Raw(id: 4, value: "解凍", key: "かいとう"),
            MozcEngine.Raw(id: 5, value: "会", key: "かい"),
            MozcEngine.Raw(id: 6, value: "街道", key: "かいどう", attributes: corrected),
            MozcEngine.Raw(id: 7, value: "かいとう", key: "かいとう"),
        ]
        let list = MozcEngine.arrange(raw, reading: "かいとう", prediction: true)
        let targets = MozcEngine.zenzaiTargets(list, raw: raw, reading: "かいとう")
        XCTAssertEqual(targets.map { list[$0].value }, ["回答", "解答", "解凍"])
    }

    func testTargetsStayWithinMozcsBestGuesses() {
        let raw = (0..<20).map { MozcEngine.Raw(id: Int32($0), value: "候補\($0)", key: "こうほ") }
        let list = MozcEngine.arrange(raw, reading: "こうほ", prediction: true)
        let targets = MozcEngine.zenzaiTargets(list, raw: raw, reading: "こうほ")
        XCTAssertEqual(targets.count, ZenzaiScorer.maxCandidates)
        XCTAssertTrue(targets.allSatisfy { $0 < MozcEngine.zenzaiRange })
    }

    func testReorderKeepsTheOthersInPlace() {
        let list = [arranged(1, "回答", 4), arranged(5, "会", 2), arranged(2, "解答", 4), arranged(4, "解凍", 4)]
        let result = MozcEngine.reorder(list, at: [0, 2, 3], scores: [-3.4, -9.6, -0.1])
        XCTAssertEqual(result.map(\.value), ["解凍", "会", "回答", "解答"])
    }

    func testReorderKeepsMozcsOrderForEqualScores() {
        let list = [arranged(1, "a", 1), arranged(2, "b", 1), arranged(3, "c", 1)]
        XCTAssertEqual(MozcEngine.reorder(list, at: [0, 1, 2], scores: [-1, -1, 0]).map(\.value), ["c", "a", "b"])
    }

    func testReorderDoesNothingWithoutAllScores() {
        let list = [arranged(1, "a", 1), arranged(2, "b", 1)]
        XCTAssertEqual(MozcEngine.reorder(list, at: [0, 1], scores: [-5, nil]), list)
    }

    func testScorerReadsOnlyTheEndOfTheContext() throws {
        try XCTSkipIf(ZenzaiModel.xsmall.url == nil, "このビルドには Zenzai の小さいモデルがない")
        let url = try XCTUnwrap(ZenzaiModel.xsmall.url)
        let scorer = try XCTUnwrap(ZenzaiScorer(modelURL: url))
        func scores(after context: String) -> [Float?] {
            scorer.scores(reading: "かいとう", leftContext: context, candidates: ["解凍", "", "回答"])
        }
        let end = String(repeating: "あ", count: ZenzaiScorer.maxLeftContextLength - 5) + "冷凍食品を"
        let result = scores(after: end)
        XCTAssertNotNil(result[0])
        XCTAssertNil(result[1])
        XCTAssertNotNil(result[2])
        XCTAssertEqual(scores(after: "アンケートに" + end), result)
    }

    /// With the bundled data and model: the sentence so far decides between words with the same reading
    func testContextDecidesTheFirstCandidate() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let models = ZenzaiModel.allCases.compactMap(\.url)
        try XCTSkipIf(models.isEmpty, "このビルドには Zenzai のモデルがない")
        executionTimeAllowance = 600
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MozcZenzaiTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: directory))
        func first(_ reading: String, after context: String, model: URL) -> [String] {
            defer { engine.endComposition() }
            let request = ConversionRequest(reading: reading, leftContext: context, zenzaiModel: model)
            return engine.candidates(for: request).prefix(5).map(\.text)
        }
        // The same engine goes from one model to the other
        for model in models {
            for (reading, context, expected) in [("かいとう", "冷凍食品を", "解凍"), ("かいとう", "アンケートに", "回答"), ("せいかくなじかん", "", "正確な時間")] {
                let candidates = first(reading, after: context, model: model)
                XCTAssertEqual(candidates.first, expected, "\(model.lastPathComponent): \(candidates)")
            }
        }
    }
}
