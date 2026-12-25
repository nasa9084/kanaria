#if DEBUG
import Conversion
import Foundation

/// Made-up snippets and words for the App Store screenshots (Tests/Screenshots). Debug builds only:
/// launching with `-KanariaDemoData` replaces the saved snippets and user dictionary
enum DemoData {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-KanariaDemoData") }

    static func install() {
        SnippetStore.save([
            "いつもお世話になっております。",
            "よろしくお願いいたします。",
            "今から帰ります",
            "少し遅れます。先に始めていてください。",
            "nasa9084@example.com",
        ].map { Snippet(text: $0) })
        UserDictionaryStore.save([
            UserDictionaryEntry(word: "Kanaria", reading: "かなりあ"),
            UserDictionaryEntry(word: "札幌駅北口", reading: "さっぽろえききたぐち"),
        ])
    }
}
#endif
