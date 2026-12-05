import XCTest
@testable import AppTestHost

/// The part that builds the App Group ID from the Bundle ID
final class AppGroupTests: XCTestCase {
    func testLowercaseKeyboardExtensionUsesAppGroup() {
        XCTAssertEqual(AppGroup.groupID(forBundleID: "tech.web-apps.kanaria.keyboard"), "group.tech.web-apps.kanaria")
    }

    func testSuffixIsCaseSensitive() {
        // The registered App ID is lowercase, so an uppercase suffix is not an extension of this app
        XCTAssertEqual(AppGroup.groupID(forBundleID: "tech.web-apps.kanaria.Keyboard"), "group.tech.web-apps.kanaria.Keyboard")
    }

    func testAppWithoutSuffixKeepsItsBundleID() {
        XCTAssertEqual(AppGroup.groupID(forBundleID: "tech.web-apps.kanaria"), "group.tech.web-apps.kanaria")
    }

    func testTeamIDSuffixIsKept() {
        // When a re-signer appends the team ID, the extension suffix is not at the end and nothing is removed
        XCTAssertEqual(AppGroup.groupID(forBundleID: "tech.web-apps.kanaria.keyboard.ABCDE12345"),
                       "group.tech.web-apps.kanaria.keyboard.ABCDE12345")
    }
}
