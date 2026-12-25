import Conversion
import Foundation

/// Kanaria Dev's keyboard: the same as Kanaria's, with a record of what is typed, and a copy of what Syrinx learned for the app
final class DevKeyboardViewController: KeyboardViewController {
    private static let recorder = InputRecordStore.own.map { InputRecorder(store: $0) }

    override func viewDidLoad() {
        KeyboardState.conversionObserver = Self.recorder
        super.viewDidLoad()
    }

    override func viewWillAppear(_ animated: Bool) {
        // Clears or replaces the learning, if the app asked for it
        super.viewWillAppear(animated)
        guard hasFullAccess, let copy = SyrinxLearningCopy.own else { return }
        Self.copyQueue.async {
            do {
                try copy.update(from: SyrinxEngine.historyURL)
            } catch {
                KeyboardLog.add("Syrinx の学習を、候補を調べる画面に渡せなかった（\((error as NSError).code)）")
            }
        }
    }

    private static let copyQueue = DispatchQueue(label: "tech.web-apps.kanaria-dev.syrinx-learning", qos: .userInitiated)
}

/// Writes each commit, and whether it was deleted right away, to InputRecordStore
final class InputRecorder: ConversionObserver {
    static let maxCandidates = 10
    static let maxLeftLength = 200
    /// Deleting later than this is editing, not a sign that the conversion was wrong
    static let deletionWindow: TimeInterval = 60

    private let store: InputRecordStore
    private let isPaused: () -> Bool
    private let now: () -> Date
    private let queue = DispatchQueue(label: "tech.web-apps.kanaria-dev.input-records", qos: .utility)
    private var failed = false

    private var composition = (number: 0, id: "")
    /// The last commit, while it may still be deleted
    private var last: (id: String, text: String, at: Date, deleted: Int)?

    private static let build: String = {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "-") (\(info?["CFBundleVersion"] as? String ?? "-"))"
    }()

    init(store: InputRecordStore, isPaused: @escaping () -> Bool = { InputRecordStore.isPaused }, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.isPaused = isPaused
        self.now = now
    }

    func didCommit(_ commit: ConversionCommit) {
        let previous = last
        last = nil
        guard !isPaused() else { return }
        let date = now()
        if commit.composition != composition.number || composition.id.isEmpty {
            composition = (commit.composition, Self.newID())
        }
        let reading = commit.composing.text
        let target = commit.composing.textBeforeCursor
        let candidates = commit.candidates.prefix(max(Self.maxCandidates, (commit.chosen ?? 0) + 1)).map {
            InputRecord.Candidate(text: $0.text, covered: $0.coveredCount, kind: Self.kind($0.kind))
        }
        let chosen = commit.chosen.flatMap { candidates.indices.contains($0) ? candidates[$0] : nil }
        var record = InputRecord(event: .commit, at: date, commit: Self.newID(), build: Self.build)
        record.composition = composition.id
        record.left = String(commit.leftContext.suffix(Self.maxLeftLength))
        record.reading = reading
        record.target = target
        record.text = commit.text
        record.covered = chosen?.covered ?? reading.count
        record.rank = commit.chosen.map { $0 + 1 }
        record.kind = chosen?.kind ?? .reading
        record.candidates = Array(candidates.prefix(Self.maxCandidates))
        record.engine = commit.engine?.id.rawValue
        // Not every engine uses Zenzai, even with the setting on
        if commit.usesZenzai, commit.engine?.usesZenzai ?? true {
            record.model = ZenzaiModel.url?.deletingPathExtension().lastPathComponent
        }
        if let previous, previous.deleted > 0, date.timeIntervalSince(previous.at) <= Self.deletionWindow {
            record.retypes = previous.id
        }
        last = (record.commit, commit.text, date, 0)
        write(record)
    }

    func willDelete(toLineStart: Bool, textBefore: String) {
        guard var commit = last, !isPaused() else { return }
        let date = now()
        let left = commit.text.count - commit.deleted
        // Still deleting this commit's text? While the key repeats, iOS can be a few characters behind with the text
        guard left > 0, date.timeIntervalSince(commit.at) <= Self.deletionWindow,
              (left...commit.text.count).contains(where: { textBefore.hasSuffix(commit.text.prefix($0)) })
        else { return }
        commit.deleted = toLineStart ? commit.text.count : commit.deleted + 1
        last = commit
        var record = InputRecord(event: .delete, at: date, commit: commit.id, build: Self.build)
        record.deleted = commit.deleted
        write(record)
    }

    /// Used only on the converter queue
    private var times = ConversionTimes()

    func didConvert(time: TimeInterval, engine: EngineID) {
        if let line = times.add(time, engine: engine) {
            KeyboardLog.add(line)
        }
    }

    /// Wait until everything is written (for tests)
    func flush() {
        queue.sync {}
    }

    private func write(_ record: InputRecord) {
        queue.async { [self] in
            do {
                try store.append(record)
                failed = false
            } catch {
                // Said once, not for every commit: without Full Access it fails every time
                if !failed {
                    KeyboardLog.add("入力を記録できなかった（\((error as NSError).code)）")
                }
                failed = true
            }
        }
    }

    private static func newID() -> String { String(UUID().uuidString.prefix(13)) }

    private static func kind(_ kind: ConversionCandidate.Kind) -> InputRecord.Kind {
        switch kind {
        case .conversion: .conversion
        case .prediction: .prediction
        case .correction: .correction
        case .reading: .reading
        case .added: .added
        }
    }
}
