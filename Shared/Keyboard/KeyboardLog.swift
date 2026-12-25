import Foundation
#if DEBUG && canImport(os)
import os
#endif

/// A record of what the keyboard did. The keyboard extension writes it, and the app's "Keyboard log" reads it.
/// It lives in a file in the App Group, so the keyboard side can write only when Full Access is on
enum KeyboardLog {
    struct Entry: Identifiable {
        let id = UUID()
        let line: String

        /// Which kind of record this line is (read back from its tag; lines without a tag are .general)
        var category: Category {
            Category.allCases.first { category in
                category.tag.map { line.contains(" [\($0)] ") } ?? false
            } ?? .general
        }

        var isWarning: Bool { line.contains("⚠️") }

        /// When the line was written (read back from its head; nil if it cannot be read)
        func date(now: Date = Date()) -> Date? {
            KeyboardLog.date(ofLine: line, now: now)
        }
    }

    /// Kinds of records. .general is always written; the others are detailed records used only while investigating
    /// something, written only while turned on in the app (they are many, and make the log too long to paste)
    enum Category: String, CaseIterable, Identifiable {
        /// Starting, showing and closing, memory, the conversion engine
        case general
        /// Each touch of a key (cancelled by iOS, carried over, the per-session count)
        case keyTouch
        /// Each touch of the candidate bar
        case candidateBar
        /// Details of conversion (Zenzai's first candidate not matching the reading)
        case conversion

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: "動作"
            case .keyTouch: "キーのタッチ"
            case .candidateBar: "候補の欄のタッチ"
            case .conversion: "変換の詳細"
            }
        }

        /// The tag written in the line (none for .general)
        var tag: String? {
            switch self {
            case .general: nil
            case .keyTouch: "タッチ"
            case .candidateBar: "候補の欄"
            case .conversion: "変換"
            }
        }

        var isOptional: Bool { self != .general }

        /// Whether it is written before the user changes the setting. Only the general lines are; the detailed kinds
        /// are turned on in the app when something needs looking into
        var isRecordedByDefault: Bool { self == .general }

        fileprivate var defaultsKey: String { "keyboard.log.record.\(rawValue)" }
    }

    /// Whether lines of this kind are written. Detailed kinds are off until turned on in the app
    static func isRecording(_ category: Category) -> Bool {
        guard category.isOptional else { return true }
        guard AppGroup.defaults.object(forKey: category.defaultsKey) != nil else { return category.isRecordedByDefault }
        return AppGroup.defaults.bool(forKey: category.defaultsKey)
    }

    static func setRecording(_ category: Category, _ isOn: Bool) {
        guard category.isOptional else { return }
        AppGroup.defaults.set(isOn, forKey: category.defaultsKey)
    }

    private static let maxLines = 2000
    #if DEBUG && canImport(os)
    private static let debugLogger = Logger(subsystem: "tech.web-apps.kanaria", category: "KeyboardLog")
    #endif
    private static let queue = DispatchQueue(label: "tech.web-apps.kanaria.keyboard-log")
    private static let sessionKey = "keyboard.log.sessionOpen"

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)?
            .appendingPathComponent("keyboard-log.txt")
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "MM/dd HH:mm:ss.SSS"
        return formatter
    }()

    /// Append one line. Time and memory usage are added at the front
    static func add(_ message: @autoclosure () -> String) {
        add(.general, message())
    }

    /// Append one line of a kind. A detailed kind is written to the file only while it is turned on
    static func add(_ category: Category, _ message: @autoclosure () -> String) {
        let recording = isRecording(category)
        #if !DEBUG
        guard recording else { return }
        #endif
        let tag = category.tag.map { "[\($0)] " } ?? ""
        let line = "\(formatter.string(from: Date())) [\(memoryText())] \(tag)\(message())"
        #if DEBUG
        // Also to the system log, so CI can read it from the simulator (the App Group file needs Full Access).
        // Every kind goes here, turned on or not
        #if canImport(os)
        debugLogger.log("KeyboardLog \(line, privacy: .public)")
        #endif
        guard recording else { return }
        #endif
        queue.async {
            guard let url = fileURL else { return }
            var lines = (try? String(contentsOf: url, encoding: .utf8))?
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map(String.init) ?? []
            lines.append(line)
            if lines.count > maxLines {
                lines.removeFirst(lines.count - maxLines)
            }
            try? (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// Wait until the log being written finishes (use before terminating the keyboard)
    static func flush() {
        queue.sync {}
    }

    // MARK: - Record of whether the process was killed while displayed
    //
    // While the keyboard is shown, iOS creates a new screen while leaving the old one (controller) in place,
    // so judging by "did the previous screen end" makes it look as if even a process was killed within the same process (a false alarm in an earlier version).
    // So write a "this process is displayed" marker only while the keyboard is shown, and erase it once all are closed.
    // If, when a new process starts, another process's marker is left, that process ended while displayed (was killed).
    // iOS ending a process after closing is normal, so that is not reported

    /// This process's marker (differs per process)
    private static let processToken = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString.prefix(8))"
    private static let visibleKey = "keyboard.log.visibleProcess"
    private static var processChecked = false

    /// Call when the keyboard is loaded. If this is the first in this process, check whether the previous process ended while displayed
    static func sessionStarted() {
        guard !processChecked else { return }
        processChecked = true
        let defaults = AppGroup.defaults
        // Do not use markers from earlier versions
        defaults.removeObject(forKey: sessionKey)
        add("新しいプロセスで起動")
        if let previous = defaults.string(forKey: visibleKey), previous != processToken {
            add("⚠️ 前のキーボードのプロセスは、表示している間に終わっていた（メモリ不足などで iOS に止められた可能性）")
        }
        defaults.removeObject(forKey: visibleKey)
    }

    /// Call when the keyboard is shown
    static func keyboardShown() {
        AppGroup.defaults.set(processToken, forKey: visibleKey)
    }

    /// Call when the keyboard is closed or terminated. When no keyboard is displayed anymore, erase the marker
    static func sessionEnded(visibleCount: Int = 0) {
        guard visibleCount == 0 else { return }
        AppGroup.defaults.removeObject(forKey: visibleKey)
    }

    /// Newest first
    static func load() -> [Entry] {
        guard let url = fileURL, let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").reversed().map { Entry(line: String($0)) }
    }

    /// Lines to paste or share, oldest first, as they are in the file
    static func text(of entries: [Entry]) -> String {
        entries.reversed().map(\.line).joined(separator: "\n") + (entries.isEmpty ? "" : "\n")
    }

    /// Read the time at the head of a line. The line has no year, so take the year that puts it not in the future
    static func date(ofLine line: String, now: Date = Date()) -> Date? {
        let head = line.prefix(18)
        guard head.count == 18 else { return nil }
        let year = Calendar(identifier: .gregorian).component(.year, from: now)
        for candidate in [year, year - 1] {
            if let date = yearFormatter.date(from: "\(candidate)/\(head)"), date <= now.addingTimeInterval(60) {
                return date
            }
        }
        return nil
    }

    private static let yearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy/MM/dd HH:mm:ss.SSS"
        return formatter
    }()

    static func text() -> String {
        guard let url = fileURL else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    static func clear() {
        queue.sync {
            guard let url = fileURL else { return }
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Current memory usage (MB). iOS kills a keyboard extension once it exceeds a few tens of MB
    static func memoryText() -> String {
        guard let mb = memoryMB() else { return "?MB" }
        return String(format: "%.0fMB", mb)
    }

    static func memoryMB() -> Double? {
        #if canImport(Darwin)
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Double(info.phys_footprint) / 1_048_576
        #else
        // The unit tests on Linux (Tests/Linux)
        return nil
        #endif
    }
}
