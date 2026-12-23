import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary
import Syrinx

/// Syrinx (https://github.com/nasa9084/syrinx), our own conversion engine, only in Kanaria Dev while it grows.
///
/// It has no predictions and no learning yet, and does not use Zenzai. Not thread-safe: use one serial queue.
final class SyrinxEngine: ConversionEngine {
    /// The dictionary bundled with the keyboard (.github/scripts/fetch-syrinx-dictionary.sh)
    static let dictionaryURL = Bundle.main.url(forResource: "mozc", withExtension: "syrinxdict")

    private let converter: Converter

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
    }

    func candidates(for composing: ComposingText, request: ConversionRequest) -> [ConversionCandidate] {
        let reading = composing.convertTarget
        return converter.candidates(for: reading).map { candidate in
            // Syrinx counts UTF-16 units, the keyboard characters
            let covered = String(decoding: reading.utf16.prefix(candidate.readingLength), as: UTF16.self)
            return ConversionCandidate(
                text: candidate.text, composingCount: .surfaceCount(covered.count), source: .syrinx, reading: covered
            )
        }
    }

    func setUserDictionary(_ entries: [UserDictionaryEntry]) {
        converter.userWords = entries.map {
            UserWord(reading: UserDictionary.normalizedReading($0.reading), text: $0.word, kind: Self.kind($0.partOfSpeech))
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
        }
    }

    // Nothing is learned yet
    func commit(_ candidate: ConversionCandidate, learns: Bool) {}
    func endComposition() {}
    func saveLearning() {}
    func resetLearning() {}
}
