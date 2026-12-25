import XCTest
@testable import AppTestHost

/// Copying data between Kanaria and Kanaria Dev: the app's side (DataCopy) and the keyboards' side (LearningTransferHandler),
/// with folders and settings standing in for the two apps
@MainActor
final class DataCopyTests: XCTestCase {
    /// One app with its keyboard
    private struct FakeApp {
        let transfer: LearningTransfer
        let handler: LearningTransferHandler
        let suites: [String]

        init(_ name: String, root: URL) throws {
            let id = UUID().uuidString
            suites = ["DataCopyTests-group-\(id)", "DataCopyTests-local-\(id)"]
            let container = root.appendingPathComponent("\(name)-group", isDirectory: true)
            let support = root.appendingPathComponent("\(name)-keyboard", isDirectory: true)
            for folder in [container, support] {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            transfer = LearningTransfer(defaults: UserDefaults(suiteName: suites[0])!, container: container)
            handler = LearningTransferHandler(
                transfer: transfer, learningDirectory: support.appendingPathComponent("KanaKanji", isDirectory: true),
                localDefaults: UserDefaults(suiteName: suites[1])!, vendorID: name
            )
        }

        /// The keyboard appears
        @discardableResult
        func openKeyboard(hasFullAccess: Bool = true) -> LearningTransferHandler.Outcome? {
            handler.pending.map { handler.perform($0, hasFullAccess: hasFullAccess) }
        }

        func learn(_ text: String) throws {
            let mozc = handler.learningDirectory.appendingPathComponent("Mozc", isDirectory: true)
            try FileManager.default.createDirectory(at: mozc, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: handler.learningDirectory.appendingPathComponent("memory.louds"))
            try Data(text.utf8).write(to: mozc.appendingPathComponent(".history.db"))
        }

        /// What was learned, if both files agree
        var learned: String? {
            let one = try? String(contentsOf: handler.learningDirectory.appendingPathComponent("memory.louds"), encoding: .utf8)
            let other = try? String(contentsOf: handler.learningDirectory.appendingPathComponent("Mozc/.history.db"), encoding: .utf8)
            return one == other ? one : "食い違い"
        }

        var color: String? {
            get { transfer.defaults.string(forKey: "keyboard.accentColor") }
            nonmutating set { transfer.defaults.set(newValue, forKey: "keyboard.accentColor") }
        }
    }

    private var root: URL!
    private var kanaria: FakeApp!
    private var dev: FakeApp!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("DataCopyTests-\(UUID().uuidString)", isDirectory: true)
        kanaria = try FakeApp("kanaria", root: root)
        dev = try FakeApp("dev", root: root)
        try kanaria.learn("本家")
        kanaria.color = "111111"
        try dev.learn("開発版")
        dev.color = "222222"
    }

    override func tearDown() async throws {
        for suite in kanaria.suites + dev.suites {
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        try? FileManager.default.removeItem(at: root)
    }

    private func makeCopy() -> DataCopy { DataCopy(kanaria: kanaria.transfer, dev: dev.transfer) }

    private func filesLeft(in app: FakeApp) -> Bool { app.transfer.outgoing.exists || app.transfer.incoming.exists }

    func testCopyFromKanaria() async {
        let copy = makeCopy()
        copy.start(.fromKanaria)
        copy.proceed()
        XCTAssertEqual(dev.color, "222222", "Kanariaのキーボードが答えるまで何も変えない")
        XCTAssertEqual(kanaria.openKeyboard(), .done(.copyOut))
        copy.proceed()
        XCTAssertEqual(dev.color, "111111")
        XCTAssertEqual(dev.learned, "開発版", "学習が入れ替わるのは開発版のキーボードが出たとき")
        XCTAssertEqual(dev.openKeyboard(), .done(.replace))
        copy.proceed()
        XCTAssertEqual(dev.learned, "本家")
        XCTAssertEqual(copy.message, .copied(.fromKanaria))
        XCTAssertNil(copy.step)
        // Kanaria is as it was, and no copy of the learning is left lying around
        XCTAssertEqual(kanaria.learned, "本家")
        XCTAssertEqual(kanaria.color, "111111")
        XCTAssertFalse(filesLeft(in: kanaria))
        XCTAssertFalse(filesLeft(in: dev))
        XCTAssertNil(kanaria.openKeyboard(), "同じ頼みを2回しない")
        XCTAssertNil(dev.openKeyboard())
    }

    func testCopyToKanariaAndUndo() async {
        let copy = makeCopy()
        copy.start(.toKanaria)
        dev.openKeyboard()
        copy.proceed()
        kanaria.openKeyboard()
        copy.proceed()
        XCTAssertEqual(kanaria.learned, "開発版")
        XCTAssertEqual(kanaria.color, "222222")

        // Undo after a relaunch
        let relaunched = makeCopy()
        XCTAssertNotNil(relaunched.undos[.toKanaria])
        relaunched.undo(.toKanaria)
        XCTAssertEqual(kanaria.color, "111111")
        XCTAssertEqual(kanaria.openKeyboard(), .done(.putBack))
        relaunched.proceed()
        XCTAssertEqual(kanaria.learned, "本家")
        XCTAssertEqual(relaunched.message, .undone(.toKanaria))
        XCTAssertNil(relaunched.undos[.toKanaria])
    }

    /// Undone before the keyboard took the learning: the keyboard's own learning stays
    func testUndoBeforeTheKeyboardAppeared() async {
        let copy = makeCopy()
        copy.start(.toKanaria)
        dev.openKeyboard()
        copy.proceed()
        copy.undo(.toKanaria)
        XCTAssertEqual(kanaria.color, "111111")
        kanaria.openKeyboard()
        copy.proceed()
        XCTAssertEqual(kanaria.learned, "本家")
        XCTAssertFalse(filesLeft(in: kanaria))
        XCTAssertNil(copy.step)
    }

    func testStopWhileWaitingForTheSource() async {
        let copy = makeCopy()
        copy.start(.fromKanaria)
        copy.stopWaiting()
        XCTAssertNil(kanaria.openKeyboard())
        XCTAssertEqual(dev.color, "222222")
        XCTAssertTrue(copy.undos.isEmpty)
    }

    /// The source must not be asked for its learning while it still has to take some
    func testCopyBackWaitsForTheEarlierCopy() async {
        let copy = makeCopy()
        copy.start(.fromKanaria)
        kanaria.openKeyboard()
        copy.proceed()
        copy.stopWaiting()
        copy.start(.toKanaria)
        XCTAssertNil(copy.step)
        XCTAssertEqual(dev.openKeyboard(), .done(.replace))
        copy.start(.toKanaria)
        XCTAssertNotNil(copy.step)
    }

    func testCopyingOutNeedsFullAccess() async {
        kanaria.transfer.ask(.copyOut)
        XCTAssertEqual(kanaria.openKeyboard(hasFullAccess: false), .waiting)
        XCTAssertNil(kanaria.transfer.result)
        XCTAssertEqual(kanaria.openKeyboard(), .done(.copyOut))
        XCTAssertEqual(kanaria.transfer.result?.succeeded, true)
    }

    /// Taking learning works without Full Access, but the keyboard cannot say so
    func testReplacingWithoutFullAccess() async throws {
        try kanaria.transfer.incoming.write(from: dev.handler.learningDirectory, vendorID: "kanaria")
        kanaria.transfer.ask(.replace)
        XCTAssertEqual(kanaria.openKeyboard(hasFullAccess: false), .done(.replace))
        XCTAssertEqual(kanaria.learned, "開発版")
        XCTAssertNil(kanaria.transfer.result)
        XCTAssertNil(kanaria.openKeyboard())
    }

    /// A replace with nothing to take fails, is given up after a few tries, and leaves the learning alone
    func testFailedReplaceKeepsTheLearning() async {
        kanaria.transfer.ask(.replace)
        XCTAssertEqual(kanaria.openKeyboard(), .failed(givenUp: false))
        XCTAssertEqual(kanaria.openKeyboard(), .failed(givenUp: false))
        XCTAssertEqual(kanaria.openKeyboard(), .failed(givenUp: true))
        XCTAssertNil(kanaria.openKeyboard())
        XCTAssertEqual(kanaria.transfer.result?.succeeded, false)
        XCTAssertEqual(kanaria.learned, "本家")
    }

    /// iOS stopped the keyboard between setting its learning aside and taking the new one: nothing is lost
    func testReplaceInterruptedPartway() async throws {
        try kanaria.transfer.incoming.write(from: dev.handler.learningDirectory, vendorID: "kanaria")
        kanaria.transfer.ask(.replace)
        try FileManager.default.moveItem(at: kanaria.handler.learningDirectory, to: kanaria.handler.keptDirectory)
        let request = try XCTUnwrap(kanaria.handler.pending)
        XCTAssertEqual(kanaria.openKeyboard(), .done(.replace))
        XCTAssertEqual(kanaria.learned, "開発版")
        kanaria.transfer.ask(.putBack, undoing: request.time)
        XCTAssertEqual(kanaria.openKeyboard(), .done(.putBack))
        XCTAssertEqual(kanaria.learned, "本家")
    }

    /// A keyboard that has never learned anything has no folder yet
    func testNothingLearnedYet() async throws {
        try FileManager.default.removeItem(at: kanaria.handler.learningDirectory)
        let copy = makeCopy()
        copy.start(.fromKanaria)
        kanaria.openKeyboard()
        copy.proceed()
        dev.openKeyboard()
        copy.proceed()
        XCTAssertEqual(copy.message, .copied(.fromKanaria))
        XCTAssertNil(dev.learned)
    }

    /// Clearing learning also drops what was set aside
    func testForgettingTheKeptLearning() async throws {
        try kanaria.transfer.incoming.write(from: dev.handler.learningDirectory, vendorID: "kanaria")
        let request = kanaria.transfer.ask(.replace)
        kanaria.openKeyboard()
        kanaria.handler.forgetKept()
        XCTAssertFalse(FileManager.default.fileExists(atPath: kanaria.handler.keptDirectory.path))
        kanaria.transfer.ask(.putBack, undoing: request)
        kanaria.openKeyboard()
        XCTAssertEqual(kanaria.learned, "開発版")
    }

    func testOnlyTheUsersSettingsAreCopied() async {
        for key in ["keyboard.accentColor", "keyboard.snippets", "keyboard.userDictionary", "keyboard.flickDistance"] {
            XCTAssertTrue(DataCopy.isSetting(key), key)
        }
        for key in ["keyboard.log.visibleProcess", "keyboard.log.record.keyTouch", "keyboard.learningResetRequestedAt",
                    "keyboard.learningTransfer.request", "keyboard.systemUserDictionary", "dev.copy.step", "AppleLanguages"] {
            XCTAssertFalse(DataCopy.isSetting(key), key)
        }
    }

    /// The destination ends up the same as the source, including what the source does not have
    func testReplacingSettings() async {
        let from = kanaria.transfer.defaults
        let to = dev.transfer.defaults
        from.set(["あ": 20.0], forKey: "keyboard.flickDistanceOverrides")
        from.set(Data([1, 2]), forKey: "keyboard.snippets")
        to.set(true, forKey: "keyboard.qwertyNumberRow")
        to.set("残す", forKey: "keyboard.log.visibleProcess")
        DataCopy.replaceSettings(in: to, with: DataCopy.settings(in: from).values)
        XCTAssertEqual(to.dictionary(forKey: "keyboard.flickDistanceOverrides") as? [String: Double], ["あ": 20.0])
        XCTAssertEqual(to.data(forKey: "keyboard.snippets"), Data([1, 2]))
        XCTAssertNil(to.object(forKey: "keyboard.qwertyNumberRow"))
        XCTAssertEqual(to.string(forKey: "keyboard.log.visibleProcess"), "残す")
    }
}
