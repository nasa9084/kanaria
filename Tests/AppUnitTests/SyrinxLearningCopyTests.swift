import XCTest
@testable import AppTestHost

/// What Syrinx learned, handed from Kanaria Dev's keyboard to its app
final class SyrinxLearningCopyTests: XCTestCase {
    func testFollowsTheKeyboardsFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SyrinxLearningCopyTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("syrinxHistory.json")
        let copy = SyrinxLearningCopy(folder: folder.appendingPathComponent("copy", isDirectory: true))

        // Nothing learned yet
        try copy.update(from: source)
        XCTAssertNil(copy.date)

        for text in ["one", "two"] {
            try Data(text.utf8).write(to: source)
            try copy.update(from: source)
            XCTAssertEqual(try String(contentsOf: copy.file, encoding: .utf8), text)
            XCTAssertNotNil(copy.date)
        }

        // Cleared
        try FileManager.default.removeItem(at: source)
        try copy.update(from: source)
        XCTAssertNil(copy.date)
    }
}
