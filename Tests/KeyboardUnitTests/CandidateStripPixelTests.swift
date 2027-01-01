import UIKit
import XCTest
@testable import KeyboardTestHost

/// The candidates are laid out on whole pixels (text placed between pixels is drawn blurred)
final class CandidateStripPixelTests: XCTestCase {
    func testPixelGrid() {
        XCTAssertEqual(PixelGrid.round(10.2, scale: 3), 10 + 1.0 / 3, accuracy: 0.0001)
        XCTAssertEqual(PixelGrid.ceil(10.01, scale: 3), 10 + 1.0 / 3, accuracy: 0.0001)
        XCTAssertEqual(PixelGrid.ceil(10.5, scale: 2), 10.5, accuracy: 0.0001)
        XCTAssertEqual(PixelGrid.ceil(10, scale: 3), 10, accuracy: 0.0001)
    }

    /// The cursor handle is placed to the right of this button
    func testClipboardButtonLeavesRoomForTheHandle() throws {
        let strip = CandidateStripView(frame: CGRect(x: 0, y: 0, width: 390, height: 37))
        strip.clipboardTitle = "貼り付け"
        strip.update(items: [], showsClipboard: true, clipboardConfirmation: nil)
        strip.layoutIfNeeded()
        let width = try XCTUnwrap(strip.subviews.lazy.compactMap { $0 as? UIScrollView }.first).contentSize.width
        XCTAssertGreaterThan(width, 60)
        XCTAssertLessThanOrEqual(width, CursorHandle.clipboardWidth)
        XCTAssertEqual(CursorHandle.center(in: 390, showsClipboard: true), 195)
        XCTAssertEqual(CursorHandle.center(in: 300, showsClipboard: true), 170)
        XCTAssertNil(CursorHandle.center(in: 200, showsClipboard: true))
        XCTAssertEqual(CursorHandle.center(in: 200, showsClipboard: false), 100)
    }

    func testCandidatesSitOnWholePixels() {
        for scale: CGFloat in [2, 3] {
            let content = CandidateStripContent()
            content.scale = scale
            // Texts of various widths, including a full-width one that gets the "全角" mark
            content.reload(items: ["愛", "藍色", "あいうえお", "ｌ", "Ｉ", "!?", "相合い傘"], showsClipboard: false)
            _ = content.layout(height: 37)
            var count = 0
            for view in content.subviews {
                for value in [view.frame.minX, view.frame.minY, view.frame.width, view.frame.height] {
                    let pixels = value * scale
                    XCTAssertEqual(pixels, pixels.rounded(), accuracy: 0.001, "\(view) が \(scale)x のピクセルの境目にない")
                }
                count += 1
            }
            XCTAssertGreaterThan(count, 7)
        }
    }
}
