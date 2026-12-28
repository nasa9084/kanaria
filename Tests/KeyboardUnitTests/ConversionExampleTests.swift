import Conversion
import XCTest
@testable import KeyboardTestHost

/// The same sentences converted with every engine, without anything learned.
/// Fails when a mistake that was fixed comes back. How many come first as they should is only reported
/// (run-tests.sh puts the lines starting with CONVERSION-EXAMPLES in the summary)
@MainActor
final class ConversionExampleTests: XCTestCase {
    /// How many came first when this was last measured. Raise it when an engine gets better
    private static let usual: [String: Int] = ["azookey": 162, "mozc": 174, "syrinx": 196]

    private var directory: URL!

    override func setUp() async throws {
        executionTimeAllowance = 300
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("ConversionExampleTests-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testExamplesAreWellFormed() {
        XCTAssertGreaterThan(ConversionExamples.all.count, 150)
        let keys = ConversionExamples.all.map { $0.leftContext + ">" + $0.reading }
        XCTAssertEqual(keys.count, Set(keys).count, "同じ例文が2つある")
        for example in ConversionExamples.all {
            XCTAssertFalse(example.answers.isEmpty, example.reading)
        }
    }

    func testAzooKey() {
        check("azookey", AzooKeyEngine(learningDirectory: directory))
    }

    func testMozc() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        check("mozc", try XCTUnwrap(MozcEngine(profileDirectory: directory)))
    }

    func testSyrinx() throws {
        try? FileManager.default.removeItem(at: SyrinxEngine.historyURL)
        check("syrinx", try XCTUnwrap(SyrinxEngine()))
    }

    private func check(_ name: String, _ engine: any ConversionEngine) {
        engine.resetLearning()
        func texts(_ reading: String, after leftContext: String = "") -> [String] {
            defer { engine.endComposition() }
            return engine.candidates(for: ConversionRequest(reading: reading, leftContext: leftContext)).map(\.text)
        }

        for (engines, reading, wrong) in ConversionExamples.neverOffered where engines.contains(name) {
            let found = texts(reading).filter { wrong.contains($0) }
            XCTAssertEqual(found, [], "\(name): \(reading) に、直したはずの候補が出た")
        }
        for (engineName, reading, text) in ConversionExamples.mustComeFirst where engineName == name {
            let candidates = texts(reading)
            XCTAssertEqual(candidates.first, text, "\(name): \(reading) → \(candidates.prefix(5))")
        }

        var misses: [String] = []
        for example in ConversionExamples.all {
            let candidates = texts(example.reading, after: example.leftContext)
            if !example.answers.contains(candidates.first ?? "") {
                let place = candidates.firstIndex { example.answers.contains($0) }.map { "\($0 + 1)番目" } ?? "候補にない"
                misses.append("\(example.leftContext)>\(example.reading) → \(candidates.first ?? "なし")（正解は\(place)）")
            }
        }
        let count = ConversionExamples.all.count
        let first = count - misses.count
        let usual = Self.usual[name]
        let drop = usual.map { first < $0 ? " ⚠️ 前は\($0)件" : "" } ?? ""
        print("CONVERSION-EXAMPLES \(name): 1番目が正解 \(first)/\(count)\(drop)")
        for miss in misses { print("CONVERSION-MISS \(name): \(miss)") }
    }
}
