import Conversion
import XCTest
@testable import KeyboardTestHost

/// The arrows among the candidates of やじるし
final class ArrowOrderTests: XCTestCase {
    private func arranged(_ texts: [String]) -> [String] {
        ArrowOrder.arranged(texts.map { ConversionCandidate(text: $0, coveredCount: 4, kind: .conversion) }).map(\.text)
    }

    func testCommonArrowsComeFirst() {
        XCTAssertEqual(
            arranged(["矢印", "↗", "⇐", "↓", "⇔", "→", "↔️", "↑", "←", "⇒", "ヤジルシ"]),
            ["矢印", "→", "←", "↑", "↓", "⇒", "⇔", "↔️", "↗", "⇐", "ヤジルシ"]
        )
    }

    /// Learning put it ahead of the word
    func testAnArrowApartFromTheOthersStays() {
        XCTAssertEqual(arranged(["↓", "矢印", "↑", "←", "↓", "→"]), ["↓", "矢印", "→", "←", "↑", "↓"])
    }

    /// The symbols of other readings, such as one that has only →
    func testOtherCandidatesAreLeftAlone() {
        for texts in [["右", "→", "⇒", "☞"], ["きごう", "＋", "→", "←"], ["矢印"], []] {
            XCTAssertEqual(arranged(texts), texts)
        }
    }
}

/// The flicks of the "゛゜小" key
final class KanaMarkTests: XCTestCase {
    func testMarks() {
        for (kana, dakuten, handakuten) in [("は", "ば", "ぱ"), ("ぱ", "ば", "ぱ"), ("つ", "づ", nil), ("っ", "づ", nil), ("ぅ", "ゔ", nil), ("か", "が", nil), ("や", nil, nil), ("ん", nil, nil)] as [(Character, Character?, Character?)] {
            XCTAssertEqual(KanaTable.variant(of: kana, mark: "゛"), dakuten, "\(kana)")
            XCTAssertEqual(KanaTable.variant(of: kana, mark: "゜"), handakuten, "\(kana)")
        }
    }
}
