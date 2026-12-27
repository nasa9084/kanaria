import XCTest
@testable import AppTestHost
#if canImport(UIKit)
import UIKit
#endif

final class WhatsNewTests: XCTestCase {
    /// 1.9 and 1.10: compared as numbers, not as text
    private let all = ["1.10", "1.9", "1.5"].map { WhatsNew(version: $0, features: []) }

    private func unseen(seen: String?, current: String, isKeyboardAdded: Bool = true) -> String? {
        WhatsNew.unseen(in: all, seen: seen, current: current, isKeyboardAdded: isKeyboardAdded)?.version
    }

    func testShownOnceAfterAnUpdate() {
        XCTAssertEqual(unseen(seen: "1.9", current: "1.10"), "1.10")
        XCTAssertNil(unseen(seen: "1.10", current: "1.10"))
    }

    func testNothingForAVersionWithoutAnIntroduction() {
        XCTAssertNil(unseen(seen: "1.5", current: "1.6"))
        XCTAssertNil(unseen(seen: "1.5", current: "1.5.1"))
    }

    /// Several versions at once: the newest one that has an introduction
    func testSkippedVersions() {
        XCTAssertEqual(unseen(seen: "1.4", current: "1.6"), "1.5")
        XCTAssertEqual(unseen(seen: "1.4", current: "1.10"), "1.10")
    }

    /// An introduction written ahead of its release is not shown yet
    func testNothingFromAVersionAheadOfTheApp() {
        XCTAssertEqual(unseen(seen: "1.4", current: "1.9"), "1.9")
        XCTAssertNil(unseen(seen: "1.9", current: "1.9"))
    }

    /// Nothing recorded: an update from before introductions existed if the keyboard is added, and a new user if not
    func testNothingRecorded() {
        XCTAssertEqual(unseen(seen: nil, current: "1.5"), "1.5")
        XCTAssertNil(unseen(seen: nil, current: "1.5", isKeyboardAdded: false))
    }

    /// Every introduction has something in it and is for a version in the changelog, newest first
    func testIntroductions() {
        for (newer, older) in zip(WhatsNew.all, WhatsNew.all.dropFirst()) {
            XCTAssertEqual(newer.version.compare(older.version, options: .numeric), .orderedDescending)
        }
        for whatsNew in WhatsNew.all {
            XCTAssertFalse(whatsNew.features.isEmpty)
            #if canImport(UIKit)
            XCTAssertTrue(Changelog.bundled.releases.contains { $0.version == whatsNew.version }, "CHANGELOG.md に \(whatsNew.version) がない")
            for feature in whatsNew.features {
                XCTAssertNotNil(UIImage(systemName: feature.symbol), "\(feature.symbol) という記号がない")
            }
            #endif
        }
    }
}
