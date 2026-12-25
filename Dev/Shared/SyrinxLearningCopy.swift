import Foundation

/// A copy of what Syrinx learned, for the app's screen that looks up candidates (the learning itself is inside the
/// keyboard, where the app cannot reach it). The keyboard writes it each time it appears (needs Full Access).
/// Nothing goes the other way, so whatever the screen does, the learning stays as it is.
/// It holds what the user typed: it is not in the device's backups
struct SyrinxLearningCopy: Sendable {
    let folder: URL

    static var own: SyrinxLearningCopy? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
            .map { SyrinxLearningCopy(folder: $0.appendingPathComponent("SyrinxLearning", isDirectory: true)) }
    }

    var file: URL { folder.appendingPathComponent("history.json") }

    /// When the keyboard wrote it (nil: never, or there was nothing learned)
    var date: Date? {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }

    /// Make this the same as the keyboard's file, which does not exist while nothing is learned
    func update(from source: URL) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: source.path) else {
            if fileManager.fileExists(atPath: file.path) { try fileManager.removeItem(at: file) }
            return
        }
        if !fileManager.fileExists(atPath: folder.path) {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            var folder = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        }
        try Data(contentsOf: source).write(to: file, options: .atomic)
    }
}
