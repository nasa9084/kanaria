import KanaKanjiConverterModuleWithDefaultDictionary
import XCTest
@testable import KeyboardTestHost

/// Kanaria Dev's record of what is typed, from the keys to the file, with the real engine
final class InputRecorderTests: KeyboardStateTestCase {
    private var store: InputRecordStore!
    private var recorder: InputRecorder!
    private var isPaused = false
    private var now = Date(timeIntervalSince1970: 1_798_000_000)

    override func setUp() async throws {
        try await super.setUp()
        store = InputRecordStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent("InputRecorderTests-\(UUID().uuidString)"))
        recorder = InputRecorder(store: store, isPaused: { [unowned self] in isPaused }, now: { [unowned self] in now })
        KeyboardState.conversionObserver = recorder
    }

    override func tearDown() async throws {
        KeyboardState.conversionObserver = nil
        try await super.tearDown()
        recorder.flush()
        try? FileManager.default.removeItem(at: store.folder)
    }

    /// Oldest first
    private var records: [InputRecord] {
        recorder.flush()
        return store.recent(100).reversed()
    }

    private func choose(_ text: String) throws {
        state.tapCandidate(try XCTUnwrap(state.candidates.firstIndex { $0.text == text }, "候補に「\(text)」がない"))
    }

    func testChosenCandidate() throws {
        proxy.reset(before: "明日の")
        type("かんじ")
        let shown = state.candidates.map(\.text)
        try choose("漢字")
        let record = try XCTUnwrap(records.first)
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(record.left, "明日の")
        XCTAssertEqual(record.reading, "かんじ")
        XCTAssertEqual(record.target, "かんじ")
        XCTAssertEqual(record.text, "漢字")
        XCTAssertEqual(record.covered, 3)
        XCTAssertEqual(record.rank, shown.firstIndex(of: "漢字").map { $0 + 1 })
        XCTAssertEqual(record.kind, .conversion)
        XCTAssertEqual(record.candidates?.map(\.text), Array(shown.prefix(InputRecorder.maxCandidates)))
        XCTAssertNotNil(record.engine)
    }

    func testCommittedAsTyped() throws {
        type("かんじ")
        state.commitAsIs()
        let record = try XCTUnwrap(records.first)
        XCTAssertEqual(record.text, "かんじ")
        XCTAssertEqual(record.kind, .reading)
        XCTAssertEqual(record.covered, 3)
        XCTAssertNil(record.rank)
    }

    /// The parts of one composition share a number, and the later part has the earlier one on its left
    func testPartsOfOneComposition() throws {
        type("きょうはいいてんき")
        let index = try XCTUnwrap(state.candidates.firstIndex { candidate in
            var rest = ComposingText()
            rest.insertAtCursorPosition("きょうはいいてんき", inputStyle: .direct)
            rest.prefixComplete(composingCount: candidate.composingCount)
            return !rest.isEmpty
        })
        state.tapCandidate(index)
        state.commitAsIs()
        type("か")
        state.commitAsIs()
        let records = self.records
        XCTAssertEqual(records.count, 3)
        XCTAssertLessThan(try XCTUnwrap(records[0].covered), 9)
        XCTAssertEqual(records[0].composition, records[1].composition)
        XCTAssertEqual(records[1].left, records[0].text)
        XCTAssertEqual(records[1].reading.map(\.count), records[0].covered.map { 9 - $0 })
        XCTAssertNotEqual(records[1].composition, records[2].composition)
    }

    func testDeletedRightAfterAndTypedAgain() throws {
        proxy.reset(before: "あ")
        type("かんじ")
        try choose("漢字")
        state.delete()
        state.delete()
        // This one is not of the commit any more
        state.delete()
        type("かんじ")
        state.commitAsIs()
        let records = self.records
        XCTAssertEqual(records.map(\.event), [.commit, .delete, .delete, .commit])
        XCTAssertEqual(records[1].commit, records[0].commit)
        XCTAssertEqual(records.compactMap(\.deleted), [1, 2])
        XCTAssertEqual(records[3].retypes, records[0].commit)
    }

    func testDeletingLaterOrOtherTextIsNotRecorded() throws {
        type("かんじ")
        state.commitAsIs()
        // Something else was typed after it
        proxy.insertText("x")
        state.delete()
        XCTAssertEqual(records.count, 1)
        now += InputRecorder.deletionWindow + 1
        state.delete()
        XCTAssertEqual(records.count, 1)
    }

    func testPaused() {
        isPaused = true
        type("かんじ")
        state.commitAsIs()
        state.delete()
        XCTAssertTrue(records.isEmpty)
    }

    func testPasswordFieldIsNotRecorded() {
        proxy.textContentType = .password
        type("かんじ")
        state.commitAsIs()
        state.delete()
        XCTAssertTrue(records.isEmpty)
        // Nor does anything of it stay for the next field
        proxy.textContentType = nil
        proxy.reset()
        type("か")
        state.commitAsIs()
        XCTAssertEqual(records.map(\.left), [""])
    }

    func testKinds() {
        func kind(_ text: String, _ reading: String?, _ typed: String, isWhole: Bool = true) -> InputRecord.Kind {
            InputRecorder.kind(text: text, reading: reading, typed: typed, isWhole: isWhole)
        }
        XCTAssertEqual(kind("漢字", "カンジ", "かんじ"), .conversion)
        XCTAssertEqual(kind("かんじ", "カンジ", "かんじ"), .reading)
        XCTAssertEqual(kind("感じる", "かんじる", "かんじ"), .prediction)
        XCTAssertEqual(kind("学校", "がっこう", "かっこう"), .correction)
        XCTAssertEqual(kind("ｶﾝｼﾞ", nil, "かんじ"), .added)
    }
}
