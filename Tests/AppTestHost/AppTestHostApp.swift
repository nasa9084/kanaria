import SwiftUI

/// An app for testing Kanaria's own screens (not distributed).
/// It shows the same screen as Kanaria (KeyboardApp), without the keyboard extension and its conversion engine
@main
struct AppTestHostApp: App {
    private let environment = ProcessInfo.processInfo.environment

    init() {
        // Before building the screen, delete the data saved by the previous test and put in the data the UI test passed
        AppTestSetup.apply(ProcessInfo.processInfo.environment)
    }

    var body: some Scene {
        WindowGroup {
            // CAPSULET=keyboard: show the keyboard app's screen (shows nothing for unit tests).
            // The variable name is kept from Capsulets so the UI tests did not have to change
            if environment["CAPSULET"] == "keyboard" {
                KeyboardGuideView()
            } else if environment["CAPSULET"] == "data-copy" {
                // Kanaria Dev's screen
                DataCopyView(copy: AppTestSetup.dataCopy())
            } else {
                Text("AppTestHost")
            }
        }
    }
}

/// Settings passed from the UI test at launch (environment variables)
enum AppTestSetup {
    /// Kanaria Dev's copy, with empty folders and settings standing in for the two apps
    @MainActor
    static func dataCopy() -> DataCopy {
        func side(_ name: String) -> LearningTransfer {
            let suite = "AppTestHost-\(name)"
            UserDefaults.standard.removePersistentDomain(forName: suite)
            let container = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
            return LearningTransfer(defaults: UserDefaults(suiteName: suite)!, container: container)
        }
        return DataCopy(kanaria: side("kanaria"), dev: side("dev"))
    }

    static func apply(_ environment: [String: String]) {
        // When KEEP_DATA=1, keep what was saved by the previous launch (to check that it was saved)
        if environment["KEEP_DATA"] != "1" {
            let defaults = AppGroup.defaults
            for key in defaults.dictionaryRepresentation().keys
            where key.hasPrefix("keyboard.") {
                defaults.removeObject(forKey: key)
            }
            KeyboardLog.clear()
        }
        // SNIPPETS: snippets (separated by |)
        if let snippets = environment["SNIPPETS"] {
            SnippetStore.save(snippets.split(separator: "|").map { Snippet(text: String($0)) })
        }
        // USER_DICTIONARY: user dictionary words ("written form=reading", separated by |)
        if let words = environment["USER_DICTIONARY"] {
            UserDictionaryStore.save(words.split(separator: "|").compactMap { pair in
                let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
                return parts.count == 2 ? UserDictionaryEntry(word: parts[0], reading: parts[1]) : nil
            })
        }
        // LOG_LINES: lines to write into the keyboard log beforehand (separated by |)
        if let lines = environment["LOG_LINES"] {
            for line in lines.split(separator: "|") {
                KeyboardLog.add(String(line))
            }
            KeyboardLog.flush()
        }
    }
}
