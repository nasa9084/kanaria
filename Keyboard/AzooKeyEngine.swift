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

    private let correcting: KanaKanjiConverter
    /// Created on the first request, so the dictionary is not loaded twice before anything is typed
    private var exactStorage: KanaKanjiConverter?
    private var userDictionary: [DicdataElement]?
    private var zenzaiLogged = false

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
        requestCandidates(composing, options: options(for: request)).map {
            ConversionCandidate(text: $0.text, composingCount: $0.composingCount, source: .azooKey($0))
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
                versionDependentMode: .v3(.init(leftSideContext: request.leftContext, maxLeftSideContextLength: 20))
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
            KeyboardLog.add("Zenzai を使い始める")
        }
        let typed = exact.requestCandidates(composing, options: exactOptions).mainResults
        if usesZenzai {
            // On the device, Zenzai's first candidate was sometimes unrelated to what was typed
            // (どういう → できたっぽい, へんな → それだと). Use it only when its reading is the typed text (or the start of it)
            if let first = typed.first, Self.reading(first.data.map(\.ruby).joined(), fits: composing.convertTarget) {
                return Self.merge(corrected: [first] + corrected, typed: [], typedCount: 0)
            }
            if let first = typed.first {
                KeyboardLog.add("Zenzai の1番目を使わなかった（読みが入力と合わない。入力 \(composing.convertTarget.count)文字、候補 \(first.text.count)文字）")
            }
            return Self.merge(corrected: corrected, typed: typed.dropFirst().filter {
                Self.reading($0.data.map(\.ruby).joined(), fits: composing.convertTarget)
            })
        }
        return Self.merge(corrected: corrected, typed: typed)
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
        if learns {
            // Learning is written by the correcting converter only (both read the same files)
            correcting.updateLearningData(candidate)
        }
    }

    func endComposition() {
        correcting.stopComposition()
        exactStorage?.stopComposition()
        saveLearning()
    }

    func saveLearning() {
        correcting.commitUpdateLearningData()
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
