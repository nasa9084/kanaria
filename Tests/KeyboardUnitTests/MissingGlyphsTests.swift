import Conversion
import XCTest
@testable import KeyboardTestHost

/// Characters iOS has no font for are not offered
final class MissingGlyphsTests: XCTestCase {
    func testLeavesOutHentaigana() {
        var glyphs = MissingGlyphs()
        let candidates = ["湯", "\u{1B0ED}", "由", "\u{1B11D}\u{1B119}"].map { ConversionCandidate(text: $0, coveredCount: 1, kind: .conversion) }
        XCTAssertEqual(glyphs.removed(from: candidates).map(\.text), ["湯", "由"])
        // The second time comes from what was looked up
        XCTAssertEqual(glyphs.removed(from: candidates).map(\.text), ["湯", "由"])
    }

    func testKeepsWhatCanBeShown() {
        var glyphs = MissingGlyphs()
        for text in ["𠮷野家", "𩸽", "😀", "🇯🇵", "👨‍👩‍👧", "ゆ", "ﾕ", ""] {
            XCTAssertFalse(glyphs.hasMissingGlyph(text), text)
        }
    }
}
