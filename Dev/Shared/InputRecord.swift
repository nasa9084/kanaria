import Foundation

/// One line of the record of what was typed, kept to measure and tune the conversion (docs/kanaria-dev.md has the format)
struct InputRecord: Codable, Equatable, Identifiable {
    enum Event: String, Codable {
        /// Something was committed
        case commit
        /// The text of a commit is being deleted right after it. One line per press, so the last one has the total
        case delete
        /// The keyboard found something wrong with what it shows (KeyboardSelfCheck)
        case problem
    }

    enum Kind: String, Codable {
        /// Reads exactly as what was typed
        case conversion
        /// Its reading goes on beyond what was typed
        case prediction
        /// Its reading differs from what was typed (a forgotten dakuten and the like)
        case correction
        /// What was typed, in hiragana as it is
        case reading
        /// Added by the keyboard (half-width katakana)
        case added
    }

    struct Candidate: Codable, Equatable {
        var text: String
        /// How many characters of `target` it covers
        var covered: Int
        var kind: Kind
    }

    var version = 1
    var event: Event
    var at: Date
    /// Identifies the commit. A delete has the ID of the commit it deletes
    var commit: String
    /// The app's version and build number
    var build: String

    // MARK: Commits only

    /// The same for all the parts of one composition
    var composition: String?
    /// The text before the composing text
    var left: String?
    /// All the composing text (hiragana), and the part of it that was being converted (up to the cursor)
    var reading: String?
    var target: String?
    /// What was entered, how many characters of `reading` it covers, and its place among the candidates from 1
    /// (none: committed as typed)
    var text: String?
    var covered: Int?
    var rank: Int?
    var kind: Kind?
    /// The first candidates on screen, in order
    var candidates: [Candidate]?
    /// "azooKey" or "mozc" (none if no candidates had arrived), and the model used with it
    var engine: String?
    var model: String?
    /// The commit that was deleted just before this one was typed
    var retypes: String?

    // MARK: Deletes only

    /// How many characters of the commit have been deleted so far
    var deleted: Int?

    // MARK: Problems only

    var problem: String?
    /// The keyboard's log up to it
    var log: [String]?

    var id: String { "\(commit)-\(event.rawValue)-\(deleted ?? 0)" }
}

/// Where the records are: one file per day (JSON Lines) in Kanaria Dev's App Group. The keyboard appends (needs Full
/// Access), and the app shows, exports and deletes. They never leave the device unless exported, not even in its backups
struct InputRecordStore {
    let folder: URL

    static var own: InputRecordStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
            .map { InputRecordStore(folder: $0.appendingPathComponent("InputRecords", isDirectory: true)) }
    }

    private static let pausedKey = "dev.recording.isPaused"

    static var isPaused: Bool {
        get { AppGroup.defaults.bool(forKey: pausedKey) }
        set { AppGroup.defaults.set(newValue, forKey: pausedKey) }
    }

    // MARK: - Lines

    private static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    static func encode(_ record: InputRecord) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(dateFormat))
        }
        return try encoder.encode(record) + Data("\n".utf8)
    }

    static func decode(_ line: Data) -> InputRecord? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            try Date(decoder.singleValueContainer().decode(String.self), strategy: dateFormat)
        }
        return try? decoder.decode(InputRecord.self, from: line)
    }

    // MARK: - Files

    private static func fileName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date) + ".jsonl"
    }

    func append(_ record: InputRecord) throws {
        if !FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var folder = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        }
        let line = try Self.encode(record)
        let file = folder.appendingPathComponent(Self.fileName(record.at))
        guard let handle = try? FileHandle(forWritingTo: file) else {
            return try line.write(to: file)
        }
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }

    /// Oldest first
    var files: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? [])
            .filter { $0.pathExtension == "jsonl" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// In bytes
    var size: Int {
        files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    /// The files that can have records of a period. The names are local dates, which shift when the time zone changes, so take a day more on each side
    private func files(in period: ClosedRange<Date>) -> [URL] {
        let day: TimeInterval = 24 * 60 * 60
        let first = period.lowerBound == .distantPast ? "" : Self.fileName(period.lowerBound - day)
        let last = period.upperBound == .distantFuture ? "~" : Self.fileName(period.upperBound + day)
        return files.filter { (first...last).contains($0.lastPathComponent) }
    }

    private static func lines(of file: URL) throws -> [Data] {
        try Data(contentsOf: file).split(separator: UInt8(ascii: "\n")).map { Data($0) }
    }

    /// The records of a period as they are in the files, and how many commits there are
    func export(_ period: ClosedRange<Date>) throws -> (data: Data, commits: Int) {
        var data = Data()
        var commits = 0
        for file in files(in: period) {
            for line in try Self.lines(of: file) {
                guard let record = Self.decode(line), period.contains(record.at) else { continue }
                data += line + Data("\n".utf8)
                if record.event == .commit { commits += 1 }
            }
        }
        return (data, commits)
    }

    /// The newest first
    func recent(_ count: Int) -> [InputRecord] {
        var result: [InputRecord] = []
        for file in files.reversed() {
            for line in ((try? Self.lines(of: file)) ?? []).reversed() {
                guard let record = Self.decode(line) else { continue }
                result.append(record)
                if result.count == count { return result }
            }
        }
        return result
    }

    /// The newest first
    func problems(_ count: Int) -> [InputRecord] {
        // Most lines are commits: do not decode them all
        let mark = Data("\"event\":\"problem\"".utf8)
        var result: [InputRecord] = []
        for file in files.reversed() {
            for line in ((try? Self.lines(of: file)) ?? []).reversed() where line.range(of: mark) != nil {
                guard let record = Self.decode(line), record.event == .problem else { continue }
                result.append(record)
                if result.count == count { return result }
            }
        }
        return result
    }

    /// Delete the records of a period (and any line that cannot be read, in the files touched)
    func delete(_ period: ClosedRange<Date>) throws {
        for file in files(in: period) {
            let lines = try Self.lines(of: file)
            let kept = lines.filter { line in Self.decode(line).map { !period.contains($0.at) } ?? false }
            if kept.isEmpty {
                try FileManager.default.removeItem(at: file)
            } else if kept.count < lines.count {
                try Data(kept.joined(separator: [UInt8(ascii: "\n")]) + [UInt8(ascii: "\n")]).write(to: file, options: .atomic)
            }
        }
    }
}
