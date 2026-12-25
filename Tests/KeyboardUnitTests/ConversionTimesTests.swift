import XCTest
@testable import KeyboardTestHost

final class ConversionTimesTests: XCTestCase {
    func testReportsEveryBatchForOneEngine() {
        var times = ConversionTimes()
        XCTAssertNil(times.add(9, engine: .mozc))
        for index in 1..<ConversionTimes.batch {
            XCTAssertNil(times.add(Double(index) / 1000, engine: .syrinx))
        }
        let line = times.add(0.1, engine: .syrinx)
        XCTAssertEqual(line, "syrinx の変換100回: 中央値50.0ms、95%が95.0ms以内、最大100.0ms")
        XCTAssertNil(times.add(0.1, engine: .syrinx))
    }
}
