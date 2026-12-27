import XCTest
@testable import AppTestHost

/// The Zenzai model chosen in the settings
final class ZenzaiModelTests: XCTestCase {
    private let key = "keyboard.zenzaiModel"

    override func setUp() { AppGroup.defaults.removeObject(forKey: key) }
    override func tearDown() { AppGroup.defaults.removeObject(forKey: key) }

    func testChoosing() {
        XCTAssertEqual(KeyboardSettings.zenzaiModel, .small)
        KeyboardSettings.zenzaiModel = .xsmall
        XCTAssertEqual(AppGroup.defaults.string(forKey: key), "zenz-v3.2-xsmall")
        XCTAssertEqual(KeyboardSettings.zenzaiModel, .xsmall)
    }

    /// A model that this version does not have, chosen in another version
    func testUnknownModel() {
        AppGroup.defaults.set("zenz-v9", forKey: key)
        XCTAssertEqual(KeyboardSettings.zenzaiModel, .small)
    }
}
