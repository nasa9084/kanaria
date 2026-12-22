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

    /// The Zenzai model bundled with the keyboard (nil if this build does not have it)
    static let zenzaiModelURL = Bundle.main.url(forResource: "zenz-v3-small", withExtension: "gguf")

    /// How many characters before the composing text Zenzai reads
    static let maxLeftContextLength = 20

    private let correcting: KanaKanjiConverter
    /// Created on the first request, so the dictionary is not loaded twice before anything is typed
    private var exactStorage: KanaKanjiConverter?
    private var userDictionary: [DicdataElement]?
    private var zenzaiLogged = false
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
            converter.importDynamicUserDictionary(userDictionary)
        }
        KeyboardLog.add("変換エンジン（打ったとおりの読み用）の準備完了（\(Int(Date().timeIntervalSince(start) * 1000))ms）")
        exactStorage = converter
        return converter
    }

    func candidates(for composing: ComposingText, request: ConversionRequest) -> [ConversionCandidate] {
        leftContextCount = min(request.leftContext.count, Self.maxLeftContextLength)
        return requestCandidates(composing, options: options(for: request)).map {
            ConversionCandidate(text: $0.text, composingCount: $0.composingCount, source: .azooKey($0), reading: $0.data.map(\.ruby).joined())
        }
    }

    private func requestCandidates(_ composing: ComposingText, options: ConvertRequestOptions) -> [Candidate] {
        Self.withoutUnwantedSymbols(candidates(composing, options: options), typed: composing.convertTarget)
    }

    /// The converter's options for a request
    private func options(for request: ConversionRequest) -> ConvertRequestOptions {
        var options = baseOptions
        options.requireJapanesePrediction = request.prediction
        if request.zenzai, let model = Self.zenzaiModelURL {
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

    /// The reading (katakana) of a candidate, joined from its words (for tests)
    static func reading(of candidate: ConversionCandidate) -> String {
        guard case let .azooKey(candidate) = candidate.source else { return "" }
        return candidate.data.map(\.ruby).joined()
    }

    /// Whether a candidate has a word from learning (for tests)
    static func isLearned(_ candidate: ConversionCandidate) -> Bool {
        guard case let .azooKey(candidate) = candidate.source else { return false }
        return candidate.data.contains { $0.metadata.contains(.isLearned) }
    }

    /// Candidates for kana typed into a new composing text (for tests)
    func candidates(typing kana: String, request: ConversionRequest) -> [ConversionCandidate] {
        var composing = ComposingText()
        composing.insertAtCursorPosition(kana, inputStyle: .direct)
        return candidates(for: composing, request: request)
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
        guard case let .azooKey(candidate) = candidate.source else { return }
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
        let dicdata = Self.dicdata(for: entries)
        userDictionary = dicdata
        correcting.importDynamicUserDictionary(dicdata)
        exactStorage?.importDynamicUserDictionary(dicdata)
    }

    /// The form passed to the converter. The part of speech is proper noun and the weight is the same as azooKey's own user dictionary (-5).
    /// They appear as conversion candidates when exactly the reading is typed, and as prediction candidates when part of the reading is typed
    static func dicdata(for entries: [UserDictionaryEntry]) -> [DicdataElement] {
        UserDictionary.converterEntries(entries).map {
            DicdataElement(word: $0.word, ruby: $0.katakanaReading, cid: CIDData.固有名詞.cid, mid: MIDData.一般.mid, value: -5)
        }
    }
}
