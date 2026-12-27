import XCTest
@testable import KeyboardTestHost

final class RecentCommitTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_798_000_000)

    func testIsDeletedOnceAllOfItIs() {
        var commit = RecentCommit(text: "漢字", date: start)
        XCTAssertTrue(commit.noteDeletion(toLineStart: false, textBefore: "明日の漢字", at: start))
        XCTAssertFalse(commit.isDeleted)
        XCTAssertTrue(commit.noteDeletion(toLineStart: false, textBefore: "明日の漢", at: start))
        XCTAssertTrue(commit.isDeleted)
        XCTAssertFalse(commit.noteDeletion(toLineStart: false, textBefore: "明日の", at: start))
    }

    func testIsDeletedWithItsLine() {
        var commit = RecentCommit(text: "漢字", date: start)
        XCTAssertTrue(commit.noteDeletion(toLineStart: true, textBefore: "明日の漢字", at: start))
        XCTAssertTrue(commit.isDeleted)
    }

    func testLeavesOutOtherTextAndLaterDeletions() {
        var commit = RecentCommit(text: "漢字", date: start)
        XCTAssertFalse(commit.noteDeletion(toLineStart: false, textBefore: "漢字を", at: start))
        XCTAssertFalse(commit.noteDeletion(toLineStart: false, textBefore: "漢字", at: start + 61))
        XCTAssertEqual(commit.deleted, 0)
    }
}
