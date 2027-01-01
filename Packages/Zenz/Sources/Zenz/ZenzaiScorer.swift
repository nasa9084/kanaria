import Foundation
import KanariaZenz

/// Scores conversion candidates with the Zenzai model (zenz-v3), for any conversion engine without a Zenzai of its own.
///
/// The score is how likely the model finds the candidate as the conversion of the reading after the text so far:
/// the sum of the log probabilities of the candidate's tokens and of the end.
/// Higher is better. Scores are only compared between candidates for the same reading and context.
///
/// The model runs in ZenzInfer behind the C interface in zenz/kanaria (azooKey runs its Zenzai in llama.cpp).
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

    /// The score of each candidate (in the same order; nil when it could not be computed) as the conversion of `reading`
    /// (hiragana or katakana) after `leftContext`. At most `maxCandidates` are scored (the rest are nil)
    public func scores(reading: String, leftContext: String, candidates: [String]) -> [Float?] {
        guard !candidates.isEmpty else { return [] }
        let texts = candidates.map { strdup($0) }
        defer { texts.forEach { free($0) } }
        var scores = [Float](repeating: .nan, count: candidates.count)
        _ = kanaria_zenz_scores(
            zenz, reading, String(leftContext.suffix(Self.maxLeftContextLength)), texts.map { UnsafePointer($0) },
            Int32(texts.count), &scores
        )
        return scores.map { $0.isNaN ? nil : $0 }
    }
}
