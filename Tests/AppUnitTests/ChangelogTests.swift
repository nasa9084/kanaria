import XCTest
@testable import AppTestHost

final class ChangelogTests: XCTestCase {
    func testReadsVersionsGroupsAndChanges() {
        let changelog = Changelog(markdown: """
        # 更新履歴

        <!-- - a note, not a change -->
        - before any version

        ## 1.2

        - A
        - B

        ### 直したこと

        - C

        ## 1.1

        - D
        """)
        XCTAssertEqual(changelog.releases, [
            .init(version: "1.2", groups: [
                .init(title: nil, changes: ["A", "B"]),
                .init(title: "直したこと", changes: ["C"]),
            ]),
            .init(version: "1.1", groups: [.init(title: nil, changes: ["D"])]),
        ])
    }

    #if canImport(UIKit)
    /// CHANGELOG.md is in the app, says something about the version being built, and has every version once, newest first
    func testBundledChangelog() throws {
        let releases = Changelog.bundled.releases
        let version = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
        XCTAssertTrue(releases.contains { $0.version == version }, "CHANGELOG.md に \(version) がない")
        for release in releases {
            XCTAssertFalse(release.groups.isEmpty, "\(release.version) に変更が書かれていない")
            XCTAssertFalse(release.groups.contains { $0.changes.isEmpty }, "\(release.version) に中身のない見出しがある")
            // The first version has a single line and no headings
            XCTAssertTrue(
                release.version == "1.0" || release.groups.allSatisfy { $0.title != nil },
                "\(release.version) に「新機能」などの見出しの付いていない変更がある"
            )
        }
        for (newer, older) in zip(releases, releases.dropFirst()) {
            XCTAssertEqual(
                newer.version.compare(older.version, options: .numeric), .orderedDescending,
                "\(newer.version) と \(older.version) の順番が違う"
            )
        }
    }
    #endif
}
