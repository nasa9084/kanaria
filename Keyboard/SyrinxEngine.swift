import Conversion
import Foundation
import Syrinx

/// Syrinx (https://github.com/nasa9084/syrinx), our own conversion engine.
///
/// It does not use Zenzai yet. Not thread-safe: use one serial queue.
final class SyrinxEngine: ConversionEngine {
    /// The dictionary bundled with the keyboard (.github/scripts/fetch-syrinx-dictionary.sh)
    static let dictionaryURL = Bundle.main.url(forResource: "mozc", withExtension: "syrinxdict")

    /// What was learned. Cleared and copied together with azooKey's files next to it (LearningReset, LearningTransfer)
    static let historyURL = KeyboardState.learningDirectory.appendingPathComponent("syrinxHistory.json")

    private let converter: Converter
    /// Syrinx's candidates behind the last ones given
    private var issued = IssuedCandidates<Candidate>()
    /// The text before the reading of the last request
    private var context = ""
    private var hasUnsavedLearning = false
    /// What was learned, while the converter works without it (ConversionRequest.usesLearning). nil while it uses it
    private var unusedHistory: ConversionHistory?
    /// Whether something was learned from the last commit
    private var learnedLastCommit = false
    /// Writes the file, so that the next conversion does not wait for it
    private let saveQueue = DispatchQueue(label: "syrinx.save", qos: .utility)

    /// nil when the dictionary is missing or cannot be read
    init?() {
        guard let url = Self.dictionaryURL else {
            KeyboardLog.add("Syrinx の辞書がこのビルドにない")
            return nil
        }
        do {
            let dictionary = try ConversionDictionary(contentsOf: url)
            converter = Converter(dictionary: dictionary)
            // The first conversions would wait for storage. The cache is the system's, not counted as the keyboard's memory
            DispatchQueue.global(qos: .userInitiated).async { dictionary.prefetch() }
        } catch {
            KeyboardLog.add("Syrinx の辞書を読めなかった（\(error)）")
            return nil
        }
        guard let saved = try? Data(contentsOf: Self.historyURL) else { return }
        do {
            converter.history = try JSONDecoder().decode(ConversionHistory.self, from: saved)
        } catch {
            KeyboardLog.add("Syrinx の学習を読めなかったので、最初から覚え直す（\(error)）")
        }
    }

    func candidates(for request: ConversionRequest) -> [ConversionCandidate] {
        let reading = request.reading
        context = request.leftContext
        useLearning(request.usesLearning)
        let candidates = converter.keyboardCandidates(for: reading, after: context, predicts: request.allowsPrediction)
        issued.startRequest()
        return candidates.map { candidate in
            ConversionCandidate(
                text: candidate.text, coveredCount: candidate.coveredCount(of: reading), reading: candidate.reading,
                token: issued.issue(candidate), typed: reading
            )
        }
    }

    func setUserDictionary(_ entries: [UserDictionaryEntry]) {
        converter.setUserDictionary(entries)
    }

    // MARK: - Learning

    private func useLearning(_ isOn: Bool) {
        if isOn, let history = unusedHistory {
            converter.history = history
            unusedHistory = nil
        } else if !isOn, unusedHistory == nil {
            endComposition()
            learnedLastCommit = false
            unusedHistory = converter.history
            converter.history = ConversionHistory()
        }
    }

    func commit(_ candidate: ConversionCandidate, learns: Bool) {
        learnedLastCommit = false
        // Today's date would come first for きょう from tomorrow on
        guard learns, unusedHistory == nil, let candidate = issued.original(of: candidate), candidate.kind != .date else { return }
        converter.learn(candidate.text, for: candidate.reading, after: context)
        learnedLastCommit = true
        hasUnsavedLearning = true
    }

    func commitAsTyped(_ reading: String, after leftContext: String, learns: Bool) {
        // Only puts back what learning pushed down: ・ chosen once would otherwise come before 、 for good
        learnedLastCommit = learns && unusedHistory == nil && converter.learnAsTyped(reading, after: leftContext)
        if learnedLastCommit { hasUnsavedLearning = true }
    }

    func unlearnLastCommit() {
        guard learnedLastCommit else { return }
        learnedLastCommit = false
        converter.unlearn()
        hasUnsavedLearning = true
        endComposition()
    }

    func endComposition() {
        guard hasUnsavedLearning else { return }
        hasUnsavedLearning = false
        let history = converter.history
        saveQueue.async {
            do {
                try FileManager.default.createDirectory(at: KeyboardState.learningDirectory, withIntermediateDirectories: true)
                try JSONEncoder().encode(history).write(to: Self.historyURL, options: .atomic)
            } catch {
                KeyboardLog.add("Syrinx の学習を保存できなかった（\(error)）")
            }
        }
    }

    func saveLearning() {
        endComposition()
        // The process may end right after this
        saveQueue.sync {}
    }

    func resetLearning() {
        converter.history = ConversionHistory()
        if unusedHistory != nil { unusedHistory = ConversionHistory() }
        learnedLastCommit = false
        hasUnsavedLearning = false
        saveQueue.sync { try? FileManager.default.removeItem(at: Self.historyURL) }
    }
}
