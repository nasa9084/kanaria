import KanaKanjiConverterModuleWithDefaultDictionary
import XCTest
@testable import KeyboardTestHost

/// Learning carried between Kanaria and Kanaria Dev, on the keyboard's side with the real engines.
/// (The steps themselves are tested in AppUnitTests/DataCopyTests)
final class LearningTransferTests: KeyboardStateTestCase {
    private var root: URL!
    private var transfer: LearningTransfer!
    private var suite: String!

    override func setUp() async throws {
        try await super.setUp()
        suite = "LearningTransferTests-\(UUID().uuidString)"
        root = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        transfer = LearningTransfer(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)), container: root)
        state.learningTransferOverride = transfer
        state.hasFullAccessOverride = true
    }

    override func tearDown() async throws {
        try await super.tearDown()
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: root)
    }

    private var marker: URL { KeyboardState.learningDirectory.appendingPathComponent("marker") }

    func testCopyOutThenReplaceThenPutBack() throws {
        type("かんじ")
        state.tapCandidate(0)
        transfer.ask(.copyOut)
        state.reloadSettings()
        XCTAssertEqual(transfer.result?.succeeded, true)
        XCTAssertTrue(transfer.outgoing.exists)

        // Give it back with a file that tells it apart
        try transfer.outgoing.copy(to: transfer.incoming)
        try Data().write(to: transfer.incoming.folder.appendingPathComponent("KanaKanji/marker"))
        let replaced = transfer.ask(.replace)
        // Not while something is being typed
        type("か")
        state.reloadSettings()
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
        state.commitAsIs()
        state.reloadSettings()
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
        type("かんじ")
        XCTAssertFalse(state.candidates.isEmpty, "入れ替えたあとに変換できない")
        state.commitAsIs()

        transfer.ask(.putBack, undoing: replaced)
        state.reloadSettings()
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
        type("かんじ")
        XCTAssertFalse(state.candidates.isEmpty, "戻したあとに変換できない")
    }

    /// Mozc's history can be read after its password was encrypted for another app and back.
    /// (That Mozc itself reads the result is what shows that MozcKeyFile does the same as Mozc)
    func testMozcHistoryIsReadableByTheOtherApp() throws {
        try XCTSkipIf(MozcEngine.dataURL == nil, "このビルドには Mozc のデータがない")
        let vendorID = try XCTUnwrap(UIDevice.current.identifierForVendor?.uuidString)
        let learned = root.appendingPathComponent("KanaKanji", isDirectory: true)
        var chosen = ""
        try autoreleasepool {
            let engine = try XCTUnwrap(MozcEngine(profileDirectory: learned.appendingPathComponent("Mozc", isDirectory: true)))
            // Choose a conversion that is not first, so that learning shows. By name, because Mozc also offers words with
            // another reading (がん), which it does not learn
            let candidates = self.candidates("かんじ", engine)
            let pick = try XCTUnwrap(candidates.dropFirst().first { ["漢字", "感じ", "幹事"].contains($0.text) })
            chosen = pick.text
            engine.commit(pick, learns: true)
            engine.endComposition()
            XCTAssertEqual(self.candidates("かんじ", engine).first?.text, chosen)
        }
        let password = try MozcKeyFile.unwrap(
            Data(contentsOf: learned.appendingPathComponent("Mozc/\(MozcKeyFile.name)")), vendorID: vendorID
        )
        XCTAssertEqual(password.count, 32)

        // As if another app had written it: encrypt the password for that app, then let the copy bring it back to this one
        let other = "00000000-0000-0000-0000-000000000000"
        try MozcKeyFile.rewrap(in: learned.appendingPathComponent("Mozc"), from: vendorID, to: other)
        XCTAssertNotEqual(try? MozcKeyFile.unwrap(
            Data(contentsOf: learned.appendingPathComponent("Mozc/\(MozcKeyFile.name)")), vendorID: vendorID
        ), password)
        try transfer.outgoing.write(from: learned, vendorID: other)
        let received = root.appendingPathComponent("received", isDirectory: true)
        try transfer.outgoing.read(to: received, vendorID: vendorID)
        let engine = try XCTUnwrap(MozcEngine(profileDirectory: received.appendingPathComponent("Mozc", isDirectory: true)))
        XCTAssertEqual(candidates("かんじ", engine).first?.text, chosen, "写した先で学習が効かない")
    }

    private func candidates(_ kana: String, _ engine: MozcEngine) -> [ConversionCandidate] {
        var composing = ComposingText()
        composing.insertAtCursorPosition(kana, inputStyle: .direct)
        return engine.candidates(for: composing, request: ConversionRequest())
    }
}
