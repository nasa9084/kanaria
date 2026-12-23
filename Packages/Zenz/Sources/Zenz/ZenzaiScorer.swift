import Foundation
import KanariaZenz

/// Scores conversion candidates with the Zenzai model (zenz-v3), for any conversion engine without a Zenzai of its own.
///
/// The score is how likely the model finds the candidate as the conversion of the reading after the text so far:
/// the sum of the log probabilities of the candidate's tokens and of the end, given the prompt
/// "[context tag] left context [input tag] reading in katakana [output tag]" (zenz-v3's format, as azooKey writes it).
/// Higher is better. Scores are only compared between candidates for the same reading and context.
///
/// The model runs in llama.cpp behind the C interface in zenz/kanaria, a copy apart from azooKey's.
/// Not thread-safe: use one serial queue.
public final class ZenzaiScorer {
    /// How many candidates are scored per request
    public static let maxCandidates = 6
    /// How many characters before the composing text the model reads
    public static let maxLeftContextLength = 20

    private let zenz: OpaquePointer

    /// nil when the model cannot be loaded
    public init?(modelURL: URL) {
        let threads = max(1, min(8, ProcessInfo.processInfo.processorCount - 2))
        guard let zenz = kanaria_zenz_create(modelURL.path, Int32(Self.maxCandidates), Int32(threads)) else { return nil }
        self.zenz = zenz
    }

    deinit {
        kanaria_zenz_destroy(zenz)
    }

    /// The score of each candidate (in the same order; nil when it could not be computed).
    /// At most `maxCandidates` are scored (the rest are nil)
    public func scores(reading: String, leftContext: String, candidates: [String]) -> [Float?] {
        guard !candidates.isEmpty else { return [] }
        let texts = candidates.map { strdup(Self.preprocess($0)) }
        defer { texts.forEach { free($0) } }
        var scores = [Float](repeating: .nan, count: candidates.count)
        _ = kanaria_zenz_scores(
            zenz, Self.prompt(reading: reading, leftContext: leftContext), texts.map { UnsafePointer($0) }, Int32(texts.count), &scores
        )
        return scores.map { $0.isNaN ? nil : $0 }
    }

    /// The prompt for a reading (hiragana or katakana) after `leftContext` (zenz-v3, without conditions)
    public static func prompt(reading: String, leftContext: String) -> String {
        let inputTag = "\u{EE00}"
        let outputTag = "\u{EE01}"
        let contextTag = "\u{EE02}"
        let katakana = reading.applyingTransform(.hiraganaToKatakana, reverse: false) ?? reading
        let context = String(leftContext.suffix(maxLeftContextLength))
        let body = inputTag + katakana + outputTag
        return preprocess(context.isEmpty ? body : contextTag + context + body)
    }

    /// The model's tokenizer has no space or newline: a space is written as an ideographic space and a newline is dropped
    private static func preprocess(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "\u{3000}").replacingOccurrences(of: "\n", with: "")
    }
}
