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
        let candidates = converter.candidates(for: reading, after: context, predicts: request.allowsPrediction, corrects: true, now: Self.now)
        issued.startRequest()
        return candidates.map { candidate in
            // Syrinx counts UTF-16 units, the keyboard characters
            let covered = String(decoding: reading.utf16.prefix(candidate.readingLength), as: UTF16.self)
            return ConversionCandidate(
                text: candidate.text, coveredCount: covered.count, reading: candidate.reading, token: issued.issue(candidate), typed: reading
            )
        }
    }

    /// For the dates of words like きょう
    private static var now: CalendarTime {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute], from: Date())
        return CalendarTime(year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1, hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }

    func setUserDictionary(_ entries: [UserDictionaryEntry]) {
        converter.userWords = entries.map {
            UserWord(reading: KanaReading.normalized($0.reading), text: $0.word, kind: Self.kind($0.partOfSpeech))
        }
    }

    private static func kind(_ partOfSpeech: PartOfSpeech) -> UserWord.Kind {
        switch partOfSpeech {
        case .noun: .noun
        case .personName: .personName
        case .placeName: .placeName
        case .godanVerb: .godanVerb
        case .ichidanVerb: .ichidanVerb
        case .adjective: .adjective
        case .shortcut: .shortcut
        case .suppressed: .suppressed
        }
    }

    // MARK: - Learning

    func commit(_ candidate: ConversionCandidate, learns: Bool) {
        // Today's date would come first for きょう from tomorrow on
        guard learns, let candidate = issued.original(of: candidate), candidate.kind != .date else { return }
        converter.learn(candidate.text, for: candidate.reading, after: context)
        hasUnsavedLearning = true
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
        hasUnsavedLearning = false
        saveQueue.sync { try? FileManager.default.removeItem(at: Self.historyURL) }
    }
}
