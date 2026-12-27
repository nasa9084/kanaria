import Conversion
import SwiftUI

/// An app for testing Kanaria's own screens (not distributed).
/// It shows the same screen as Kanaria (KeyboardApp), without the keyboard extension and its conversion engine
@main
struct AppTestHostApp: App {
    private let environment = ProcessInfo.processInfo.environment
    // UNLOCKED=1: with the paid features bought.
    // Only made for the screen that uses it: in unit tests the app must not ask StoreKit anything before PurchaseTests
    // has set up its local App Store
    @State private var purchases = ProcessInfo.processInfo.environment["CAPSULET"] == "keyboard"
        ? PurchaseStore(alwaysUnlocked: ProcessInfo.processInfo.environment["UNLOCKED"] == "1") : nil

    init() {
        // Before building the screen, delete the data saved by the previous test and put in the data the UI test passed
        AppTestSetup.apply(ProcessInfo.processInfo.environment)
    }

    var body: some Scene {
        WindowGroup {
            // CAPSULET=keyboard: show the keyboard app's screen (shows nothing for unit tests).
            // The variable name is kept from Capsulets so the UI tests did not have to change
            if environment["CAPSULET"] == "keyboard" {
                // DEVICE_MODEL: the model identifier to show the settings for (default: the simulator's)
                KeyboardGuideView(deviceModel: environment["DEVICE_MODEL"] ?? DeviceModel.identifier)
                    .environment(purchases)
                    .modifier(FakeOpenURL(result: environment["OPEN_URL"]))
            } else if environment["CAPSULET"] == "data-copy" {
                // Kanaria Dev's screen
                DataCopyView(copy: AppTestSetup.dataCopy())
            } else if environment["CAPSULET"] == "input-record" {
                InputRecordView(store: AppTestSetup.inputRecords())
            } else if environment["CAPSULET"] == "syrinx-lookup" {
                // READING: what is typed from the start
                SyrinxLookupView(learning: nil, reading: environment["READING"] ?? "")
            } else {
                Text("AppTestHost")
            }
        }
    }
}

/// OPEN_URL=opened or failed: links do not leave the app, and report that they were opened or not
private struct FakeOpenURL: ViewModifier {
    let result: String?

    func body(content: Content) -> some View {
        if let result {
            content.environment(\.openURL, OpenURLAction { _ in result == "opened" ? .handled : .discarded })
        } else {
            content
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

    /// Kanaria Dev's record with two commits in it
    static func inputRecords() -> InputRecordStore {
        let store = InputRecordStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent("AppTestHost-InputRecords"))
        try? FileManager.default.removeItem(at: store.folder)
        InputRecordStore.isPaused = false
        for (index, (reading, text)) in [("きょう", "今日"), ("かんじ", "漢字")].enumerated() {
            var record = InputRecord(event: .commit, at: Date(), commit: "\(index)", build: "1.0 (1)")
            record.reading = reading
            record.target = reading
            record.text = text
            record.rank = 1
            record.engine = "azooKey"
            try? store.append(record)
        }
        return store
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
            UserDefaults.standard.removeObject(forKey: WhatsNew.seenVersionKey)
        }
        // WHATS_NEW_SEEN: the version used before this one, to introduce the new features as after an update
        if let version = environment["WHATS_NEW_SEEN"] {
            WhatsNew.markSeen(current: version)
        }
        // SNIPPETS: snippets (separated by |)
        if let snippets = environment["SNIPPETS"] {
            SnippetStore.save(snippets.split(separator: "|").map { Snippet(text: String($0)) })
        }
        // SYSTEM_DICTIONARY: words of iOS's user dictionary, as the keyboard saves them (same format as USER_DICTIONARY)
        if let words = environment["SYSTEM_DICTIONARY"] {
            SystemUserDictionaryStore.save(words.split(separator: "|").compactMap { pair in
                let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
                return parts.count == 2 ? UserDictionaryEntry(word: parts[0], reading: parts[1]) : nil
            })
        }
        // USER_DICTIONARY: user dictionary words ("written form=reading", separated by |)
        if let words = environment["USER_DICTIONARY"] {
            UserDictionaryStore.save(words.split(separator: "|").compactMap { pair in
                let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
                return parts.count == 2 ? UserDictionaryEntry(word: parts[0], reading: parts[1]) : nil
            })
        }
        // EMOJI_ALIASES: the user's own names for emoji ("name=emoji", separated by |)
        if let aliases = environment["EMOJI_ALIASES"] {
            EmojiAliasStore.save(aliases.split(separator: "|").compactMap { pair in
                let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
                return parts.count == 2 ? EmojiAlias(name: parts[0], emoji: parts[1]) : nil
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
