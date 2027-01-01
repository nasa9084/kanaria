import Conversion
import Foundation
import UIKit

/// Kanaria Dev's keyboard: the same as Kanaria's, with a record of what is typed, a copy of what Syrinx learned for the app,
/// and a check of what is on screen (KeyboardSelfCheck)
final class DevKeyboardViewController: KeyboardViewController {
    private static let recorder = InputRecordStore.own.map { InputRecorder(store: $0) }

    override func viewDidLoad() {
        KeyboardState.conversionObserver = Self.recorder
        KeyboardState.makeLetterInput = RomajiLetterInput.makeIfOn
        KeyboardState.boardOrder = { RomajiSetting.boardOrder }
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

    // MARK: - The check

    private var selfCheck = KeyboardSelfCheck()
    private var isCheckPlanned = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        selfCheck.keyboardShown()
        planCheck()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // In split view it may stay on screen
        planCheck()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        planCheck()
    }

    override func textDidChange(_ textInput: (any UITextInput)?) {
        super.textDidChange(textInput)
        planCheck()
    }

    private func planCheck() {
        guard !isCheckPlanned else { return }
        isCheckPlanned = true
        DispatchQueue.main.asyncAfter(deadline: .now() + KeyboardSelfCheck.wait) { [weak self] in
            self?.isCheckPlanned = false
            self?.check()
        }
    }

    private func check() {
        guard let snapshot else { return }
        let result = selfCheck.look(at: snapshot)
        for problem in result.problems {
            let text = KeyboardSelfCheck.describe(problem, snapshot)
            KeyboardLog.add("⚠️ 自己点検: \(text)")
            Self.recorder?.note(problem: text)
        }
        if result.looksAgain { planCheck() }
    }

    private static let copyQueue = DispatchQueue(label: "tech.web-apps.kanaria-dev.syrinx-learning", qos: .userInitiated)
}

/// Writes each commit, and whether it was deleted right away, to InputRecordStore
final class InputRecorder: ConversionObserver {
    static let maxCandidates = 10
    static let maxLeftLength = 200

    private let store: InputRecordStore
    private let isPaused: () -> Bool
    private let now: () -> Date
    private let queue = DispatchQueue(label: "tech.web-apps.kanaria-dev.input-records", qos: .utility)
    private var failed = false

    private var composition = (number: 0, id: "")
    /// The last commit, while it may still be deleted
    private var last: (id: String, commit: RecentCommit)?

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
        let target = commit.composing.textToConvert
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
        if let model = commit.zenzaiModel, model.url != nil, commit.engine?.usesZenzai ?? true {
            record.model = model.rawValue
        }
        if let previous, previous.commit.deleted > 0, date.timeIntervalSince(previous.commit.date) <= RecentCommit.deletionWindow {
            record.retypes = previous.id
        }
        last = (record.commit, RecentCommit(text: commit.text, date: date))
        write(record)
    }

    func willDelete(toLineStart: Bool, textBefore: String) {
        guard let (id, before) = last, !isPaused() else { return }
        var commit = before
        let date = now()
        guard commit.noteDeletion(toLineStart: toLineStart, textBefore: textBefore, at: date) else { return }
        last = (id, commit)
        var record = InputRecord(event: .delete, at: date, commit: id, build: Self.build)
        record.deleted = commit.deleted
        write(record)
    }

    /// How much of the keyboard's log to keep with a problem
    static let problemLogLines = 40

    /// Something wrong with what is on screen (KeyboardSelfCheck), with what the keyboard did just before
    func note(problem: String) {
        guard !isPaused() else { return }
        let date = now()
        queue.async { [self] in
            KeyboardLog.flush()
            var record = InputRecord(event: .problem, at: date, commit: Self.newID(), build: Self.build)
            record.problem = problem
            record.log = KeyboardLog.load().prefix(Self.problemLogLines).reversed().map(\.line)
            write(record)
        }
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
