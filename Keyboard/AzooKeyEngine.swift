import Conversion
import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary

/// The azooKey conversion engine (ConversionEngine): two AzooKeyKanaKanjiConverter instances side by side.
///
/// On iOS the converter corrects typos by default: for direct (flick) input it also reads "た" as "だ", "か" as "が",
/// "つ" as "っ" and so on, with a small penalty. That helps when a dakuten was forgotten ("ありかとう" → ありがとう),
/// but a frequent corrected reading often beats what was actually typed ("じかんたったから" → 時間だったから first,
/// 時間だったがら second), and the corrected variants fill the search beam so that good conversions of the typed
/// reading (時間経ったから) are not returned at all.
///
/// So a second converter with typo correction off converts the typed reading as is, and its best few candidates are
/// placed right after the first candidate of the correcting converter. Both converters share one instance of the
/// dictionary files on disk but keep separate lattices, so each one's incremental cache stays consistent.
/// Not thread-safe: use it from one serial queue only (KeyboardState's converter queue).
final class AzooKeyEngine: ConversionEngine {
    /// How many candidates of the typed reading go right after the first candidate
    static let exactCandidateCount = 3

    /// How many characters before the composing text Zenzai reads
    static let maxLeftContextLength = 20

    private let correcting: KanaKanjiConverter
    /// Created on the first request, so the dictionary is not loaded twice before anything is typed
    private var exactStorage: KanaKanjiConverter?
    private var userDictionary: AzooKeyUserDictionary?
    private var suppressedWords = SuppressedWords()
    /// What stands in for a suppressed word, by reading (katakana). Kept during a composition
    private var replacements: [String: Candidate?] = [:]
    /// azooKey's candidates behind the last ones given
    private var issued = IssuedCandidates<Candidate>()
    private var zenzaiLogged = false
    /// The last model used, which `exactStorage` keeps loaded
    private var zenzaiModel: URL?
    /// For the Zenzai log: requests since the composition started, whether a part was committed just before,
    /// and how many first candidates were set aside as predictions since the last line about a real mismatch
    private var requestsInComposition = 0
    private var afterPartialCommit = false
    private var skippedPredictions = 0
    /// How much of the left context Zenzai reads in the current request
    private var leftContextCount = 0

    /// The options shared by every request (learning is saved in `learningDirectory`)
    private let baseOptions: ConvertRequestOptions

    init(learningDirectory: URL) {
        try? FileManager.default.createDirectory(at: learningDirectory, withIntermediateDirectories: true)
        baseOptions = ConvertRequestOptions(
            N_best: 10,
            requireJapanesePrediction: true,
            requireEnglishPrediction: false,
            keyboardLanguage: .ja_JP,
            learningType: .inputAndOutput,
            memoryDirectoryURL: learningDirectory,
            sharedContainerURL: learningDirectory,
            textReplacer: .withDefaultEmojiDictionary(),
            specialCandidateProviders: KanaKanjiConverter.defaultSpecialCandidateProviders,
            zenzaiMode: .off,
            metadata: .init(versionString: "Kanaria Keyboard")
        )
        correcting = KanaKanjiConverter.withDefaultDictionary()
    }

    private var exact: KanaKanjiConverter {
        if let exactStorage {
            return exactStorage
        }
        let start = Date()
        let converter = KanaKanjiConverter.withDefaultDictionary()
        if let userDictionary {
            converter.importDynamicUserDictionary(userDictionary.elements)
        }
        KeyboardLog.add("変換エンジン（打ったとおりの読み用）の準備完了（\(Int(Date().timeIntervalSince(start) * 1000))ms）")
        exactStorage = converter
        return converter
    }

    func candidates(for request: ConversionRequest) -> [ConversionCandidate] {
        leftContextCount = min(request.leftContext.count, Self.maxLeftContextLength)
        issued.startRequest()
        return requestCandidates(Self.composingText(request.reading), options: options(for: request)).map {
            ConversionCandidate(
                text: $0.text, coveredCount: Self.coveredCount($0.composingCount), reading: Self.reading(of: $0),
                token: issued.issue($0), typed: request.reading
            )
        }
    }

    /// The reading in the form azooKey takes. Each kana is one input
    private static func composingText(_ reading: String) -> ComposingText {
        var composing = ComposingText()
        composing.insertAtCursorPosition(reading, inputStyle: .direct)
        return composing
    }

    /// How many characters of the reading a candidate covers. azooKey counts inputs or characters, which are the same here
    static func coveredCount(_ count: ComposingCount) -> Int {
        switch count {
        case let .inputCount(count), let .surfaceCount(count): count
        case let .composite(left, right): coveredCount(left) + coveredCount(right)
        }
    }

    private func requestCandidates(_ composing: ComposingText, options: ConvertRequestOptions) -> [Candidate] {
        let typed = composing.convertTarget
        var result = Self.withoutUnwantedSymbols(candidates(composing, options: options), typed: typed)
        if let userDictionary {
            result = AzooKeyUserDictionary.withoutUnfinishedPredictions(result, typed: typed)
            result = userDictionary.addingShortcuts(to: result, typed: typed)
        }
        return withoutSuppressedWords(result, composing: composing, options: options)
    }

    // MARK: - Suppressed words

    /// Drops the candidates that use a suppressed word. azooKey has no way to leave a word out of its conversion, and gives
    /// only a few conversions of the whole text, which can all have the word. So when its best one is dropped, that one with
    /// another word in its place takes its position
    private func withoutSuppressedWords(_ candidates: [Candidate], composing: ComposingText, options: ConvertRequestOptions) -> [Candidate] {
        guard !suppressedWords.isEmpty else { return candidates }
        let length = composing.convertTarget.count
        var lookup = SuppressedWords.Lookup(suppressedWords)
        var result: [Candidate] = []
        // The conversions of the whole text dropped before one was kept, and where the first of them was
        var dropped: [Candidate] = []
        var position: Int?
        var hasConversion = false
        for candidate in candidates {
            let reading = Self.reading(of: candidate)
            // A single word needs no replacement: the other words of its reading are candidates too
            let isConversion = !hasConversion && candidate.data.count > 1 && reading.count == length
            if lookup.isUsed(in: candidate.text, reading: reading)
                || lookup.mayBeUsed(reading: reading) && suppressedWords.range(in: Self.segments(candidate.data)) != nil {
                if isConversion {
                    dropped.append(candidate)
                    position = position ?? result.count
                }
            } else {
                if isConversion { hasConversion = true }
                result.append(candidate)
            }
        }
        if let position, let replaced = replacingSuppressedWords(inFirstOf: dropped, composing: composing, options: options) {
            result.removeAll { $0.text == replaced.text }
            result.insert(replaced, at: min(position, result.count))
        }
        return result
    }

    private static func segments(_ data: [DicdataElement]) -> [(word: String, reading: String)] {
        data.map { ($0.word, $0.ruby) }
    }

    /// The first of the candidates whose suppressed words can be replaced by others of the same reading, with those in place
    private func replacingSuppressedWords(
        inFirstOf candidates: [Candidate], composing: ComposingText, options: ConvertRequestOptions
    ) -> Candidate? {
        candidates: for candidate in candidates {
            var data = candidate.data
            var lastMid = candidate.lastMid
            while true {
                if let range = suppressedWords.range(in: Self.segments(data)) {
                    guard let other = replacement(reading: data[range].map(\.ruby).joined(), composing: composing, options: options)
                    else { continue candidates }
                    if range.upperBound == data.count { lastMid = other.lastMid }
                    data.replaceSubrange(range, with: other.data)
                } else if let index = data.firstIndex(where: { suppressedWords.use(in: $0.word, reading: $0.ruby) != nil }),
                          let use = suppressedWords.use(in: data[index].word, reading: data[index].ruby) {
                    // azooKey's dictionary also has words with particles (は雨)
                    guard let other = replacement(reading: use.reading, composing: composing, options: options) else { continue candidates }
                    let old = data[index]
                    var word = Array(old.word)
                    word.replaceSubrange(use.range, with: Array(other.text))
                    data[index] = DicdataElement(
                        word: String(word), ruby: old.ruby, lcid: old.lcid, rcid: old.rcid, mid: old.mid, value: old.value()
                    )
                } else {
                    break
                }
            }
            let text = data.map(\.word).joined()
            guard !suppressedWords.isUsed(in: text, reading: data.map(\.ruby).joined()) else { continue }
            return Candidate(text: text, value: candidate.value, composingCount: candidate.composingCount, lastMid: lastMid, data: data)
        }
        return nil
    }

    /// The best word of the reading that is not suppressed (nil if there is none)
    private func replacement(reading: String, composing: ComposingText, options: ConvertRequestOptions) -> Candidate? {
        let ruby = reading.applyingTransform(.hiraganaToKatakana, reverse: false) ?? reading
        if let known = replacements[ruby] { return known }
        var options = options
        options.zenzaiMode = .off
        options.requireJapanesePrediction = false
        options.needTypoCorrection = false
        if options.learningType == .inputAndOutput {
            options.learningType = .onlyOutput
        }
        let found = exact.requestCandidates(Self.composingText(KanaReading.normalized(reading)), options: options).mainResults.first {
            Self.reading(of: $0) == ruby && suppressedWords.range(in: Self.segments($0.data)) == nil
                && !suppressedWords.isUsed(in: $0.text, reading: ruby)
        }
        // The converter works out the next request from its last one, which has to be the text being typed
        _ = exact.requestCandidates(composing, options: options)
        replacements[ruby] = .some(found)
        return found
    }

    private static func reading(of candidate: Candidate) -> String {
        candidate.data.map(\.ruby).joined()
    }

    /// The converter's options for a request
    private func options(for request: ConversionRequest) -> ConvertRequestOptions {
        var options = baseOptions
        options.requireJapanesePrediction = request.allowsPrediction
        if !request.usesLearning {
            options.learningType = .nothing
        }
        if let model = request.zenzaiModel {
            // The converter keeps its model until it has loaded the other one: drop both first, there is no memory for two
            if zenzaiModel != model { exactStorage = nil }
            zenzaiModel = model
            // The text before the composing text is given as context (it reads the sentence so far)
            options.zenzaiMode = .on(
                weight: model,
                inferenceLimit: 1,
                personalizationMode: nil,
                versionDependentMode: .v3(.init(leftSideContext: request.leftContext, maxLeftSideContextLength: Self.maxLeftContextLength))
            )
        }
        return options
    }

    /// Symbols that the converter offers as relatives of Japanese punctuation but that are not used in Japanese text.
    /// The converter puts the bullet "•" (U+2022) in the same group as "、", "。" and "・", so "、" offered both the bullet
    /// and the katakana middle dot "・" (U+30FB), which look almost the same. Kept only when the typed text has it
    static let unwantedSymbols: [Character] = ["•"]

    static func withoutUnwantedSymbols(_ candidates: [Candidate], typed: String) -> [Candidate] {
        let unwanted = unwantedSymbols.filter { !typed.contains($0) }
        guard !unwanted.isEmpty else { return candidates }
        return candidates.filter { candidate in !unwanted.contains { candidate.text.contains($0) } }
    }

    /// With Zenzai (options.zenzaiMode on), the second converter runs Zenzai on the typed reading and its best candidate
    /// comes first, followed by the correcting converter's candidates (which still offer forgotten dakuten).
    /// Zenzai reads the whole sentence with a small language model, so word combinations such as 時間 + 経った are judged well,
    /// but its own list after the first candidate is thin and it does not correct typos
    private func candidates(_ composing: ComposingText, options: ConvertRequestOptions) -> [Candidate] {
        let usesZenzai = options.zenzaiMode != .off
        var correctingOptions = options
        correctingOptions.zenzaiMode = .off
        correctingOptions.needTypoCorrection = true
        var exactOptions = options
        exactOptions.needTypoCorrection = false
        // Learning is read but only the correcting converter writes it (both use the same files)
        if exactOptions.learningType == .inputAndOutput {
            exactOptions.learningType = .onlyOutput
        }
        let corrected = correcting.requestCandidates(composing, options: correctingOptions).mainResults
        if usesZenzai, !zenzaiLogged {
            zenzaiLogged = true
            KeyboardLog.add(.conversion, "Zenzai を使い始める")
        }
        let typed = exact.requestCandidates(composing, options: exactOptions).mainResults
        requestsInComposition += 1
        let wasAfterPartialCommit = afterPartialCommit
        afterPartialCommit = false
        if usesZenzai {
            // The converter's first result is often a prediction (へん → 変化), whose reading goes beyond what was typed.
            // On the device it was also sometimes unrelated to what was typed (どういう → できたっぽい, へんな → それだと).
            // Use it only when its reading is the typed text (or the start of it)
            if let first = typed.first {
                let ruby = first.data.map(\.ruby).joined()
                switch Self.fit(ruby, typed: composing.convertTarget) {
                case .fits:
                    return Self.merge(corrected: [first] + corrected, typed: [], typedCount: 0)
                case .prediction:
                    skippedPredictions += 1
                case .mismatch:
                    KeyboardLog.add(.conversion, Self.mismatchLog(
                        ruby: ruby,
                        candidateCount: first.text.count,
                        origin: Self.origin(of: first),
                        typed: composing.convertTarget,
                        detail: .init(
                            requestNumber: requestsInComposition,
                            afterPartialCommit: wasAfterPartialCommit,
                            wholeText: exactOptions.requireJapanesePrediction,
                            leftContextCount: leftContextCount,
                            inCorrectedList: corrected.contains { $0.text == first.text },
                            skippedPredictions: skippedPredictions
                        )
                    ))
                    skippedPredictions = 0
                }
            }
            return Self.merge(corrected: corrected, typed: typed.dropFirst().filter {
                Self.reading($0.data.map(\.ruby).joined(), fits: composing.convertTarget)
            })
        }
        return Self.merge(corrected: corrected, typed: typed)
    }

    /// How a candidate's reading relates to what was typed
    enum ReadingFit: Equatable {
        /// The typed text or the start of it
        case fits
        /// Goes beyond the typed text (a prediction such as 変化 for へん)
        case prediction
        /// Neither: the candidate does not read as what was typed
        case mismatch
    }

    static func fit(_ ruby: String, typed: String) -> ReadingFit {
        if reading(ruby, fits: typed) {
            return .fits
        }
        let typedKatakana = typed.applyingTransform(.hiraganaToKatakana, reverse: false) ?? typed
        return !typedKatakana.isEmpty && ruby.hasPrefix(typedKatakana) ? .prediction : .mismatch
    }

    /// The state around a mismatch, for the log (no text, only counts and flags)
    struct MismatchDetail: Equatable {
        var requestNumber: Int
        var afterPartialCommit: Bool
        /// False while the range to convert is shrunk (no predictions then)
        var wholeText: Bool
        var leftContextCount: Int
        /// Whether the typo-correcting converter (without Zenzai) also offered the same text
        var inCorrectedList: Bool
        var skippedPredictions: Int
    }

    /// A log line about a first candidate whose reading does not match. Only lengths and flags, never the text typed
    static func mismatchLog(ruby: String, candidateCount: Int, origin: String, typed: String, detail: MismatchDetail) -> String {
        let typedKatakana = Array(typed.applyingTransform(.hiraganaToKatakana, reverse: false) ?? typed)
        let common = zip(typedKatakana, Array(ruby)).prefix { $0 == $1 }.count
        return "Zenzai の1番目を使わなかった（読みが入力と合わない。入力\(typedKatakana.count)文字、読み\(ruby.count)文字、先頭の一致\(common)文字、候補\(candidateCount)文字、"
            + "\(origin)由来、入力を始めて\(detail.requestNumber)回目、\(detail.afterPartialCommit ? "部分確定の直後" : "部分確定の直後ではない")、"
            + "\(detail.wholeText ? "全体を変換" : "範囲を縮めて変換")、左文脈\(detail.leftContextCount)文字、"
            + "誤り訂正側の候補に\(detail.inCorrectedList ? "ある" : "ない")、この間に予測で使わなかった1番目\(detail.skippedPredictions)回）"
    }

    /// Where a candidate's words came from: 学習 (learning), ユーザ辞書 (the user dictionary) or 辞書 (the bundled dictionary)
    static func origin(of candidate: Candidate) -> String {
        let origins = candidate.data.reduce(into: Set<String>()) { set, data in
            if data.metadata.contains(.isLearned) { set.insert("学習") }
            if data.metadata.contains(.isFromUserDictionary) { set.insert("ユーザ辞書") }
        }
        return origins.isEmpty ? "辞書" : origins.sorted().joined(separator: "・")
    }

    /// Whether a candidate of the last request has a word from learning (for tests)
    func isLearned(_ candidate: ConversionCandidate) -> Bool {
        issued.original(of: candidate)?.data.contains { $0.metadata.contains(.isLearned) } ?? false
    }

    /// Whether a candidate's reading (katakana, from the dictionary) is the typed kana or the start of it
    /// (a candidate may convert only the first part). False for an empty reading
    static func reading(_ ruby: String, fits typed: String) -> Bool {
        guard !ruby.isEmpty else { return false }
        let typedKatakana = typed.applyingTransform(.hiraganaToKatakana, reverse: false) ?? typed
        return typedKatakana.hasPrefix(ruby)
    }

    /// The first candidate of the correcting converter, then the best few for the typed reading, then the rest.
    /// Duplicates (same text) keep their first place
    static func merge(corrected: [Candidate], typed: [Candidate], typedCount: Int = exactCandidateCount) -> [Candidate] {
        var seen = Set<String>()
        var result: [Candidate] = []
        for candidate in corrected.prefix(1) + typed.prefix(typedCount) + corrected.dropFirst() where seen.insert(candidate.text).inserted {
            result.append(candidate)
        }
        return result
    }

    func commit(_ candidate: ConversionCandidate, learns: Bool) {
        guard let candidate = issued.original(of: candidate) else { return }
        correcting.setCompletedData(candidate)
        exactStorage?.setCompletedData(candidate)
        afterPartialCommit = true
        if learns {
            // Learning is written by the correcting converter only (both read the same files)
            correcting.updateLearningData(candidate)
        }
    }

    func endComposition() {
        requestsInComposition = 0
        afterPartialCommit = false
        replacements = [:]
        correcting.stopComposition()
        exactStorage?.stopComposition()
        saveLearning()
    }

    func saveLearning() {
        correcting.commitUpdateLearningData()
        // The exact converter reads the same learning files, but it keeps the index (LOUDS) of the learned words that it
        // read first, while it reads the words themselves from the file each time. After the correcting converter has
        // rewritten the files, that old index points at other words, so learned words with unrelated readings came up
        // (それだと → できたっぽい). Its own save writes nothing (it only reads learning) and makes it read the index again
        exactStorage?.commitUpdateLearningData()
    }

    func resetLearning() {
        correcting.resetMemory()
        exactStorage?.resetMemory()
    }

    func setUserDictionary(_ entries: [UserDictionaryEntry]) {
        let dictionary = AzooKeyUserDictionary(entries)
        userDictionary = dictionary
        suppressedWords = SuppressedWords(entries)
        replacements = [:]
        correcting.importDynamicUserDictionary(dictionary.elements)
        exactStorage?.importDynamicUserDictionary(dictionary.elements)
    }
}
