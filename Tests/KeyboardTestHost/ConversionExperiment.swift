import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary

/// Temporary experiment: compare candidate ranking with and without typo correction (not merged)
enum ConversionExperiment {
    struct Case {
        let typed: String
        let intended: String
    }

    static let cases: [Case] = [
        // Typed exactly as intended (no dakuten forgotten)
        .init(typed: "じかんたったから", intended: "時間経ったから"),
        .init(typed: "すこしたったら", intended: "少し経ったら"),
        .init(typed: "かたがこってる", intended: "肩が凝ってる"),
        .init(typed: "てがみをかいた", intended: "手紙を書いた"),
        .init(typed: "ほんとうにたすかった", intended: "本当に助かった"),
        .init(typed: "かったばかり", intended: "買ったばかり"),
        .init(typed: "はなしたいことがある", intended: "話したいことがある"),
        .init(typed: "ほかにもある", intended: "他にもある"),
        .init(typed: "きたかぜがつよい", intended: "北風が強い"),
        .init(typed: "たかいところ", intended: "高いところ"),
        .init(typed: "ちかくのはしをわたる", intended: "近くの橋を渡る"),
        .init(typed: "かきをたべた", intended: "柿を食べた"),
        // Dakuten forgotten
        .init(typed: "たいへんたった", intended: "大変だった"),
        .init(typed: "ありかとう", intended: "ありがとう"),
        .init(typed: "てんしゃにのる", intended: "電車に乗る"),
        .init(typed: "きょうはいいてんきたね", intended: "今日はいい天気だね"),
        .init(typed: "かんはって", intended: "頑張って"),
        .init(typed: "すこしまってくたさい", intended: "少し待ってください"),
        .init(typed: "たいしょうふ", intended: "大丈夫"),
        .init(typed: "かいきにでる", intended: "会議に出る"),
    ]

    struct Strategy {
        let name: String
        let typo: Bool
        let nBest: Int
    }

    static func footprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    static func katakana(_ s: String) -> String {
        s.applyingTransform(.hiraganaToKatakana, reverse: false) ?? s
    }

    static func run() -> String {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("exp-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func options(typo: Bool, nBest: Int) -> ConvertRequestOptions {
            ConvertRequestOptions(
                N_best: nBest,
                needTypoCorrection: typo,
                requireJapanesePrediction: true,
                requireEnglishPrediction: false,
                keyboardLanguage: .ja_JP,
                learningType: .nothing,
                memoryDirectoryURL: dir,
                sharedContainerURL: dir,
                textReplacer: .withDefaultEmojiDictionary(),
                specialCandidateProviders: KanaKanjiConverter.defaultSpecialCandidateProviders,
                metadata: .init(versionString: "exp")
            )
        }
        let strategies: [Strategy] = [
            .init(name: "A typo-on N10 (current)", typo: true, nBest: 10),
            .init(name: "B typo-off N10", typo: false, nBest: 10),
            .init(name: "C typo-on N20", typo: true, nBest: 20),
        ]
        var report = "EXP memory at start: \(footprintMB())MB\n"
        // results[strategy][case] = top candidates
        var results: [[[Candidate]]] = []
        for strategy in strategies {
            let before = footprintMB()
            let converter = KanaKanjiConverter.withDefaultDictionary()
            let opts = options(typo: strategy.typo, nBest: strategy.nBest)
            var perCase: [[Candidate]] = []
            var total: TimeInterval = 0
            var worst: TimeInterval = 0
            for c in cases {
                var composing = ComposingText()
                var last: [Candidate] = []
                for ch in c.typed {
                    composing.insertAtCursorPosition(String(ch), inputStyle: .direct)
                    let start = Date()
                    last = converter.requestCandidates(composing, options: opts).mainResults
                    let t = Date().timeIntervalSince(start)
                    total += t
                    worst = max(worst, t)
                }
                converter.stopComposition()
                perCase.append(last)
            }
            results.append(perCase)
            report += "EXP \(strategy.name): time total \(Int(total * 1000))ms, worst key \(Int(worst * 1000))ms, memory \(before)→\(footprintMB())MB\n"
        }
        // Strategy D: B's list, with A's best typo-corrected candidate inserted at index 1
        for (i, c) in cases.enumerated() {
            let typedKata = katakana(c.typed)
            func isExact(_ cand: Candidate) -> Bool {
                cand.data.isEmpty || cand.data.map(\.ruby).joined() == typedKata
                    || typedKata.hasPrefix(cand.data.map(\.ruby).joined())
            }
            var merged = Array(results[1][i].prefix(8))
            if let corrected = results[0][i].first(where: { !isExact($0) }) {
                merged.removeAll { $0.text == corrected.text }
                merged.insert(corrected, at: min(1, merged.count))
            }
            report += "EXP case \(c.typed) → want \(c.intended)\n"
            for (s, strategy) in strategies.enumerated() {
                let list = results[s][i].prefix(5).map(\.text)
                let rank = results[s][i].firstIndex { $0.text == c.intended }.map { "#\($0 + 1)" } ?? "-"
                report += "EXP   \(strategy.name.prefix(1)) [\(rank)] \(list.joined(separator: " / "))\n"
            }
            let dRank = merged.firstIndex { $0.text == c.intended }.map { "#\($0 + 1)" } ?? "-"
            report += "EXP   D [\(dRank)] \(merged.prefix(5).map(\.text).joined(separator: " / "))\n"
        }
        return report
    }
}
