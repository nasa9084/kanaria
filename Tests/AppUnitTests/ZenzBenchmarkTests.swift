import XCTest
@testable import AppTestHost

/// Kanaria Dev's measurement of the zenz models (without a model: the tests do not download one)
final class ZenzBenchmarkTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("ZenzBenchmarkTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    func testKeepsOnlyADownloadWithTheRightContents() async throws {
        let source = folder.appendingPathComponent("source")
        try Data("abc".utf8).write(to: source)
        let models = folder.appendingPathComponent("models", isDirectory: true)
        var model = ZenzBenchmark.Model(name: "test", bundledFile: nil, url: source, sha256: "wrong")
        do {
            _ = try await ZenzBenchmark.file(of: model, folder: models)
            XCTFail("a file with other contents was taken")
        } catch ZenzBenchmark.Failure.checksum {}

        model.sha256 = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        let file = try await ZenzBenchmark.file(of: model, folder: models)
        XCTAssertEqual(try Data(contentsOf: file), Data("abc".utf8))
        // Not downloaded again
        try FileManager.default.removeItem(at: source)
        let again = try await ZenzBenchmark.file(of: model, folder: models)
        XCTAssertEqual(again, file)
    }

    func testAFileThatIsNoModelIsReported() throws {
        let file = folder.appendingPathComponent("broken.gguf")
        try Data("abc".utf8).write(to: file)
        XCTAssertThrowsError(try ZenzBenchmark.measure(ZenzBenchmark.Model.all[0], file: file)) {
            XCTAssertEqual($0.localizedDescription, "zenz-v3.2-smallを読み込めませんでした。")
        }
    }

    func testReport() {
        let result = ZenzBenchmark.Measurement(
            model: "zenz-v3.2-xsmall", loading: 0.0301, times: (1...100).reversed().map { Double($0) / 1000 },
            memoryAfterLoading: 5, memoryAtMost: 12
        )
        XCTAssertEqual(ZenzBenchmark.report([result], device: "iPhone18,1", system: "26.0"), """
        iPhone18,1、iOS 26.0、候補6件の採点120回
        zenz-v3.2-xsmall: 中央値50.0ms、95%が95.0ms以内、最大100.0ms、読み込み30ms、メモリ+12MB（読み込み直後+5MB）
        """)
    }

    func testEveryQuestionHasAsManyDifferentCandidatesAsTheKeyboardScores() {
        for question in ZenzBenchmark.questions {
            XCTAssertEqual(Set(question.candidates).count, 6, question.reading)
        }
    }
}
