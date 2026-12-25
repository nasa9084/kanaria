import Conversion
import Foundation
import Syrinx

/// What Syrinx gives for a reading, with or without the registered words, the learning and the text before it, and which
/// of the three each candidate comes from. Never learns anything.
actor SyrinxLookup {
    /// What can be left out to see what it does
    enum Factor: CaseIterable, Sendable {
        case userDictionary, learning, context
    }

    struct Query: Hashable, Sendable {
        var reading = ""
        /// The text before the reading
        var context = ""
        var usesUserDictionary = true
        var usesLearning = true

        /// The same without a factor, nil if it is not in use
        fileprivate func without(_ factor: Factor) -> Query? {
            var query = self
            switch factor {
            case .userDictionary: query.usesUserDictionary = false
            case .learning: query.usesLearning = false
            case .context: query.context = ""
            }
            return query == self ? nil : query
        }
    }

    enum Kind: Sendable {
        case conversion, reading, prediction, correction, symbol, number, date
    }

    struct Row: Equatable, Sendable, Identifiable {
        /// From 1
        var rank: Int
        var text: String
        /// Longer than what was typed for a prediction, and different from it for a correction
        var reading: String
        /// How many characters of the reading it stands for
        var covered: Int
        var kind: Kind
        /// What brought it here
        var effects: [Effect] = []

        var id: Int { rank }
    }

    /// Without the factor the candidate is not there, or behind some of those it is ahead of now
    struct Effect: Equatable, Sendable {
        var factor: Factor
        var rankWithout: Int?
    }

    /// A candidate that is there only without the factor
    struct Hidden: Hashable, Sendable {
        var text: String
        var factor: Factor
        var rankWithout: Int
    }

    struct Result: Equatable, Sendable {
        var rows: [Row] = []
        var hidden: [Hidden] = []
        /// The learning could not be read, and was left out
        var learningIsBroken = false
    }

    private struct Setup: Hashable {
        var usesUserDictionary: Bool
        var usesLearning: Bool
    }

    private let dictionary: ConversionDictionary
    private let learning: SyrinxLearningCopy?
    private var history = ConversionHistory()
    private var historyDate: Date?
    private var learningIsBroken = false
    private var words: [UserDictionaryEntry] = []
    /// Setting the words and the learning takes longer than converting, so one for each way they are set
    private var converters: [Setup: Converter] = [:]

    init(dictionary url: URL, learning: SyrinxLearningCopy?) throws {
        dictionary = try ConversionDictionary(contentsOf: url)
        self.learning = learning
    }

    /// The keyboard's dictionary: inside the keyboard, inside the app (in the test app, in the app itself)
    static var bundledDictionary: URL? {
        let name = "mozc.syrinxdict"
        let plugIns = Bundle.main.builtInPlugInsURL.flatMap {
            try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)
        }
        return ([Bundle.main.bundleURL] + (plugIns ?? [])).map { $0.appendingPathComponent(name) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    func look(up query: Query, words: [UserDictionaryEntry]) -> Result {
        guard !query.reading.isEmpty else { return Result() }
        if words != self.words {
            self.words = words
            converters = [:]
        }
        reloadLearning()
        var result = Result(rows: rows(for: query), learningIsBroken: learningIsBroken)
        for factor in Factor.allCases {
            guard let other = query.without(factor) else { continue }
            Self.compare(&result, with: rows(for: other), without: factor)
        }
        return result
    }

    /// Notes what a factor changed. Being pushed down or up by another candidate is not worth a note, so a rank counts
    /// only if the candidate passed one that is there both with and without the factor
    static func compare(_ result: inout Result, with others: [Row], without factor: Factor) {
        struct Key: Hashable {
            var text: String
            var covered: Int
        }
        func ranks(_ rows: [Row]) -> [Key: Int] {
            Dictionary(rows.map { (Key(text: $0.text, covered: $0.covered), $0.rank) }, uniquingKeysWith: min)
        }
        let now = ranks(result.rows)
        let without = ranks(others)
        let inBoth = now.compactMap { key, rank in without[key].map { (now: rank, without: $0) } }
        for index in result.rows.indices {
            let row = result.rows[index]
            let rank = without[Key(text: row.text, covered: row.covered)]
            let passed = rank.map { rank in inBoth.contains { $0.now > row.rank && $0.without < rank } } ?? true
            if passed { result.rows[index].effects.append(Effect(factor: factor, rankWithout: rank)) }
        }
        result.hidden += others.filter { now[Key(text: $0.text, covered: $0.covered)] == nil }
            .map { Hidden(text: $0.text, factor: factor, rankWithout: $0.rank) }
    }

    private func rows(for query: Query) -> [Row] {
        let setup = Setup(usesUserDictionary: query.usesUserDictionary, usesLearning: query.usesLearning)
        let converter = converters[setup] ?? makeConverter(setup)
        return converter.keyboardCandidates(for: query.reading, after: query.context, predicts: true).enumerated().map { index, candidate in
            Row(
                rank: index + 1, text: candidate.text, reading: candidate.reading, covered: candidate.coveredCount(of: query.reading),
                kind: Kind(candidate.kind))
        }
    }

    private func makeConverter(_ setup: Setup) -> Converter {
        let converter = Converter(dictionary: dictionary)
        if setup.usesUserDictionary { converter.setUserDictionary(words) }
        if setup.usesLearning { converter.history = history }
        converters[setup] = converter
        return converter
    }

    private func reloadLearning() {
        let date = learning?.date
        guard date != historyDate else { return }
        historyDate = date
        converters = [:]
        history = ConversionHistory()
        learningIsBroken = false
        guard date != nil, let learning else { return }
        do {
            history = try JSONDecoder().decode(ConversionHistory.self, from: Data(contentsOf: learning.file))
        } catch {
            learningIsBroken = true
        }
    }
}

private extension SyrinxLookup.Kind {
    init(_ kind: Candidate.Kind) {
        self = switch kind {
        case .conversion: .conversion
        case .reading: .reading
        case .prediction: .prediction
        case .correction: .correction
        case .symbol: .symbol
        case .number: .number
        case .date: .date
        }
    }
}
