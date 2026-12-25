@testable import Conversion
import XCTest

final class ConversionCandidateTests: XCTestCase {
    private func candidate(_ text: String, _ reading: String, covers count: Int, of typed: String) -> ConversionCandidate {
        var issued = IssuedCandidates<Void>()
        return ConversionCandidate(text: text, coveredCount: count, reading: reading, token: issued.issue(()), typed: typed)
    }

    func testKindComesFromTheReading() {
        XCTAssertEqual(candidate("漢字", "カンジ", covers: 3, of: "かんじ").kind, .conversion)
        XCTAssertEqual(candidate("かんじ", "カンジ", covers: 3, of: "かんじ").kind, .reading)
        XCTAssertEqual(candidate("感じる", "かんじる", covers: 3, of: "かんじ").kind, .prediction)
        XCTAssertEqual(candidate("学校", "がっこう", covers: 4, of: "かっこう").kind, .correction)
        // Only a part of what was typed
        XCTAssertEqual(candidate("今日", "キョウ", covers: 3, of: "きょうは").kind, .conversion)
        XCTAssertEqual(candidate("教派", "キョウハ", covers: 3, of: "きょうはいい").kind, .correction)
    }

    func testNeverCoversMoreThanWasTyped() {
        XCTAssertEqual(candidate("感じる", "かんじる", covers: 4, of: "かんじ").coveredCount, 3)
        XCTAssertEqual(candidate("感", "かん", covers: -1, of: "かんじ").coveredCount, 0)
    }

    func testOnlyTheLastRequestsCandidatesAreFound() {
        var issued = IssuedCandidates<String>()
        issued.startRequest()
        let old = ConversionCandidate(text: "a", coveredCount: 1, kind: .conversion, token: issued.issue("A"))
        XCTAssertEqual(issued.original(of: old), "A")
        issued.startRequest()
        let new = ConversionCandidate(text: "b", coveredCount: 1, kind: .conversion, token: issued.issue("B"))
        XCTAssertNil(issued.original(of: old))
        XCTAssertEqual(issued.original(of: new), "B")
        XCTAssertNil(issued.original(of: ConversionCandidate(text: "c", coveredCount: 1, kind: .added)))
    }

    func testNormalizesReadings() {
        XCTAssertEqual(KanaReading.normalized("ガッコウー"), "がっこうー")
        XCTAssertEqual(KanaReading.normalized(" ァヶヴ\n"), "ぁゖゔ")
        XCTAssertEqual(KanaReading.normalized("ｶﾞｯｺｳ"), "がっこう")
        XCTAssertTrue("ぁゖー".unicodeScalars.allSatisfy(KanaReading.isReadingCharacter))
        XCTAssertFalse("ア1a、".unicodeScalars.contains(where: KanaReading.isReadingCharacter))
    }
}
