import Conversion

/// The order of the arrows among the candidates of やじるし. Engines list them all (azooKey in no order),
/// so the ones used most come first: the four directions, then ⇒ ⇔ and the rest
enum ArrowOrder {
    private static let first = ["→", "←", "↑", "↓", "⇒", "⇔", "↔", "↕", "↖", "↗", "↘", "↙"]
    private static let directions = Set(first.prefix(4))
    private static let ranks = Dictionary(uniqueKeysWithValues: first.enumerated().map { ($1, $0) })

    /// Only a run of candidates with nothing but symbols is put in order, and only one with all four directions.
    /// An arrow that learning put ahead of the run stays there
    static func arranged(_ candidates: [ConversionCandidate]) -> [ConversionCandidate] {
        guard candidates.contains(where: { base($0.text) == first[0] }) else { return candidates }
        var result: [ConversionCandidate] = []
        var run: [ConversionCandidate] = []
        func endRun() {
            if directions.isSubset(of: run.map { base($0.text) }) {
                run = run.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
            }
            result += run
            run = []
        }
        for candidate in candidates {
            if isSymbol(candidate.text) {
                run.append(candidate)
            } else {
                endRun()
                result.append(candidate)
            }
        }
        endRun()
        return result
    }

    private static func rank(_ candidate: ConversionCandidate) -> Int {
        ranks[base(candidate.text)] ?? first.count
    }

    /// Without the mark that picks the emoji or the plain form (↔️)
    private static func base(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { !(0xFE00...0xFE0F).contains($0.value) }))
    }

    private static func isSymbol(_ text: String) -> Bool {
        guard text.count == 1, let scalar = text.unicodeScalars.first else { return false }
        switch scalar.properties.generalCategory {
        case .mathSymbol, .otherSymbol: return true
        default: return false
        }
    }
}
