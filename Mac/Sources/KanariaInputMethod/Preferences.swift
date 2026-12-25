import Composition
import Conversion
import Foundation

/// The settings, saved as they change
final class Preferences: ObservableObject {
    private enum Key {
        static let composition = "composition"
        static let usesTextReplacements = "usesTextReplacements"
    }

    private let defaults = UserDefaults.standard

    @Published var composition: CompositionSettings {
        didSet { defaults.set(try? JSONEncoder().encode(composition), forKey: Key.composition) }
    }
    @Published var usesTextReplacements: Bool {
        didSet { defaults.set(usesTextReplacements, forKey: Key.usesTextReplacements) }
    }

    init() {
        composition = defaults.data(forKey: Key.composition).flatMap { try? JSONDecoder().decode(CompositionSettings.self, from: $0) }
            ?? CompositionSettings()
        usesTextReplacements = defaults.object(forKey: Key.usesTextReplacements) as? Bool ?? true
    }
}

/// The words the user registered, in a file
final class WordStore: ObservableObject {
    private let url: URL
    @Published private(set) var entries: [UserDictionaryEntry]
    /// Why the last change could not be saved
    @Published var saveError: String?

    init(url: URL) {
        self.url = url
        entries = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([UserDictionaryEntry].self, from: $0) } ?? []
    }

    func add(_ entry: UserDictionaryEntry) {
        entries.removeAll { $0.isSameWord(as: entry) }
        entries.append(entry)
        save()
    }

    func remove(_ ids: Set<UserDictionaryEntry.ID>) {
        entries.removeAll { ids.contains($0.id) }
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: url, options: .atomic)
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }
}
