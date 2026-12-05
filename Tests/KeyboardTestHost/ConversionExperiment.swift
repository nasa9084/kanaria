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

    static let modelURL = URL(string: "https://huggingface.co/Miwa-Keita/zenz-v3-small-gguf/resolve/main/ggml-model-Q5_K_M.gguf")!

    static func downloadModel() -> URL? {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("zenz-v3-small.gguf")
        if FileManager.default.fileExists(atPath: destination.path) { return destination }
        let semaphore = DispatchSemaphore(value: 0)
        var result: URL?
        URLSession.shared.downloadTask(with: modelURL) { url, _, error in
            if let url {
                try? FileManager.default.moveItem(at: url, to: destination)
                result = destination
            } else {
                print("EXP download failed: \(String(describing: error))")
            }
            semaphore.signal()
        }.resume()
        _ = semaphore.wait(timeout: .now() + 600)
        return result
    }

    static func run() -> String {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("exp-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let model = downloadModel() else { return "EXP no model" }
        let size = (try? FileManager.default.attributesOfItem(atPath: model.path)[.size] as? Int) ?? -1
        var report = "EXP model \(size / 1_048_576)MB, memory at start: \(footprintMB())MB\n"
        func options(typo: Bool, zenzai: Int?) -> ConvertRequestOptions {
            ConvertRequestOptions(
                N_best: 10,
                needTypoCorrection: typo,
                requireJapanesePrediction: true,
                requireEnglishPrediction: false,
                keyboardLanguage: .ja_JP,
                learningType: .nothing,
                memoryDirectoryURL: dir,
                sharedContainerURL: dir,
                textReplacer: .withDefaultEmojiDictionary(),
                specialCandidateProviders: KanaKanjiConverter.defaultSpecialCandidateProviders,
                zenzaiMode: zenzai.map { .on(weight: model, inferenceLimit: $0, personalizationMode: nil) } ?? .off,
                metadata: .init(versionString: "exp")
            )
        }
        let strategies: [(String, ConvertRequestOptions)] = [
            ("A typo-on (current)", options(typo: true, zenzai: nil)),
            ("Z1 typo-on zenzai limit1", options(typo: true, zenzai: 1)),
            ("Z1off typo-off zenzai limit1", options(typo: false, zenzai: 1)),
            ("Z5 typo-on zenzai limit5", options(typo: true, zenzai: 5)),
        ]
        var results: [[[Candidate]]] = []
        for (name, opts) in strategies {
            let before = footprintMB()
            let converter = KanaKanjiConverter.withDefaultDictionary()
            var perCase: [[Candidate]] = []
            var total: TimeInterval = 0
            var worst: TimeInterval = 0
            var peak = 0
            var keys = 0
            for c in cases {
                var composing = ComposingText()
                var last: [Candidate] = []
                for ch in c.typed {
                    composing.insertAtCursorPosition(String(ch), inputStyle: .direct)
                    let start = Date()
                    last = converter.requestCandidates(composing, options: opts).mainResults
                    let t = Date().timeIntervalSince(start)
                    total += t
                    keys += 1
                    worst = max(worst, t)
                    peak = max(peak, footprintMB())
                }
                converter.stopComposition()
                perCase.append(last)
            }
            results.append(perCase)
            report += "EXP \(name): avg key \(Int(total / Double(keys) * 1000))ms, worst key \(Int(worst * 1000))ms, memory \(before)→\(footprintMB())MB (peak \(peak)MB)\n"
        }
        var top1 = [Int](repeating: 0, count: strategies.count)
        for (i, c) in cases.enumerated() {
            report += "EXP case \(c.typed) → want \(c.intended)\n"
            for (s, strategy) in strategies.enumerated() {
                let list = results[s][i]
                let rank = list.firstIndex { $0.text == c.intended }
                if rank == 0 { top1[s] += 1 }
                report += "EXP   \(strategy.0.split(separator: " ")[0]) [\(rank.map { "#\($0 + 1)" } ?? "-")] \(list.prefix(4).map(\.text).joined(separator: " / "))\n"
            }
        }
        for (s, strategy) in strategies.enumerated() {
            report += "EXP \(strategy.0): intended first \(top1[s])/\(cases.count)\n"
        }
        return report
    }
}
