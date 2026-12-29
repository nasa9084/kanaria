import XCTest

final class SettingCombinationsTests: XCTestCase {
    func testEveryTwoChoicesAppearTogether() {
        let counts = [5, 5, 3, 3, 2, 2, 2, 4, 2, 2]
        var combinations = SettingCombinations(counts: counts, seed: 1)
        let rows = combinations.pairwise()
        for first in counts.indices {
            for second in counts.indices where second > first {
                let pairs = Set(rows.map { [$0[first], $0[second]] })
                XCTAssertEqual(pairs.count, counts[first] * counts[second], "\(first)と\(second)")
            }
        }
        XCTAssertLessThan(rows.count, 45, "組み合わせが多すぎる")
    }

    func testTheSameSeedGivesTheSameRows() {
        var first = SettingCombinations(counts: [3, 4, 2, 5], seed: 7), second = SettingCombinations(counts: [3, 4, 2, 5], seed: 7)
        XCTAssertEqual(first.pairwise(), second.pairwise())
        XCTAssertEqual(first.randomRow(), second.randomRow())
    }
}
