import CoreText
import UIKit
import XCTest
@testable import KeyboardTestHost

/// The fonts to choose for the keys, as files and as drawn
final class KeyFontLoadingTests: XCTestCase {
    private static let kana = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
    private static let keys = kana + "小、。？！ABCabcqwertyuiopasdfghjklzxcvbnm0123456789"

    func testEveryFontLoads() {
        for font in KeyFont.all {
            guard let name = font.postScriptName else { continue }
            XCTAssertEqual(font.uiFont(size: 22).fontName, name, "\(font.title) を読めない")
            if let bold = font.boldPostScriptName {
                XCTAssertEqual(font.uiFont(size: 22, weight: .semibold).fontName, bold)
            }
        }
    }

    func testEveryFontHasTheCharactersOfTheKeys() {
        for font in KeyFont.all where font != .standard {
            var characters = Array(Self.keys.utf16)
            var glyphs = [CGGlyph](repeating: 0, count: characters.count)
            XCTAssertTrue(
                CTFontGetGlyphsForCharacters(font.uiFont(size: 22) as CTFont, &characters, &glyphs, characters.count),
                "\(font.title) にないキーの文字がある"
            )
        }
    }

    /// A character moved to the middle of its line must not leave it
    func testRiseIsSmall() {
        XCTAssertEqual(KeyFont.standard.rise, 0)
        for font in KeyFont.all {
            XCTAssertLessThan(abs(font.rise), 0.2, font.title)
        }
    }

    /// A label cuts off what is drawn outside it, so the tails of the letters must be within the candidate's label
    func testCandidateLabelHoldsTheTailsOfLetters() {
        for font in KeyFont.all where font != .standard {
            let uiFont = font.uiFont(size: CandidateStripView.candidateSize)
            var characters = Array("gjpqy".utf16)
            var glyphs = [CGGlyph](repeating: 0, count: characters.count)
            CTFontGetGlyphsForCharacters(uiFont as CTFont, &characters, &glyphs, characters.count)
            let bounds = CTFontGetBoundingRectsForGlyphs(uiFont as CTFont, .horizontal, &glyphs, nil, characters.count)
            XCTAssertGreaterThan(bounds.minY, uiFont.descender - CandidateStripView.fontMargin, font.title)
        }
    }

    /// The memory iOS counts against the keyboard (phys_footprint), for drawing the keys and many candidates.
    /// The keyboard may use only so much, so a font must not take more than a few MB. The numbers are in the test's log
    func testMemoryOfDrawing() throws {
        // Every kanji of the first level of JIS X 0208, more than anyone sees in one go
        let kanji = (0x4E00...0x9FFF).compactMap(UnicodeScalar.init).map(String.init)
            .filter { ($0.data(using: .shiftJIS)?.first).map { (0x88...0x97).contains($0) } ?? false }
        XCTAssertGreaterThan(kanji.count, 2900)
        // What drawing needs whichever font it is
        draw(.standard, kanji)
        for font in KeyFont.all {
            let before = try XCTUnwrap(KeyboardLog.memoryMB())
            autoreleasepool { draw(font, []) }
            let keys = try XCTUnwrap(KeyboardLog.memoryMB())
            autoreleasepool { draw(font, kanji) }
            let all = try XCTUnwrap(KeyboardLog.memoryMB())
            print(String(format: "KeyFont memory %@: keys %+.2fMB, and %d kanji %+.2fMB", font.id, keys - before, kanji.count, all - keys))
            XCTAssertLessThan(all - before, 15, font.title)
        }
    }

    private func draw(_ font: KeyFont, _ kanji: [String]) {
        let label = UILabel(frame: CGRect(x: 0, y: 0, width: 300, height: 40))
        let renderer = UIGraphicsImageRenderer(bounds: label.bounds)
        func draw(_ text: String, _ size: CGFloat) {
            label.font = font.uiFont(size: size)
            label.text = text
            _ = renderer.image { label.layer.render(in: $0.cgContext) }
        }
        for size: CGFloat in [10, 15, 18, 22, 28] { draw(String(Self.keys.prefix(20)), size) }
        for character in Self.keys { draw(String(character), 22) }
        for start in stride(from: 0, to: kanji.count, by: 15) {
            draw(kanji[start..<min(start + 15, kanji.count)].joined(), 18)
        }
    }
}
