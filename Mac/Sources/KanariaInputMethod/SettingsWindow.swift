import Cocoa
import Composition
import Conversion
import SwiftUI

/// The settings, opened from the input menu
final class SettingsWindow {
    static let shared = SettingsWindow()

    enum Pane: Hashable {
        case typing, words, about
    }

    private final class Selection: ObservableObject {
        @Published var pane = Pane.typing
    }

    private let selection = Selection()
    private lazy var window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: Content(selection: selection)))
        window.title = "Kanariaの設定"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 520, height: 560))
        window.center()
        return window
    }()

    func show(_ pane: Pane) {
        selection.pane = pane
        // An input method is never the active application by itself
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private struct Content: View {
        @ObservedObject var selection: Selection

        var body: some View {
            TabView(selection: $selection.pane) {
                TypingPane(preferences: InputServices.shared.preferences).tabItem { Text("入力") }.tag(Pane.typing)
                WordsPane(words: InputServices.shared.words, preferences: InputServices.shared.preferences)
                    .tabItem { Text("単語の登録") }.tag(Pane.words)
                AboutPane().tabItem { Text("Kanariaについて") }.tag(Pane.about)
            }
            .padding()
            .frame(minWidth: 480, minHeight: 420)
        }
    }
}

private struct TypingPane: View {
    @ObservedObject var preferences: Preferences
    @State private var asksToReset = false

    var body: some View {
        Form {
            Section("変換") {
                Toggle(isOn: $preferences.composition.convertsWhileTyping) {
                    Text("ライブ変換")
                    Text("スペースキーを押さなくても、打っている間に変換します。")
                }
                Toggle(isOn: $preferences.composition.predicts) {
                    Text("予測変換")
                    Text("打ちかけの読みから、続きの語を候補に出します。Tabキーで選びます。")
                }
            }
            Section("文字") {
                Picker("読点", selection: $preferences.composition.comma) {
                    ForEach(CompositionSettings.Comma.allCases, id: \.self) { Text($0.rawValue) }
                }
                Picker("句点", selection: $preferences.composition.period) {
                    ForEach(CompositionSettings.Period.allCases, id: \.self) { Text($0.rawValue) }
                }
                Toggle("数字を全角で入力", isOn: $preferences.composition.usesFullWidthDigits)
                Toggle("記号を全角で入力", isOn: $preferences.composition.usesFullWidthSymbols)
                Toggle(isOn: $preferences.composition.usesFullWidthSpace) {
                    Text("スペースを全角で入力")
                    Text("Shiftキーを押しながらだと、もう一方の幅になります。")
                }
            }
            Section("学習") {
                Toggle(isOn: $preferences.composition.learns) {
                    Text("選んだ変換を覚える")
                    Text("覚えた内容はこのMacの中だけに保存します。")
                }
                Button("学習をリセット…", role: .destructive) { asksToReset = true }
                    .confirmationDialog("覚えた変換をすべて消しますか？", isPresented: $asksToReset) {
                        Button("リセット", role: .destructive) { InputServices.shared.converter.resetLearning() }
                    } message: {
                        Text("登録した単語は消えません。")
                    }
            }
        }
        .formStyle(.grouped)
    }
}

private struct WordsPane: View {
    @ObservedObject var words: WordStore
    @ObservedObject var preferences: Preferences
    @State private var word = ""
    @State private var reading = ""
    @State private var partOfSpeech = PartOfSpeech.noun
    @State private var selected = Set<UserDictionaryEntry.ID>()

    private var entry: UserDictionaryEntry? {
        let word = word.trimmingCharacters(in: .whitespacesAndNewlines)
        let reading = KanaReading.normalized(reading)
        guard !word.isEmpty, !reading.isEmpty, reading.unicodeScalars.allSatisfy(KanaReading.isReadingCharacter),
            partOfSpeech.accepts(word: word, reading: reading)
        else { return nil }
        return UserDictionaryEntry(word: word, reading: reading, partOfSpeech: partOfSpeech)
    }

    /// Why the word cannot be added as it is
    private var problem: String? {
        guard !word.isEmpty, !reading.isEmpty, entry == nil else { return nil }
        guard KanaReading.normalized(reading).unicodeScalars.allSatisfy(KanaReading.isReadingCharacter) else {
            return "よみはひらがなで入力してください。"
        }
        if partOfSpeech == .ichidanVerb, PartOfSpeech.godanVerb.accepts(word: word, reading: KanaReading.normalized(reading)) {
            return "一段動詞は「見る」「食べる」のような動詞です。「ググる」などは五段動詞を選んでください。"
        }
        return partOfSpeech == .suppressed ? "よみと同じ文字は抑制できません。" : "動詞と形容詞は、「ググる」「エモい」のように言い切りの形で入力してください。"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Form {
                TextField("単語", text: $word)
                TextField("よみ", text: $reading)
                Picker("品詞", selection: $partOfSpeech) {
                    ForEach(PartOfSpeech.allCases, id: \.self) { Text($0.label) }
                }
                HStack {
                    Button("追加") {
                        guard let entry else { return }
                        words.add(entry)
                        InputServices.shared.updateUserDictionary()
                        word = ""
                        reading = ""
                        partOfSpeech = .noun
                    }
                    .disabled(entry == nil)
                    if let problem = problem ?? words.saveError.map({ "保存できませんでした。\($0)" }) {
                        Text(problem).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            Table(words.entries, selection: $selected) {
                TableColumn("単語", value: \.word)
                TableColumn("よみ", value: \.reading)
                TableColumn("品詞") { Text($0.partOfSpeech.label) }
            }
            .onDeleteCommand(perform: remove)
            HStack {
                Button("削除", action: remove).disabled(selected.isEmpty)
                Spacer()
                Toggle("システム設定の「テキストの置き換え」も使う", isOn: $preferences.usesTextReplacements)
                    .onChange(of: preferences.usesTextReplacements) { InputServices.shared.updateUserDictionary() }
            }
        }
        .padding()
    }

    private func remove() {
        words.remove(selected)
        selected = []
        InputServices.shared.updateUserDictionary()
    }
}

private struct AboutPane: View {
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    /// The licenses of the dictionary, which must go with it
    private static let licenses = Bundle.main.url(forResource: "LICENSE-dictionary", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Kanaria \(Self.version)").font(.title2.bold())
            Text("変換エンジンに自作のSyrinxを使っています。打った文字をMacの外へ送ることはありません。")
            Link("ソースコード（GitHub）", destination: URL(string: "https://github.com/nasa9084/kanaria")!)
            Text("辞書のライセンス").font(.headline)
            ScrollView {
                Text(Self.licenses).font(.caption.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
    }
}

extension PartOfSpeech {
    fileprivate var label: String {
        switch self {
        case .noun: "名詞"
        case .personName: "人名"
        case .placeName: "地名"
        case .godanVerb: "五段動詞"
        case .ichidanVerb: "一段動詞"
        case .adjective: "形容詞"
        case .shortcut: "短縮よみ"
        case .suppressed: "抑制単語"
        }
    }
}
