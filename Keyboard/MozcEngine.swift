import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary
import KanariaMozc

/// The Mozc conversion engine (ConversionEngine), through the C interface in mozc/kanaria (KanariaMozc).
///
/// The keyboard keeps the text being typed; each request gives Mozc the whole reading (UPDATE_COMPOSITION) and takes
/// its candidates. Committing a candidate submits it in Mozc (so Mozc learns it) and clears Mozc's composition.
/// Learning and the user dictionary are saved under `profileDirectory`. Not thread-safe: use one serial queue.
final class MozcEngine: ConversionEngine {
    /// Mozc's conversion data bundled with the keyboard (nil if this build does not have it)
    static let dataURL = Bundle.main.url(forResource: "mozc", withExtension: "data")

    private let mozc: OpaquePointer

    /// nil when the data is missing or Mozc could not start
    init?(profileDirectory: URL) {
        guard let data = Self.dataURL else { return nil }
        try? FileManager.default.createDirectory(at: profileDirectory, withIntermediateDirectories: true)
        guard let mozc = kanaria_mozc_create(data.path, profileDirectory.path) else { return nil }
        self.mozc = mozc
    }

    deinit {
        kanaria_mozc_destroy(mozc)
    }

    func candidates(for composing: ComposingText, request: ConversionRequest) -> [ConversionCandidate] {
        let reading = composing.convertTarget
        guard !reading.isEmpty else { return [] }
        let raw = kanaria_mozc_candidates(mozc, reading)
        defer { kanaria_mozc_free_candidates(raw) }
        var results: [Raw] = []
        for index in 0..<Int(raw.count) {
            guard let item = raw.items?[index] else { break }
            results.append(Raw(id: item.id, value: String(cString: item.value), key: String(cString: item.key)))
        }
        return Self.arrange(results, reading: reading, prediction: request.prediction).map {
            ConversionCandidate(text: $0.value, composingCount: .surfaceCount($0.covered), source: .mozc(id: $0.id))
        }
    }

    /// A candidate as Mozc gave it
    struct Raw: Equatable {
        var id: Int32
        var value: String
        /// The part of the reading it covers (hiragana)
        var key: String
    }

    /// A candidate with how many characters of the reading it covers
    struct Arranged: Equatable {
        var id: Int32
        var value: String
        var covered: Int
    }

    /// Mozc's candidates in the form the keyboard uses:
    /// - Mozc puts the reading itself first. The keyboard commits the reading with the confirm key, so it goes after the first conversion
    /// - The key can differ from the reading by dakuten and small kana (がん for かんじ): it covers as many characters as the key has
    /// - A candidate whose key is longer than the reading is a prediction: dropped when predictions are off, otherwise it covers the whole reading
    /// - Some candidates cover the whole reading but have a shorter key (私の名前は中野です has the key わたしのなまえはなかの).
    ///   If the value ends with the rest of the reading, it covers the whole reading (otherwise the rest would be converted again)
    /// - Mozc also matches readings that differ by dakuten, handakuten or small kana (てすと also finds でず), and then lists
    ///   that other reading in kana as well (デズ, テズ). A candidate written only in kana must spell the reading as typed
    ///   (a prediction: start with it); words in kanji found this way stay
    /// - The same text keeps its first place
    static func arrange(_ candidates: [Raw], reading: String, prediction: Bool) -> [Arranged] {
        let length = reading.count
        var result: [Arranged] = []
        var seen = Set<String>()
        for candidate in candidates where !candidate.value.isEmpty {
            var covered = candidate.key.count
            let predicted = covered > length
            if predicted {
                guard prediction else { continue }
                covered = length
            } else if covered < length, candidate.value.hasSuffix(String(reading.dropFirst(covered))) {
                covered = length
            }
            if covered == 0 { continue }
            if let kana = kanaReading(of: candidate.value) {
                let typed = String(reading.prefix(covered))
                guard predicted ? kana.hasPrefix(typed) : kana == typed else { continue }
            }
            if seen.insert(candidate.value).inserted {
                result.append(Arranged(id: candidate.id, value: candidate.value, covered: covered))
            }
        }
        if result.count > 1, result[0].value == reading {
            result.swapAt(0, 1)
        }
        return result
    }

    /// The text as hiragana if it is written only in kana (hiragana, katakana, half-width katakana and ー), otherwise nil
    static func kanaReading(of text: String) -> String? {
        let reading = UserDictionary.normalizedReading(text)
        guard !reading.isEmpty, reading.unicodeScalars.allSatisfy(UserDictionary.isReadingCharacter) else { return nil }
        return reading
    }

    func commit(_ candidate: ConversionCandidate, learns: Bool) {
        guard case let .mozc(id) = candidate.source else { return }
        if learns {
            _ = kanaria_mozc_commit(mozc, id)
        } else {
            kanaria_mozc_reset(mozc)
        }
    }

    func endComposition() {
        kanaria_mozc_reset(mozc)
    }

    /// Mozc saves what it learned on its own
    func saveLearning() {}

    func resetLearning() {
        _ = kanaria_mozc_clear_history(mozc)
    }

    func setUserDictionary(_ entries: [UserDictionaryEntry]) {
        _ = kanaria_mozc_set_user_dictionary(mozc, Self.userDictionaryTSV(entries))
    }

    /// Mozc's user dictionary form: "reading<TAB>word<TAB>part of speech" per line (the reading in hiragana)
    static func userDictionaryTSV(_ entries: [UserDictionaryEntry]) -> String {
        entries
            .filter { !$0.reading.contains(where: { $0 == "\t" || $0 == "\n" }) && !$0.word.contains(where: { $0 == "\t" || $0 == "\n" }) }
            .map { "\($0.reading)\t\($0.word)\t名詞\n" }
            .joined()
    }
}
