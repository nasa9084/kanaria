import Conversion
import Foundation
import KanariaMozc
import Zenz

/// The Mozc conversion engine (ConversionEngine), through the C interface in mozc/kanaria (KanariaMozc).
///
/// The keyboard keeps the text being typed; each request gives Mozc the whole reading (UPDATE_COMPOSITION) and takes
/// its candidates. Committing a candidate submits it in Mozc (so Mozc learns it) and clears Mozc's composition.
/// Learning and the user dictionary are saved under `profileDirectory`. With Zenzai on, the model puts Mozc's best
/// conversions of the whole reading in order (ZenzaiScorer). Not thread-safe: use one serial queue.
final class MozcEngine: ConversionEngine {
    /// Mozc's conversion data bundled with the keyboard (nil if this build does not have it)
    static let dataURL = Bundle.main.url(forResource: "mozc", withExtension: "data")

    private let mozc: OpaquePointer
    /// Mozc's ids of the last candidates given (Mozc forgets those of earlier requests)
    private var issued = IssuedCandidates<Int32>()

    /// Whether the reading goes through Mozc's multi-tap toggle table ("、、" → "。", "ああ" → "い"; EngineOption.mozcToggleTable).
    /// Off: the reading is converted as typed
    var usesToggleTable: Bool {
        didSet {
            if usesToggleTable != oldValue {
                kanaria_mozc_set_toggle_table(mozc, usesToggleTable)
            }
        }
    }

    /// Whether what was learned is used for the candidates (ConversionRequest.usesLearning)
    private var usesHistory = true {
        didSet {
            if usesHistory != oldValue {
                kanaria_mozc_set_uses_history(mozc, usesHistory)
            }
        }
    }

    /// nil when the data is missing or Mozc could not start
    init?(profileDirectory: URL, usesToggleTable: Bool = false) {
        guard let data = Self.dataURL else { return nil }
        try? FileManager.default.createDirectory(at: profileDirectory, withIntermediateDirectories: true)
        guard let mozc = kanaria_mozc_create(data.path, profileDirectory.path) else { return nil }
        self.mozc = mozc
        self.usesToggleTable = usesToggleTable
        if usesToggleTable {
            kanaria_mozc_set_toggle_table(mozc, true)
        }
    }

    deinit {
        kanaria_mozc_destroy(mozc)
    }

    func candidates(for request: ConversionRequest) -> [ConversionCandidate] {
        let reading = request.reading
        issued.startRequest()
        guard !reading.isEmpty else { return [] }
        usesHistory = request.usesLearning
        let results = rawCandidates(reading)
        var arranged = Self.arrange(results, reading: reading, prediction: request.allowsPrediction)
        if let scorer = zenzaiScorer(model: request.zenzaiModel) {
            arranged = reorderWithZenzai(arranged, raw: results, reading: reading, leftContext: request.leftContext, scorer: scorer)
        }
        let keys = Dictionary(results.map { ($0.id, $0.key) }, uniquingKeysWith: { first, _ in first })
        return arranged.map {
            // The key without the particle or inflection it leaves out (see arrange), completed from what was typed
            let key = keys[$0.id] ?? ""
            return ConversionCandidate(
                text: $0.value, coveredCount: $0.covered, reading: key + reading.prefix($0.covered).dropFirst(key.count),
                token: issued.issue($0.id), typed: reading
            )
        }
    }

    /// Mozc's candidates for the whole reading, as Mozc gives them
    func rawCandidates(_ reading: String) -> [Raw] {
        let punctuation = Self.fullWidthPunctuation(in: reading)
        let raw = kanaria_mozc_candidates(mozc, punctuation?.reading ?? reading)
        defer { kanaria_mozc_free_candidates(raw) }
        var results: [Raw] = []
        for index in 0..<Int(raw.count) {
            guard let item = raw.items?[index] else { break }
            let (value, key) = (String(cString: item.value), String(cString: item.key))
            results.append(Raw(
                id: item.id, value: punctuation?.restore(value) ?? value, key: punctuation?.restore(key) ?? key,
                attributes: item.attributes
            ))
        }
        return results
    }

    /// "," and "." typed with kana, chosen as the punctuation (FlickSymbols.punctuationPairs). Mozc converts "," into 。
    /// (今日は。 for きょうは,) but keeps ， and ．, so it gets those, and its answers are put back to what was typed.
    /// nil when there is nothing to replace. Those after digits and letters (3.5) are left as they are
    static func fullWidthPunctuation(in reading: String) -> (reading: String, restore: (String) -> String)? {
        guard reading.unicodeScalars.contains(where: KanaReading.isReadingCharacter) else { return nil }
        let fullWidth: [Character: Character] = [",": "，", ".": "．"]
        var replaced: [Character: Character] = [:]
        var result = ""
        var previous: Character?
        for character in reading {
            if let full = fullWidth[character], !reading.contains(full), previous?.isASCII != true {
                replaced[full] = character
                result.append(full)
            } else {
                result.append(character)
            }
            previous = character
        }
        guard !replaced.isEmpty else { return nil }
        return (result, { text in String(text.map { replaced[$0] ?? $0 }) })
    }

    func apply(_ settings: EngineSettings) {
        usesToggleTable = settings[.mozcToggleTable]
    }

    // MARK: - Zenzai

    /// The Zenzai model, loaded on the first request with Zenzai on and released when a request comes with it off
    private var scorer: ZenzaiScorer?
    private var scorerModel: URL?
    /// The model could not be loaded (not tried again until the engine is made again)
    private var scorerFailed = false

    private func zenzaiScorer(model: URL?) -> ZenzaiScorer? {
        guard let model else {
            if scorer != nil {
                scorer = nil
                KeyboardLog.add(.conversion, "Zenzai のモデルを外した")
            }
            return nil
        }
        if model != scorerModel {
            // Another model was chosen: let go of the current one first, there is no memory for two
            scorer = nil
            scorerFailed = false
            scorerModel = model
        }
        if scorer == nil, !scorerFailed {
            let start = Date()
            scorer = ZenzaiScorer(modelURL: model)
            scorerFailed = scorer == nil
            KeyboardLog.add(.conversion, scorerFailed
                ? "Zenzai のモデルを読み込めなかった"
                : "Zenzai で Mozc の候補を並べ替え始める（\(model.deletingPathExtension().lastPathComponent)、読み込み \(Int(Date().timeIntervalSince(start) * 1000))ms）")
        }
        return scorer
    }

    private func reorderWithZenzai(_ arranged: [Arranged], raw: [Raw], reading: String, leftContext: String, scorer: ZenzaiScorer) -> [Arranged] {
        let targets = Self.zenzaiTargets(arranged, raw: raw, reading: reading)
        guard targets.count > 1 else { return arranged }
        let scores = scorer.scores(reading: reading, leftContext: leftContext, candidates: targets.map { arranged[$0].value })
        return Self.reorder(arranged, at: targets, scores: scores)
    }

    /// Which candidates Zenzai puts in order (their indices): Mozc's conversions of the whole reading as typed, among the
    /// first `zenzaiRange` candidates, at most ZenzaiScorer.maxCandidates. Left in place: conversions of only a part of the
    /// reading, predictions (the model reads only the typed reading), typing corrections (a different reading) and the reading itself
    static func zenzaiTargets(_ arranged: [Arranged], raw: [Raw], reading: String) -> [Int] {
        let length = reading.count
        let excluded = Set(raw.filter { $0.key.count > length || $0.isTypingCorrection }.map(\.id))
        let indices = arranged.indices.prefix(zenzaiRange).filter {
            arranged[$0].covered == length && arranged[$0].value != reading && !excluded.contains(arranged[$0].id)
        }
        return Array(indices.prefix(ZenzaiScorer.maxCandidates))
    }

    /// How far down Mozc's list Zenzai looks (it only reorders Mozc's best guesses)
    static let zenzaiRange = 10

    /// Puts the candidates at `indices` in order of their scores (higher first), in the same places; the others stay.
    /// Unchanged when a score is missing. Equal scores keep Mozc's order
    static func reorder(_ arranged: [Arranged], at indices: [Int], scores: [Float?]) -> [Arranged] {
        guard indices.count == scores.count, indices.count > 1 else { return arranged }
        let values = scores.compactMap { $0 }
        guard values.count == scores.count else { return arranged }
        let ordered = indices.indices.sorted { values[$0] > values[$1] || (values[$0] == values[$1] && $0 < $1) }
        var result = arranged
        for (slot, source) in zip(indices, ordered) {
            result[slot] = arranged[indices[source]]
        }
        return result
    }

    /// A candidate as Mozc gave it
    struct Raw: Equatable {
        var id: Int32
        var value: String
        /// The part of the reading it covers (hiragana)
        var key: String
        /// Mozc's CandidateAttribute values as bits (kanaria_mozc.h)
        var attributes: UInt32 = 0

        /// Found by Mozc's typing correction (a reading with other dakuten, handakuten or small kana: です for てす)
        var isTypingCorrection: Bool { attributes & (1 << 4) != 0 }
    }

    /// A candidate with how many characters of the reading it covers
    struct Arranged: Equatable {
        var id: Int32
        var value: String
        var covered: Int
    }

    /// Mozc's candidates in the form the keyboard uses:
    /// - Mozc puts the reading itself first. The keyboard commits the reading with the confirm key, so it goes last
    /// - The key can differ from the reading by dakuten and small kana (がん for かんじ): it covers as many characters as the key has
    /// - A candidate whose key is longer than the reading is a prediction: dropped when predictions are off, otherwise it covers the whole reading
    /// - Some candidates cover the whole reading but have a shorter key (私の名前は中野です has the key わたしのなまえはなかの).
    ///   If the value ends with the rest of the reading, it covers the whole reading (otherwise the rest would be converted again)
    /// - The same goes for a candidate of a part of the reading: 今日は has the key きょう, and covers きょうは (endingCount)
    /// - Typing correction also lists the corrected reading in kana, even when it is no word (てすと gives デズ and テズ
    ///   for でず and てず). A corrected candidate written only in kana stays only if the corrected reading itself (in
    ///   hiragana) is also a corrected candidate (です and デス for てす stay). Corrected words in kanji (出津) stay
    /// - The same text keeps its first place
    static func arrange(_ candidates: [Raw], reading: String, prediction: Bool) -> [Arranged] {
        let length = reading.count
        var result: [Arranged] = []
        var seen = Set<String>()
        let correctedWords = Set(candidates.filter { $0.isTypingCorrection && $0.value == $0.key }.map(\.key))
        for candidate in candidates where !candidate.value.isEmpty {
            if candidate.isTypingCorrection, !correctedWords.contains(candidate.key), isKana(candidate.value) {
                continue
            }
            var covered = candidate.key.count
            if covered > length {
                guard prediction else { continue }
                covered = length
            } else if covered < length, candidate.value.hasSuffix(String(reading.dropFirst(covered))) {
                covered = length
            } else if covered < length {
                covered += endingCount(of: candidate, rest: reading.dropFirst(covered))
            }
            if covered == 0 { continue }
            if seen.insert(candidate.value).inserted {
                result.append(Arranged(id: candidate.id, value: candidate.value, covered: covered))
            }
        }
        // The reading itself goes last: the confirm key already commits it as typed, so near the front it only takes a place.
        // Mozc lists the reading first (id 0) and its best conversion right after it (id 1: 感じ for かんじ, テスト for てすと).
        // When the best conversion is the reading itself (どれくらい, どれくらい？), Mozc leaves it out as a duplicate and there
        // is no candidate right after the reading: then the reading stays first (not ドレクライ？ or どれくらい? first)
        if let index = result.firstIndex(where: { $0.value == reading && $0.covered == length }),
           Self.hasConversionAfterReading(candidates, readingID: result[index].id) {
            result.append(result.remove(at: index))
        }
        return result
    }

    /// How many characters of the rest of the reading (after the key) the candidate's value also has at its end.
    /// Mozc leaves particles and inflections out of the key: は of 今日は (きょう), ました of 食べました (たべ).
    /// 0 when the key already accounts for the hiragana the value ends with (書く, かく)
    private static func endingCount(of candidate: Raw, rest: Substring) -> Int {
        let ending = String(candidate.value.reversed().prefix { ("ぁ"..."ゖ").contains($0) || $0 == "ー" }.reversed())
        guard !ending.isEmpty else { return 0 }
        return (0...min(ending.count, rest.count)).first { (candidate.key + rest.prefix($0)).hasSuffix(ending) } ?? 0
    }

    /// Whether Mozc gives its best conversion right after the reading itself (it does not when that conversion is the reading)
    static func hasConversionAfterReading(_ candidates: [Raw], readingID: Int32) -> Bool {
        candidates.contains { $0.id == readingID + 1 }
    }

    /// Written only in kana (hiragana, katakana, half-width katakana and ー)
    static func isKana(_ text: String) -> Bool {
        KanaReading.normalized(text).unicodeScalars.allSatisfy(KanaReading.isReadingCharacter)
    }

    func commit(_ candidate: ConversionCandidate, learns: Bool) {
        // A candidate the keyboard added (half-width katakana) is not Mozc's: just clear Mozc's composition
        guard learns, let id = issued.original(of: candidate) else {
            kanaria_mozc_reset(mozc)
            return
        }
        _ = kanaria_mozc_commit(mozc, id)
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
            .map { "\($0.reading)\t\($0.word)\t\(partOfSpeechName($0))\n" }
            .joined()
    }

    /// Mozc's name of the part of speech (user_pos.def). Mozc inflects verbs and adjectives itself
    static func partOfSpeechName(_ entry: UserDictionaryEntry) -> String {
        // する can follow it, unlike 名詞 (デプロイする), and a short reading does not get in the way inside a sentence
        let noun = "品詞なし"
        guard entry.partOfSpeech == .suppressed || entry.partOfSpeech.accepts(word: entry.word, reading: entry.reading) else { return noun }
        switch entry.partOfSpeech {
        case .noun: return noun
        case .personName: return "人名"
        case .placeName: return "地名"
        case .ichidanVerb: return "動詞一段"
        case .adjective: return "形容詞"
        case .shortcut: return "短縮よみ"
        // Mozc leaves it out of the conversion, the predictions and what it learned, and uses another word instead
        case .suppressed: return "抑制単語"
        case .godanVerb:
            let rows: [Character: String] = [
                "う": "ワ", "く": "カ", "ぐ": "ガ", "す": "サ", "つ": "タ", "ぬ": "ナ", "ぶ": "バ", "む": "マ", "る": "ラ",
            ]
            return entry.reading.last.flatMap { rows[$0] }.map { "動詞\($0)行五段" } ?? noun
        }
    }
}
