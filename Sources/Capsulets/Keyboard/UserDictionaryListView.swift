import Conversion
import SwiftUI

/// List, add, edit, and delete user dictionary words (registered words)
struct UserDictionaryListView: View {
    @State private var entries = UserDictionaryStore.load()
    /// The words of iOS's user dictionary (nil when the keyboard has not saved them yet)
    @State private var systemEntries = SystemUserDictionaryStore.load()
    @Environment(\.scenePhase) private var scenePhase
    /// The word being edited (an empty word when adding a new one)
    @State private var editing: EditTarget?

    private struct EditTarget: Identifiable {
        let id = UUID()
        /// The word to edit. nil when adding a new one
        let entry: UserDictionaryEntry?
    }

    var body: some View {
        List {
            Section {
                if entries.isEmpty {
                    Text("登録した単語はありません。右上の＋で追加します。")
                        .foregroundStyle(Color.secondary)
                }
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    Button {
                        editing = EditTarget(entry: entry)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.word)
                                .foregroundStyle(Color.primary)
                            Text(entry.partOfSpeech == .noun ? entry.reading : "\(entry.reading)・\(entry.partOfSpeech.label)")
                                .font(.lineSeed(.footnote))
                                .foregroundStyle(Color.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("user-dictionary-row-\(index)")
                }
                .onDelete { offsets in
                    entries.remove(atOffsets: offsets)
                }
            } footer: {
                Text("よみを打つと、登録した単語が変換の候補に出ます。よみの途中まで打ったときにも、候補に出ることがあります。品詞で「抑制単語」を選ぶと、反対に、その単語を候補に出さないようにできます。\(UserDictionary.maxEntries)語まで登録できます。")
            }
            systemSection
        }
        .navigationTitle("単語の登録")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("追加", systemImage: "plus") {
                    editing = EditTarget(entry: nil)
                }
                .accessibilityIdentifier("user-dictionary-add")
            }
        }
        .sheet(item: $editing) { target in
            UserDictionaryEditor(entry: target.entry, existing: entries) { saved in
                if let index = entries.firstIndex(where: { $0.id == saved.id }) {
                    entries[index] = saved
                } else {
                    entries.append(saved)
                }
            }
        }
        .onChange(of: entries) { _, entries in
            UserDictionaryStore.save(entries)
        }
        .onChange(of: scenePhase) { _, phase in
            // The keyboard may have been shown in another app in the meantime
            if phase == .active {
                systemEntries = SystemUserDictionaryStore.load()
            }
        }
    }

    /// iOS's user dictionary, to see what is already there (read-only)
    private var systemSection: some View {
        Section {
            ForEach(Array((systemEntries ?? []).enumerated()), id: \.element.id) { index, entry in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.word)
                        Text(entry.reading)
                            .font(.lineSeed(.footnote))
                            .foregroundStyle(Color.secondary)
                    }
                    Spacer()
                    if entries.contains(where: { $0.isSameWord(as: entry) }) {
                        Text("上にも登録済み")
                            .font(.lineSeed(.footnote))
                            .foregroundStyle(Color.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("system-dictionary-row-\(index)")
            }
        } header: {
            DescribedSectionHeader {
                Text("iOSのユーザ辞書")
            } description: {
                switch systemEntries?.count {
                case nil:
                    Text("フルアクセスをオンにして\(AppName.current)のキーボードを表示すると、iOSのユーザ辞書の単語がここに出ます。オフのままでも、変換の候補には出ます。")
                case 0:
                    Text("よみがひらがなの単語はありません。")
                default:
                    Text("設定アプリの「ユーザ辞書」の単語も、変換の候補に出ます（追加や編集は設定アプリでします）。ここに出るのは、最後にキーボードを表示したときのものです。")
                }
            }
        }
    }
}

extension PartOfSpeech {
    /// The name shown in the app. 五段 and 一段 are both 動詞: the difference is asked only when the reading leaves it open
    var label: String {
        switch self {
        case .noun: "名詞"
        case .personName: "人名"
        case .placeName: "地名"
        case .godanVerb, .ichidanVerb: "動詞"
        case .adjective: "形容詞"
        case .shortcut: "短縮よみ"
        case .suppressed: "抑制単語"
        }
    }

    /// The choices on the screen (godanVerb stands for both verb classes)
    static let choices = allCases.filter { $0 != .ichidanVerb }
}

/// The screen to enter a word and its reading
struct UserDictionaryEditor: View {
    /// The word to edit. nil when adding a new one
    let entry: UserDictionaryEntry?
    let existing: [UserDictionaryEntry]
    let onSave: (UserDictionaryEntry) -> Void

    @State private var word: String
    @State private var reading: String
    /// One of PartOfSpeech.choices
    @State private var choice: PartOfSpeech
    /// 五段 or 一段 as chosen by the person. nil until then (guessed from the reading)
    @State private var chosenVerbClass: PartOfSpeech?
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Field?

    private enum Field {
        case word
        case reading
    }

    init(entry: UserDictionaryEntry?, existing: [UserDictionaryEntry], onSave: @escaping (UserDictionaryEntry) -> Void) {
        self.entry = entry
        self.existing = existing
        self.onSave = onSave
        _word = State(initialValue: entry?.word ?? "")
        _reading = State(initialValue: entry?.reading ?? "")
        let partOfSpeech = entry?.partOfSpeech ?? .noun
        _choice = State(initialValue: partOfSpeech.isVerb ? .godanVerb : partOfSpeech)
        _chosenVerbClass = State(initialValue: partOfSpeech.isVerb ? partOfSpeech : nil)
    }

    private var normalizedWord: String { UserDictionary.normalizedWord(word) }
    private var normalizedReading: String { UserDictionary.normalizedReading(reading) }

    private var asksVerbClass: Bool {
        choice.isVerb && PartOfSpeech.isVerbClassAmbiguous(reading: normalizedReading)
            && PartOfSpeech.godanVerb.accepts(word: normalizedWord, reading: normalizedReading)
    }

    private var verbClass: PartOfSpeech {
        let guess = PartOfSpeech.verbClass(reading: normalizedReading)
        return PartOfSpeech.isVerbClassAmbiguous(reading: normalizedReading) ? chosenVerbClass ?? guess : guess
    }

    private var partOfSpeech: PartOfSpeech { choice.isVerb ? verbClass : choice }

    /// What registering the word as the chosen part of speech gives
    private var partOfSpeechNote: String {
        let examples = partOfSpeech.examples(word: normalizedWord, reading: normalizedReading)
        if !examples.isEmpty {
            return "「\(examples.joined(separator: "」「"))」なども候補に出ます。"
        }
        switch partOfSpeech {
        case .noun: return "迷ったら名詞のままで使えます。"
        case .personName: return "「さん」「様」などが続く名前です。"
        case .placeName: return "「駅」「市」などが続く地名です。"
        case .godanVerb, .ichidanVerb: return "「ググる」のように、言い切りの形で入れます。「ググった」などの活用した形も候補に出ます。"
        case .adjective: return "「エモい」のように、「い」で終わる形で入れます。「エモかった」などの活用した形も候補に出ます。"
        case .shortcut: return "よみをそのまま打ったときだけ候補に出ます。文の途中では使われません。"
        case .suppressed: return "この単語を候補に出さないようにします。文の途中や予測変換にも出なくなります。「使う」「使った」のように活用する語は、消したい形をそれぞれ登録します。"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("単語") {
                    TextField("例: 札幌市東区", text: $word)
                        .focused($focused, equals: .word)
                        .submitLabel(.next)
                        .onSubmit { focused = .reading }
                        .accessibilityIdentifier("user-dictionary-word")
                }
                Section {
                    TextField("例: さっぽろしひがしく", text: $reading)
                        .focused($focused, equals: .reading)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("user-dictionary-reading")
                } header: {
                    DescribedSectionHeader(
                        title: "よみ",
                        description: "ひらがなで入れます（カタカナはひらがなに直します。「ー」も使えます）。英字・数字・記号はよみに使えません。"
                    )
                }
                Section {
                    Picker("品詞", selection: $choice) {
                        ForEach(PartOfSpeech.choices, id: \.self) { Text($0.label).tag($0) }
                    }
                    .accessibilityIdentifier("user-dictionary-part-of-speech")
                    if asksVerbClass {
                        // 五段 and 一段 are told apart by the negative form
                        Picker("「ない」を付けると", selection: Binding(get: { verbClass }, set: { chosenVerbClass = $0 })) {
                            ForEach([PartOfSpeech.godanVerb, .ichidanVerb], id: \.self) { verbClass in
                                Text(verbClass.examples(word: normalizedWord, reading: normalizedReading).first ?? "").tag(verbClass)
                            }
                        }
                        .accessibilityIdentifier("user-dictionary-verb-class")
                    }
                } footer: {
                    Text(partOfSpeechNote)
                        .accessibilityIdentifier("user-dictionary-part-of-speech-note")
                }
                if let error {
                    Section {
                        Text(error)
                            .foregroundStyle(Color.red)
                            .accessibilityIdentifier("user-dictionary-error")
                    }
                }
            }
            .navigationTitle(entry == nil ? "単語を追加" : "単語を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || reading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("user-dictionary-save")
                }
            }
            .onAppear { focused = entry == nil ? .word : nil }
            .onChange(of: word) { error = nil }
            .onChange(of: reading) { error = nil }
            .onChange(of: choice) { error = nil }
        }
    }

    private func save() {
        switch UserDictionary.validate(
            word: word, reading: reading, partOfSpeech: partOfSpeech, existing: existing, editingID: entry?.id
        ) {
        case .success(let saved):
            onSave(saved)
            dismiss()
        case .failure(let failure):
            error = failure.errorDescription
        }
    }
}

#Preview {
    NavigationStack {
        UserDictionaryListView()
    }
}
