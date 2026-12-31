import XCTest
@testable import AppTestHost

/// The files of Kanaria Dev's record: writing, reading back, and exporting and deleting a period
final class InputRecordStoreTests: XCTestCase {
    private var store: InputRecordStore!
    private let start = Date(timeIntervalSince1970: 1_798_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    override func setUp() {
        store = InputRecordStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent("InputRecordStoreTests-\(UUID().uuidString)"))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: store.folder)
    }

    private func add(_ id: String, at date: Date, event: InputRecord.Event = .commit) throws {
        var record = InputRecord(event: event, at: date, commit: id, build: "1.0 (1)")
        record.text = "改行\nと「引用\"」"
        try store.append(record)
    }

    private func ids(_ data: Data) -> [String] {
        data.split(separator: UInt8(ascii: "\n")).compactMap { InputRecordStore.decode(Data($0))?.commit }
    }

    func testReadsBackWhatWasWritten() throws {
        var record = InputRecord(event: .commit, at: start, commit: "a", build: "1.0 (1)")
        record.text = "今日は\n"
        record.candidates = [.init(text: "今日は", covered: 4, kind: .conversion)]
        try store.append(record)
        XCTAssertEqual(store.recent(10), [record])
        XCTAssertGreaterThan(store.size, 0)
    }

    func testRecentIsNewestFirstAcrossDays() throws {
        for (index, id) in ["a", "b", "c", "d"].enumerated() {
            try add(id, at: start + Double(index / 2) * day + Double(index))
        }
        XCTAssertEqual(store.files.count, 2)
        XCTAssertEqual(store.recent(3).map(\.commit), ["d", "c", "b"])
    }

    func testFindsTheProblemsAmongTheCommits() throws {
        for index in 0..<3 {
            try add("\(index)", at: start + Double(index) * day)
            var record = InputRecord(event: .problem, at: start + Double(index) * day + 1, commit: "p\(index)", build: "1.0 (1)")
            record.problem = "キーがない"
            record.log = ["1行目", "2行目"]
            try store.append(record)
        }
        XCTAssertEqual(store.problems(2).map(\.commit), ["p2", "p1"])
        XCTAssertEqual(store.problems(10).last?.log, ["1行目", "2行目"])
        // Exported with the rest, and not counted as commits
        let all = try store.export(.distantPast ... .distantFuture)
        XCTAssertEqual(ids(all.data), ["0", "p0", "1", "p1", "2", "p2"])
        XCTAssertEqual(all.commits, 3)
    }

    func testExportsOnlyThePeriod() throws {
        for index in 0..<5 {
            try add("\(index)", at: start + Double(index) * day)
        }
        try add("2", at: start + 2 * day + 1, event: .delete)
        let part = try store.export(start + day ... start + 3 * day)
        XCTAssertEqual(ids(part.data), ["1", "2", "2", "3"])
        XCTAssertEqual(part.commits, 3)
        XCTAssertEqual(try store.export(.distantPast ... .distantFuture).commits, 5)
        XCTAssertTrue(try store.export(start + 10 * day ... start + 11 * day).data.isEmpty)
    }

    func testDeletesOnlyThePeriod() throws {
        for index in 0..<4 {
            try add("\(index)", at: start + Double(index) * 60)
        }
        try store.delete(start + 60 ... start + 120)
        XCTAssertEqual(ids(try store.export(.distantPast ... .distantFuture).data), ["0", "3"])
        // Writing goes on after it
        try add("4", at: start + 240)
        XCTAssertEqual(ids(try store.export(.distantPast ... .distantFuture).data), ["0", "3", "4"])
        try store.delete(.distantPast ... .distantFuture)
        XCTAssertTrue(store.files.isEmpty)
        XCTAssertEqual(store.size, 0)
    }

    #if os(iOS)
    func testChosenPeriodIncludesTheLastMinute() {
        let minute = Calendar.current.dateInterval(of: .minute, for: start)!.start
        let range = InputRecordView.range(.custom, from: minute + 30, to: minute + 30)
        XCTAssertTrue(range.contains(minute))
        XCTAssertTrue(range.contains(minute + 59))
        XCTAssertFalse(range.contains(minute + 60))
    }
    #endif
}
