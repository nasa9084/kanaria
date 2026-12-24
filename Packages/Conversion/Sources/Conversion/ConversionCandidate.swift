/// A conversion candidate, independent of the engine
public struct ConversionCandidate: Equatable, Sendable {
    /// The text to enter
    public let text: String
    /// How many characters of the request's reading it covers, from the start (the rest is converted next). Never more than there are
    public let coveredCount: Int
    public let kind: Kind
    /// The reading the engine gave it (hiragana or katakana), which can go beyond what was typed or differ from it.
    /// nil if there is none
    public let reading: String?
    /// What the engine finds its own candidate by when this one is committed. nil: the keyboard added it, not the engine
    public let token: CandidateToken?

    public enum Kind: Sendable {
        /// Reads exactly as what was typed
        case conversion
        /// Its reading goes on beyond what was typed
        case prediction
        /// Its reading differs from what was typed (forgotten dakuten and the like)
        case correction
        /// What was typed, as it is
        case reading
        /// Added by the keyboard, not by an engine
        case added
    }

    public init(text: String, coveredCount: Int, kind: Kind, reading: String? = nil, token: CandidateToken? = nil) {
        self.text = text
        self.coveredCount = coveredCount
        self.kind = kind
        self.reading = reading
        self.token = token
    }

    /// An engine's candidate for what was typed (`typed`). Its kind comes from comparing its reading with that.
    /// coveredCount is kept within the text typed
    public init(text: String, coveredCount: Int, reading: String, token: CandidateToken, typed: String) {
        let length = typed.count
        let covered = min(max(0, coveredCount), length)
        self.init(
            text: text, coveredCount: covered,
            kind: Kind(text: text, reading: reading, covered: covered == length ? typed : String(typed.prefix(covered)), isWhole: covered == length),
            reading: reading, token: token
        )
    }
}

extension ConversionCandidate.Kind {
    /// covered: the part of what was typed that the candidate covers. isWhole: that is all of it
    init(text: String, reading: String, covered: String, isWhole: Bool) {
        if text == covered {
            self = .reading
            return
        }
        let hiragana = KanaReading.normalized(reading)
        if hiragana == covered {
            self = .conversion
        } else {
            self = isWhole && hiragana.hasPrefix(covered) ? .prediction : .correction
        }
    }
}

/// Names a candidate of one request to one engine
public struct CandidateToken: Hashable, Sendable {
    fileprivate let request: Int
    fileprivate let index: Int
}

/// The engine's own form of the candidates it gave for its last request, found by token when one is committed.
/// A token of an earlier request finds nothing
public struct IssuedCandidates<Original> {
    private var request = 0
    private var originals: [Original] = []

    public init() {}

    /// A new request: the candidates of the one before are forgotten
    public mutating func startRequest() {
        request += 1
        originals.removeAll(keepingCapacity: true)
    }

    public mutating func issue(_ original: Original) -> CandidateToken {
        originals.append(original)
        return CandidateToken(request: request, index: originals.count - 1)
    }

    public func original(of candidate: ConversionCandidate) -> Original? {
        guard let token = candidate.token, token.request == request, originals.indices.contains(token.index) else { return nil }
        return originals[token.index]
    }
}
