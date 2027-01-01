import XCTest
@testable import AppTestHost

/// Choosing the font of the keys
final class KeyFontTests: XCTestCase {
    override func tearDown() {
        KeyboardSettings.chosenKeyFont = .standard
        KeyboardSettings.keyFontOnCandidates = true
        PaidFeatures.unlocked = []
    }

    func testEveryFontCanBeSavedAndRead() {
        XCTAssertEqual(Set(KeyFont.all.map(\.id)).count, KeyFont.all.count)
        for font in KeyFont.all {
            KeyboardSettings.chosenKeyFont = font
            XCTAssertEqual(KeyboardSettings.chosenKeyFont, font)
        }
    }

    func testFreeFontsNeedNoPurchase() {
        for font in KeyFont.free {
            KeyboardSettings.chosenKeyFont = font
            XCTAssertEqual(KeyboardSettings.activeKeyFont, font)
        }
    }

    func testDisplayFontIsUsedOnlyOnceBought() throws {
        let font = try XCTUnwrap(KeyFont(id: "dot"))
        KeyboardSettings.chosenKeyFont = font
        XCTAssertEqual(KeyboardSettings.activeKeyFont, .standard)
        PaidFeatures.unlocked = [.stickFont]
        XCTAssertEqual(KeyboardSettings.activeKeyFont, .standard)
        PaidFeatures.unlocked = [.dotFont]
        XCTAssertEqual(KeyboardSettings.activeKeyFont, font)
    }

    /// Buying one must not unlock another
    func testEveryDisplayFontIsBoughtOnItsOwn() {
        XCTAssertEqual(Set(KeyFont.display.compactMap(\.feature)).count, KeyFont.display.count)
        XCTAssertTrue(KeyFont.free.allSatisfy { $0.feature == nil })
    }

    func testCandidatesCanKeepTheSystemFont() throws {
        KeyboardSettings.chosenKeyFont = try XCTUnwrap(KeyFont(id: "mincho"))
        XCTAssertEqual(KeyboardSettings.activeCandidateFont.id, "mincho")
        KeyboardSettings.keyFontOnCandidates = false
        XCTAssertEqual(KeyboardSettings.activeCandidateFont, .standard)
        XCTAssertEqual(KeyboardSettings.activeKeyFont.id, "mincho")
    }

    /// The license of every font in the app has to be shown
    func testEveryBundledFontHasItsLicenseInTheList() {
        let fonts = OpenSourceLicenses.components.filter { $0.licenseName.hasPrefix("SIL Open Font License") }
        XCTAssertEqual(fonts.count, KeyFont.all.filter(\.isBundled).count)
        for font in fonts {
            XCTAssertTrue(font.licenseText.contains("PERMISSION & CONDITIONS"), font.name)
        }
    }
}
