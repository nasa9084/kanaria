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
