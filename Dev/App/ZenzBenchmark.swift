import CryptoKit
import Foundation
import Zenz

/// Measures zenz models on this iPhone: how long they take and how much memory they use. The candidates are scored as
/// the keyboard scores Mozc's (ZenzaiScorer), but in the app
enum ZenzBenchmark {
    struct Model: Equatable, Sendable {
        var name: String
        /// The file inside Kanaria Dev's keyboard, when it is there (the models to choose from)
        var bundledFile: String?
        /// Pinned to a commit, and checked against the SHA-256
        var url: URL
        var sha256: String

        /// The ones to choose from, and a newer one to compare with. Only what ZenzInfer can load (not zenz-v3-small).
        /// CC BY-SA 4.0, by Keita Miwa
        static let all = [
            Model(
                name: "zenz-v3.2-small", bundledFile: "zenz-v3.2-small.gguf",
                repository: "zenz-v3.2-small-gguf", commit: "ef3e66e3665fe6a19598e6578e9b88a994b647fd",
                sha256: "29c223d4c23327b80fd13ebb5ab2555057a46317997d5da391584ffbef0db673"
            ),
            Model(
                name: "zenz-v3.2-xsmall", bundledFile: "zenz-v3.2-xsmall.gguf",
                repository: "zenz-v3.2-xsmall-gguf", commit: "42cab8392a3727d1cf80932cf2275b7d523fbb9f",
                sha256: "00c64b3d318045a708d0cad5434faccab10f5481a49e6362864551fd0995fa58"
            ),
            Model(
                name: "zenz-v3.5-xsmall", bundledFile: nil,
                repository: "zenz-v3.5-xsmall-gguf", commit: "3f1dd14ab8e172e9be09ed02b9772678b9b5705a", type: "Q8_0",
                sha256: "47267b1158ef284d6b1229afd96c66ac6e1c520c41f73219792c49c9381df64b"
            ),
        ]

        init(name: String, bundledFile: String?, url: URL, sha256: String) {
            self.name = name
            self.bundledFile = bundledFile
            self.url = url
            self.sha256 = sha256
        }

        private init(name: String, bundledFile: String?, repository: String, commit: String, type: String = "Q5_K_M", sha256: String) {
            self.init(
                name: name, bundledFile: bundledFile,
                url: URL(string: "https://huggingface.co/Miwa-Keita/\(repository)/resolve/\(commit)/ggml-model-\(type).gguf")!,
                sha256: sha256
            )
        }
    }

    struct Measurement: Equatable, Sendable {
        var model: String
        /// Loading the model
        var loading: TimeInterval
        /// Each scoring of one question's candidates, shortest first
        var times: [TimeInterval]
        /// How much the memory that iOS counts against the app grew (MB), right after loading and at most while scoring
        var memoryAfterLoading: Double
        var memoryAtMost: Double

        init(model: String, loading: TimeInterval, times: [TimeInterval], memoryAfterLoading: Double, memoryAtMost: Double) {
            self.model = model
            self.loading = loading
            self.times = times.sorted()
            self.memoryAfterLoading = memoryAfterLoading
            self.memoryAtMost = memoryAtMost
        }

        /// The time that this part of the scorings stayed within (0.5 is the median)
        func time(at ratio: Double) -> TimeInterval {
            times.isEmpty ? 0 : times[Int(Double(times.count - 1) * ratio)]
        }
    }

    enum Failure: LocalizedError {
        case download(String), checksum(String), loading(String), scoring(String)

        var errorDescription: String? {
            switch self {
            case .download(let model): "\(model)を取ってこられませんでした。"
            case .checksum(let model): "取ってきた\(model)の中身が違います。"
            case .loading(let model): "\(model)を読み込めませんでした。"
            case .scoring(let model): "\(model)で採点できませんでした。"
            }
        }
    }

    struct Question: Sendable {
        var context: String
        var reading: String
        /// As many as the keyboard scores at once
        var candidates: [String]
    }

    static let questions = [
        Question(context: "", reading: "かいとう", candidates: ["回答", "解答", "解凍", "怪盗", "会頭", "解党"]),
        Question(context: "冷凍した肉を", reading: "かいとうする", candidates: ["解凍する", "回答する", "解答する", "怪盗する", "会頭する", "解党する"]),
        Question(context: "あれからずいぶん", reading: "じかんがたった", candidates: ["時間が経った", "時間がたった", "時間が立った", "時間が建った", "時間が断った", "時間が絶った"]),
        Question(context: "", reading: "きょうはいいてんきですね", candidates: ["今日はいい天気ですね", "今日は良い天気ですね", "きょうはいい天気ですね", "今日はいい転機ですね", "今日は言い天気ですね", "今日はいいてんきですね"]),
        Question(context: "明日の会議ですが、", reading: "さんかしゃはなんにんですか", candidates: ["参加者は何人ですか", "参加者はなん人ですか", "参加者は何にんですか", "参加者は難任ですか", "傘下者は何人ですか", "参加者はなんにんですか"]),
        Question(context: "新しいキーボードを使っています。", reading: "へんかんのせいどがよくなりました", candidates: ["変換の精度が良くなりました", "変換の精度がよくなりました", "変換の制度が良くなりました", "変換の制度がよくなりました", "返還の精度が良くなりました", "変換のせいどがよくなりました"]),
    ]

    /// How many times all questions are scored
    static let rounds = 20

    // MARK: - Models

    /// The model's file, downloaded unless it is in the app or was downloaded before
    static func file(of model: Model, folder: URL = defaultFolder) async throws -> URL {
        if let name = model.bundledFile, let file = bundled(name) { return file }
        let file = folder.appendingPathComponent("\(model.name)-\(model.sha256.prefix(8)).gguf")
        // Only a file that was right is ever put here
        if FileManager.default.fileExists(atPath: file.path) { return file }
        let downloaded: URL
        do {
            let (location, response) = try await URLSession.shared.download(from: model.url)
            if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 { throw Failure.download(model.name) }
            downloaded = location
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw Failure.download(model.name)
        }
        defer { try? FileManager.default.removeItem(at: downloaded) }
        guard try sha256(of: downloaded) == model.sha256 else { throw Failure.checksum(model.name) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: downloaded, to: file)
        return file
    }

    /// In the caches, which iOS may empty and does not back up
    static var defaultFolder: URL {
        URL.cachesDirectory.appendingPathComponent("ZenzBenchmark", isDirectory: true)
    }

    private static func bundled(_ name: String) -> URL? {
        let plugIns = Bundle.main.builtInPlugInsURL.flatMap {
            try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)
        }
        return (plugIns ?? []).map { $0.appendingPathComponent(name) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func sha256(of file: URL) throws -> String {
        // Mapped, so that the download does not stay in memory
        let digest = SHA256.hash(data: try Data(contentsOf: file, options: .alwaysMapped))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Measuring

    /// Takes a few seconds: not for the main thread
    static func measure(_ model: Model, file: URL) throws -> Measurement {
        let memory = { KeyboardLog.memoryMB() ?? 0 }
        let clock = ContinuousClock()
        // Give back what the model before left, or this one would take it over and look smaller than it is
        malloc_zone_pressure_relief(nil, 0)
        let before = memory()
        var start = clock.now
        guard let scorer = ZenzaiScorer(modelURL: file) else { throw Failure.loading(model.name) }
        let loading = seconds(clock.now - start)
        let loaded = memory()
        var most = loaded
        var times: [TimeInterval] = []
        for round in 0...rounds {
            for question in questions {
                start = clock.now
                let scores = scorer.scores(reading: question.reading, leftContext: question.context, candidates: question.candidates)
                let time = seconds(clock.now - start)
                guard scores.allSatisfy({ $0 != nil }) else { throw Failure.scoring(model.name) }
                most = max(most, memory())
                // The first round reads the model from the storage
                if round > 0 { times.append(time) }
            }
        }
        return Measurement(
            model: model.name, loading: loading, times: times, memoryAfterLoading: loaded - before, memoryAtMost: most - before
        )
    }

    private static func seconds(_ duration: Duration) -> TimeInterval {
        duration / .seconds(1)
    }

    /// The results as text, to paste into a report
    static func report(_ measurements: [Measurement], device: String, system: String) -> String {
        let lines = measurements.map { result in
            String(
                format: "%@: 中央値%.1fms、95%%が%.1fms以内、最大%.1fms、読み込み%.0fms、メモリ+%.0fMB（読み込み直後+%.0fMB）",
                result.model, result.time(at: 0.5) * 1000, result.time(at: 0.95) * 1000, result.time(at: 1) * 1000,
                result.loading * 1000, result.memoryAtMost, result.memoryAfterLoading
            )
        }
        return (["\(device)、iOS \(system)、候補\(ZenzaiScorer.maxCandidates)件の採点\(rounds * questions.count)回"] + lines)
            .joined(separator: "\n")
    }
}
