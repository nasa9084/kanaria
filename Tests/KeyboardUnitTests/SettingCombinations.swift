/// Combinations of choices in which every two choices appear together at least once.
/// Most faults of combined settings need only two of them, and trying every combination is not possible
struct SettingCombinations {
    /// The number of choices of each factor
    let counts: [Int]
    private var random: SeededRandom

    init(counts: [Int], seed: UInt64) {
        self.counts = counts
        random = SeededRandom(state: seed)
    }

    /// Each row has the index of the choice of each factor
    mutating func pairwise() -> [[Int]] {
        let offsets = counts.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1) }
        let total = offsets[counts.count]
        // Whether two choices were together, by their numbers (offset of the factor + index of the choice)
        var isCovered = [Bool](repeating: false, count: total * total)
        var left: [(Int, Int, Int, Int)] = []
        for first in counts.indices {
            for second in counts.indices where second > first {
                for a in 0..<counts[first] {
                    for b in 0..<counts[second] { left.append((first, a, second, b)) }
                }
            }
        }
        var rows: [[Int]] = []
        left.shuffle(using: &random)
        for (first, a, second, b) in left where !isCovered[(offsets[first] + a) * total + offsets[second] + b] {
            var row: [Int?] = Array(repeating: nil, count: counts.count)
            row[first] = a
            row[second] = b
            // The other factors: the choice that adds the most new pairs with those decided so far
            for factor in counts.indices.shuffled(using: &random) where row[factor] == nil {
                var best = (choice: 0, new: -1)
                for choice in (0..<counts[factor]).shuffled(using: &random) {
                    let number = offsets[factor] + choice
                    var new = 0
                    for (other, decided) in row.enumerated() {
                        if let decided, !isCovered[number * total + offsets[other] + decided] { new += 1 }
                    }
                    if new > best.new { best = (choice, new) }
                }
                row[factor] = best.choice
            }
            let numbers = row.enumerated().map { offsets[$0.offset] + ($0.element ?? 0) }
            for first in numbers {
                for second in numbers { isCovered[first * total + second] = true }
            }
            rows.append(row.map { $0 ?? 0 })
        }
        return rows
    }

    mutating func randomRow() -> [Int] {
        counts.map { Int.random(in: 0..<$0, using: &random) }
    }
}

/// SplitMix64: the same seed gives the same numbers on every machine
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
