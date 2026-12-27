import Conversion
import XCTest
@testable import KeyboardTestHost

/// What the keyboard relies on, whichever engine is used (ConversionEngine). A new engine is added to `engines`
@MainActor
final class ConversionEngineTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        try await super.setUp()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("ConversionEngineTests-\(UUID().uuidString)")
        try? FileManager.default.removeItem(at: SyrinxEngine.historyURL)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.removeItem(at: SyrinxEngine.historyURL)
        try await super.tearDown()
    }

    private func engines() throws -> [(name: String, engine: any ConversionEngine)] {
        [
            ("azooKey", AzooKeyEngine(learningDirectory: directory.appendingPathComponent("azooKey"))),
            ("Mozc", try XCTUnwrap(MozcEngine(profileDirectory: directory.appendingPathComponent("Mozc")))),
            ("Syrinx", try XCTUnwrap(SyrinxEngine())),
        ]
    }

    private func texts(_ reading: String, _ engine: any ConversionEngine) -> [String] {
        defer { engine.endComposition() }
        return engine.candidates(for: ConversionRequest(reading: reading)).map(\.text)
    }

    /// The second or a later conversion of the whole reading, which learning would move to the front
    private func other(_ candidates: [ConversionCandidate], _ reading: String) throws -> ConversionCandidate {
        try XCTUnwrap(candidates.dropFirst(2).first { $0.coveredCount == reading.count && $0.kind == .conversion }, "\(candidates.map(\.text))")
    }

    func testCandidatesCoverNoMoreThanWasTyped() throws {
        for (name, engine) in try engines() {
            for reading in ["か", "かんじ", "ありかとう", "きょうはいいてんきですね", "、", "ー"] {
                for allowsPrediction in [true, false] {
                    let candidates = engine.candidates(for: ConversionRequest(reading: reading, allowsPrediction: allowsPrediction))
                    XCTAssertFalse(candidates.isEmpty, "\(name) \(reading)")
                    for candidate in candidates {
                        XCTAssertTrue((1...reading.count).contains(candidate.coveredCount), "\(name) \(reading) → \(candidate)")
                        XCTAssertNotNil(candidate.token, "\(name) \(reading) → \(candidate)")
                    }
                }
                engine.endComposition()
            }
        }
    }

    /// After the first part is committed, the engine converts the rest
    func testConvertsTheRestAfterAPartialCommit() throws {
        for (name, engine) in try engines() {
            let reading = "きょうはいいてんき"
            let first = try XCTUnwrap(engine.candidates(for: ConversionRequest(reading: reading)).first { $0.text == "今日は" }, name)
            XCTAssertEqual(first.coveredCount, 4, name)
            engine.commit(first, learns: true)
            let rest = engine.candidates(for: ConversionRequest(reading: String(reading.dropFirst(4)), leftContext: "今日は"))
            XCTAssertTrue(rest.contains { $0.text == "いい天気" && $0.coveredCount == 5 }, "\(name): \(rest.prefix(8).map(\.text))")
            engine.endComposition()
        }
    }

    func testDoesNotLearnWhenToldNotTo() throws {
        for (name, engine) in try engines() {
            let before = texts("かんじ", engine)
            let candidates = engine.candidates(for: ConversionRequest(reading: "かんじ"))
            engine.commit(try other(candidates, "かんじ"), learns: false)
            engine.endComposition()
            XCTAssertEqual(texts("かんじ", engine), before, name)
        }
    }

    /// Without learning, the candidates are as at first. What was learned is used again afterwards
    func testLeavesOutLearningWhenTold() throws {
        for (name, engine) in try engines() {
            func texts(usesLearning: Bool) -> [String] {
                defer { engine.endComposition() }
                return engine.candidates(for: ConversionRequest(reading: "かんじ", usesLearning: usesLearning)).map(\.text)
            }
            let before = texts(usesLearning: true)
            let chosen = try other(engine.candidates(for: ConversionRequest(reading: "かんじ")), "かんじ")
            engine.commit(chosen, learns: true)
            engine.endComposition()
            let learned = texts(usesLearning: true)
            XCTAssertNotEqual(learned, before, name)
            XCTAssertEqual(texts(usesLearning: false), before, name)
            // Closing the keyboard meanwhile loses nothing
            engine.saveLearning()
            XCTAssertEqual(texts(usesLearning: false), before, name)
            XCTAssertEqual(texts(usesLearning: true), learned, name)
        }
    }

    /// Learning cleared while it is not used does not come back
    func testForgetsWhileLearningIsNotUsed() throws {
        for (name, engine) in try engines() {
            let before = texts("かんじ", engine)
            engine.commit(try other(engine.candidates(for: ConversionRequest(reading: "かんじ")), "かんじ"), learns: true)
            engine.endComposition()
            _ = engine.candidates(for: ConversionRequest(reading: "かんじ", usesLearning: false))
            engine.endComposition()
            engine.resetLearning()
            XCTAssertEqual(texts("かんじ", engine), before, name)
        }
    }

    /// The punctuation chosen in the settings (FlickSymbols.punctuationPairs) converts like 、 and 。
    func testConvertsWithOtherPunctuation() throws {
        for (name, engine) in try engines() {
            for pair in FlickSymbols.punctuationPairs.map({ $0.map(String.init) }) {
                let first = texts("きょうは\(pair[0])いいてんきです\(pair[1])", engine).first
                XCTAssertEqual(first, "今日は\(pair[0])いい天気です\(pair[1])", name)
            }
        }
    }

    /// A candidate of an earlier request, or one the keyboard added, must not make it learn something else
    func testDoesNotLearnCandidatesOfOtherRequests() throws {
        for (name, engine) in try engines() {
            let before = texts("かんじ", engine)
            let old = try other(engine.candidates(for: ConversionRequest(reading: "かんじ")), "かんじ")
            _ = engine.candidates(for: ConversionRequest(reading: "かん"))
            engine.commit(old, learns: true)
            engine.endComposition()
            _ = engine.candidates(for: ConversionRequest(reading: "かんじ"))
            engine.commit(ConversionCandidate(text: "ｶﾝｼﾞ", coveredCount: 3, kind: .added), learns: true)
            engine.endComposition()
            XCTAssertEqual(texts("かんじ", engine), before, name)
        }
    }

    func testLearnsAndForgets() throws {
        for (name, engine) in try engines() {
            let before = texts("かんじ", engine)
            let chosen = try other(engine.candidates(for: ConversionRequest(reading: "かんじ")), "かんじ")
            engine.commit(chosen, learns: true)
            engine.endComposition()
            let index = try XCTUnwrap(before.firstIndex(of: chosen.text))
            XCTAssertLessThan(try XCTUnwrap(texts("かんじ", engine).firstIndex(of: chosen.text)), index, name)
            engine.resetLearning()
            XCTAssertEqual(texts("かんじ", engine), before, name)
        }
    }
}
