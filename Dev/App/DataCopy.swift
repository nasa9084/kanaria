import Foundation

/// Copies what the user has built up (conversion learning, settings, snippets, user dictionary) between Kanaria and
/// Kanaria Dev, in either direction. The destination ends up the same as the source; what it had is kept, once per
/// direction, so the copy can be undone.
///
/// Settings, snippets and words are in the App Groups, which this app can read and write (it belongs to both).
/// Learning is inside each keyboard, so each keyboard has to be opened once along the way (LearningTransfer)
@MainActor
final class DataCopy: ObservableObject {
    enum Direction: String, Codable, CaseIterable, Identifiable {
        case fromKanaria, toKanaria

        var id: String { rawValue }
        var sourceName: String { self == .fromKanaria ? "Kanaria" : "Kanaria Dev" }
        var destinationName: String { self == .fromKanaria ? "Kanaria Dev" : "Kanaria" }
    }

    enum Step: Codable, Equatable {
        /// Waiting for the source's keyboard to put out its learning
        case waitingForSource(Direction, request: Double)
        /// Everything is in place except the learning, which the destination's keyboard takes when it appears
        case waitingForDestination(Direction, request: Double)
        /// Undone, except for the learning, which the destination's keyboard puts back when it appears
        case waitingForUndo(Direction, request: Double)

        var direction: Direction {
            switch self {
            case .waitingForSource(let direction, _), .waitingForDestination(let direction, _), .waitingForUndo(let direction, _): direction
            }
        }
    }

    /// What is needed to undo a copy. The settings are kept in a file next to it
    struct Undo: Codable, Equatable {
        var copiedAt: Date
        /// The request that replaced the learning
        var replaceRequest: Double
    }

    enum Message: Equatable {
        case copied(Direction), undone(Direction), failed(String)

        var text: String {
            switch self {
            case .copied(let direction): "\(direction.sourceName)から\(direction.destinationName)へコピーしました。"
            case .undone(let direction): "\(direction.destinationName)を、コピーする前に戻しました。"
            case .failed(let reason): "コピーできませんでした。\(reason)"
            }
        }
    }

    @Published private(set) var step: Step?
    @Published private(set) var undos: [Direction: Undo]
    @Published private(set) var message: Message?

    private let kanaria: LearningTransfer
    private let dev: LearningTransfer
    private static let stepKey = "dev.copy.step"
    private static let undosKey = "dev.copy.undos"

    init(kanaria: LearningTransfer, dev: LearningTransfer) {
        self.kanaria = kanaria
        self.dev = dev
        step = Self.read(Self.stepKey, dev.defaults)
        undos = Self.read(Self.undosKey, dev.defaults) ?? [:]
    }

    /// nil if this build is not in both App Groups
    convenience init?() {
        guard let kanaria = LearningTransfer(groupID: AppGroup.groupID(forBundleID: AppGroup.baseBundleID)),
              let dev = LearningTransfer.own
        else { return nil }
        self.init(kanaria: kanaria, dev: dev)
    }

    private func source(_ direction: Direction) -> LearningTransfer { direction == .fromKanaria ? kanaria : dev }
    private func destination(_ direction: Direction) -> LearningTransfer { direction == .fromKanaria ? dev : kanaria }

    // MARK: - Steps

    func start(_ direction: Direction) {
        guard step == nil else { return }
        let source = source(direction)
        // One request at a time: asking now would drop an earlier copy's learning that the source has not taken yet
        if let request = source.request, request.action != .copyOut, source.result?.time != request.time {
            message = .failed("前のコピーの学習データが、まだ\(direction.sourceName)に入っていません。\(direction.sourceName)のキーボードを1回開いてから、もう一度試してください。")
            return
        }
        message = nil
        setStep(.waitingForSource(direction, request: source.ask(.copyOut)))
    }

    /// Move on if the keyboard being waited for has answered (called repeatedly while the screen is shown)
    func proceed() {
        switch step {
        case nil:
            break
        case .waitingForSource(let direction, let request):
            guard let result = source(direction).result, result.time == request else { return }
            guard result.succeeded else { return fail("\(direction.sourceName)の学習データを写せませんでした。") }
            do {
                try handOver(direction)
            } catch {
                fail(error.localizedDescription)
            }
        case .waitingForDestination(let direction, let request):
            guard let result = destination(direction).result, result.time == request else { return }
            finish(result.succeeded ? .copied(direction) : .failed("設定・定型文・単語は写しましたが、学習データを\(direction.destinationName)に入れられませんでした。"))
        case .waitingForUndo(let direction, let request):
            guard let result = destination(direction).result, result.time == request else { return }
            finish(result.succeeded ? .undone(direction) : .failed("設定・定型文・単語は戻しましたが、学習データを戻せませんでした。"))
        }
    }

    /// Stop waiting. Before the source answers, nothing has changed yet. After that, the rest is up to the destination's
    /// keyboard, which does it whether or not this screen waits (without Full Access it cannot tell that it did)
    func stopWaiting() {
        if case .waitingForSource(let direction, _) = step {
            source(direction).cancel()
        }
        setStep(nil)
    }

    func undo(_ direction: Direction) {
        guard let undo = undos[direction] else { return }
        if case .waitingForSource = step { return }
        guard let values = Self.readSettings(from: settingsFile(direction)) else {
            message = .failed("控えを読めませんでした。")
            return
        }
        let destination = destination(direction)
        destination.cancel()
        Self.replaceSettings(in: destination.defaults, with: values)
        // Does nothing if the keyboard had not taken the learning yet
        let request = destination.ask(.putBack, undoing: undo.replaceRequest)
        undos[direction] = nil
        Self.write(undos, Self.undosKey, dev.defaults)
        try? FileManager.default.removeItem(at: settingsFile(direction))
        message = nil
        setStep(.waitingForUndo(direction, request: request))
    }

    /// The source's learning is out: keep the destination's settings, then put everything in the destination
    private func handOver(_ direction: Direction) throws {
        let source = source(direction)
        let destination = destination(direction)
        try Self.settings(in: destination.defaults).write(to: settingsFile(direction))
        try source.outgoing.copy(to: destination.incoming)
        source.cancel()
        Self.replaceSettings(in: destination.defaults, with: Self.settings(in: source.defaults).values)
        let request = destination.ask(.replace)
        undos[direction] = Undo(copiedAt: Date(), replaceRequest: request)
        Self.write(undos, Self.undosKey, dev.defaults)
        setStep(.waitingForDestination(direction, request: request))
    }

    private func fail(_ reason: String) {
        if let step {
            source(step.direction).cancel()
        }
        finish(.failed(reason))
    }

    private func finish(_ message: Message) {
        self.message = message
        setStep(nil)
    }

    private func setStep(_ step: Step?) {
        self.step = step
        Self.write(step, Self.stepKey, dev.defaults)
    }

    // MARK: - Settings, snippets and words

    /// The user's own values in an App Group: everything under "keyboard." except the log's state and the markers of the
    /// procedures between an app and its keyboard
    struct Settings {
        var values: [String: Any]

        func write(to file: URL) throws {
            let data = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
            try data.write(to: file, options: .atomic)
        }
    }

    static func isSetting(_ key: String) -> Bool {
        key.hasPrefix("keyboard.")
            && !["keyboard.log.", "keyboard.learningReset", LearningTransfer.keyPrefix].contains { key.hasPrefix($0) }
    }

    static func settings(in defaults: UserDefaults) -> Settings {
        Settings(values: defaults.dictionaryRepresentation().filter { isSetting($0.key) })
    }

    static func replaceSettings(in defaults: UserDefaults, with values: [String: Any]) {
        for key in settings(in: defaults).values.keys where values[key] == nil {
            defaults.removeObject(forKey: key)
        }
        for (key, value) in values {
            defaults.set(value, forKey: key)
        }
    }

    private static func readSettings(from file: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
    }

    private func settingsFile(_ direction: Direction) -> URL {
        dev.container.appendingPathComponent("settings-before-\(direction.rawValue).plist")
    }

    // MARK: - Progress, kept across launches

    private static func read<T: Decodable>(_ key: String, _ defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private static func write<T: Encodable>(_ value: T?, _ key: String, _ defaults: UserDefaults) {
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}
