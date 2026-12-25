import Cocoa
import Composition
import Conversion
import SyrinxConversion

/// What all the input controllers share: there is one of those for each text field in use
final class InputServices {
    static let shared = InputServices()

    let converter: SyrinxConverter
    let preferences = Preferences()
    let words: WordStore
    let candidatePanel = CandidatePanel()
    /// What the converter has now
    private var entries: [UserDictionaryEntry] = []

    private init() {
        guard let dictionaryURL = Bundle.main.url(forResource: "mozc", withExtension: "syrinxdict") else {
            fatalError("no dictionary in the application")
        }
        let directory = URL.applicationSupportDirectory.appending(path: "Kanaria")
        words = WordStore(url: directory.appending(path: "words.json"))
        do {
            converter = try SyrinxConverter(dictionaryURL: dictionaryURL, historyURL: directory.appending(path: "syrinxHistory.json"))
        } catch {
            fatalError("cannot read the dictionary: \(error)")
        }
        updateUserDictionary()
    }

    /// Bring the converter up to date with the words. Changing them makes it start over, so only when they did change
    func updateUserDictionary() {
        var entries = words.entries
        if preferences.usesTextReplacements { entries += TextReplacements.entries }
        guard entries != self.entries else { return }
        self.entries = entries
        converter.setUserDictionary(entries)
    }
}

/// The text replacements in System Settings, shared with the iPhone's user dictionary
enum TextReplacements {
    static var entries: [UserDictionaryEntry] {
        NSSpellChecker.shared.userReplacementsDictionary.sorted { $0.key < $1.key }.compactMap { replaced, text in
            let reading = KanaReading.normalized(replaced)
            guard !reading.isEmpty, reading.unicodeScalars.allSatisfy(KanaReading.isReadingCharacter) else { return nil }
            // The same id each time, so that nothing looks changed
            return UserDictionaryEntry(id: noID, word: text, reading: reading, partOfSpeech: .shortcut)
        }
    }

    private static let noID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
}
