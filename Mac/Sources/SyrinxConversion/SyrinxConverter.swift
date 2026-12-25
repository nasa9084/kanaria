import Composition
import Conversion
import Foundation
import Syrinx

/// Syrinx as the input method uses it. Not thread-safe: use it on the main thread, as a conversion takes well under a millisecond
public final class SyrinxConverter: PhraseConverter {
    private let converter: Converter
    private let historyURL: URL?
    private var hasUnsavedLearning = false
    private let saveQueue = DispatchQueue(label: "syrinx.save", qos: .utility)

    /// - Parameter historyURL: where to keep what was learned. nil keeps it only in memory
    public init(dictionaryURL: URL, historyURL: URL? = nil) throws {
        let dictionary = try ConversionDictionary(contentsOf: dictionaryURL)
        converter = Converter(dictionary: dictionary)
        self.historyURL = historyURL
        DispatchQueue.global(qos: .userInitiated).async { dictionary.prefetch() }
        // An unreadable file is as good as none: learn anew
        if let historyURL, let saved = try? Data(contentsOf: historyURL),
            let history = try? JSONDecoder().decode(ConversionHistory.self, from: saved)
        {
            converter.history = history
        }
    }

    public func phrases(for reading: String, after context: String) -> [ConvertedPhrase] {
        converter.phrases(for: reading, after: context).map { ConvertedPhrase(text: $0.text, reading: $0.reading) }
    }

    public func candidates(for reading: String, after context: String) -> [String] {
        converter.candidates(for: reading, after: context, limit: 30)
            .filter { $0.readingLength == reading.utf16.count }.map(\.text)
    }

    public func suggestions(for reading: String, after context: String) -> [ConvertedPhrase] {
        converter.candidates(for: reading, after: context, predicts: true)
            .filter { $0.kind == .prediction }.prefix(5)
            .map { ConvertedPhrase(text: $0.text, reading: $0.reading) }
    }

    // MARK: - Words and learning

    public func setUserDictionary(_ entries: [UserDictionaryEntry]) {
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

    public func learn(_ phrase: ConvertedPhrase, after context: String) {
        converter.learn(phrase.text, for: phrase.reading, after: context)
        hasUnsavedLearning = true
    }

    /// Write what was learned, if anything is new. Does not wait for the file
    public func saveLearning() {
        guard hasUnsavedLearning, let historyURL else { return }
        hasUnsavedLearning = false
        let history = converter.history
        saveQueue.async {
            // Only the user may read it: it has what they typed
            try? FileManager.default.createDirectory(
                at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard let data = try? JSONEncoder().encode(history) else { return }
            try? data.write(to: historyURL, options: .atomic)
        }
    }

    /// Wait until what was learned is in the file (before the process ends)
    public func finishSaving() {
        saveLearning()
        saveQueue.sync {}
    }

    public func resetLearning() {
        converter.history = ConversionHistory()
        hasUnsavedLearning = false
        guard let historyURL else { return }
        saveQueue.sync { try? FileManager.default.removeItem(at: historyURL) }
    }
}
