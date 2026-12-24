import SwiftUI

/// The keyboard's test-typing field and settings (the usage instructions are in docs/keyboard-guide.md)
struct KeyboardGuideView: View {
    /// The settings for the wide and the outer screen are only for an iPhone that folds. A flat iPhone on its side is wide too,
    /// but the keyboard then leaves little room for anything else, so its placement there is not offered as a setting
    private let showsFoldingScreens: Bool
    @State private var text = ""
    @State private var flickDistance = KeyboardSettings.flickDistance
    @State private var flickOverrideCount = KeyboardSettings.flickDistanceOverrides.count
    @State private var quickTapTime = KeyboardSettings.quickTapTime
    @State private var accentColor = KeyboardSettings.accentColor
    /// The theme in use
    @State private var activeTheme = KeyboardSettings.activeTheme
    @State private var keyStyle = KeyboardSettings.keyStyle
    @State private var wideAlignment = KeyboardSettings.wideAlignment
    @State private var zenzaiEnabled = KeyboardSettings.zenzaiEnabled
    @State private var conversionEngine = KeyboardSettings.conversionEngine
    @State private var mozcToggleTable = KeyboardSettings.mozcToggleTable
    @State private var qwertyWideAlignment = KeyboardSettings.qwertyWideAlignment
    @State private var wideWidth = KeyboardSettings.wideWidth
    @State private var qwertyWideWidth = KeyboardSettings.qwertyWideWidth
    @State private var sideGap = KeyboardSettings.sideGap
    @State private var qwertySideGap = KeyboardSettings.qwertySideGap
    @State private var outerAlignment = KeyboardSettings.outerAlignment
    @State private var qwertyOuterAlignment = KeyboardSettings.qwertyOuterAlignment
    @State private var outerWidth = KeyboardSettings.outerWidth
    @State private var qwertyOuterWidth = KeyboardSettings.qwertyOuterWidth
    @State private var qwertyNumberRow = KeyboardSettings.qwertyNumberRow
    @State private var qwertyFlickDigits = KeyboardSettings.qwertyFlickDigits
    @State private var qwertyFlickUppercase = KeyboardSettings.qwertyFlickUppercase
    @State private var functionKeyLayout = KeyboardSettings.functionKeyLayout
    @State private var symbolChangeCount = KeyboardSettings.symbolLayout.changes.count
    @State private var flickSymbolChangeCount = KeyboardSettings.flickSymbols.changes.count
    @State private var flickSymbolHints = KeyboardSettings.flickSymbolHints
    @State private var halfWidthKatakana = KeyboardSettings.halfWidthKatakana
    // Exporting and importing data (for carrying over to another app)
    @State private var backupDocument: JSONBackupDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var pendingImport: KeyboardBackup?
    @State private var backupMessage: String?
    // Clear conversion learning
    @State private var isConfirmingLearningReset = false
    // The (i) button: about this app
    @State private var isShowingAbout = false
    @State private var isKeyboardAdded = KeyboardInstallation.isAdded
    @Environment(\.scenePhase) private var scenePhase
    @State private var learningResetStatus = LearningReset.status(requested: LearningReset.requestedAt, done: LearningReset.doneAt)

    init(deviceModel: String = DeviceModel.identifier) {
        showsFoldingScreens = DeviceModel.mayFold(deviceModel)
    }

    /// For the pictures of the keyboard
    private var shownAccent: String { activeTheme?.light.accent ?? accentColor }

    var body: some View {
        NavigationStack {
            Form {
                KeyboardSetupSection(isKeyboardAdded: isKeyboardAdded)
                Section {
                    #if DEBUG
                    if FieldProbe.usesPlainTextView {
                        // E2E tests: a plain UITextView (keeps the composing text when tapped, unlike TextEditor)
                        PlainProbeTextView(text: $text)
                            .frame(minHeight: 140)
                    } else {
                        TextEditor(text: $text)
                            .frame(minHeight: 140)
                            .onChange(of: text) { _, new in FieldProbe.log("TextEditor: 文字が変わった（\(new.count)文字）") }
                    }
                    #else
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                    #endif
                } header: {
                    // The clear button sits above the field: below it, the keyboard covers it while typing
                    HStack {
                        Text("試し打ち")
                        Spacer()
                        Button("消去", role: .destructive) { text = "" }
                            .disabled(text.isEmpty)
                    }
                }
                Section {
                    NavigationLink("定型文") {
                        SnippetListView()
                    }
                }
                // A theme has an accent color of its own
                if activeTheme == nil {
                    Section {
                        Picker("キーボードの色", selection: $accentColor) {
                            ForEach(KeyboardSettings.accentColorChoices, id: \.hex) { choice in
                                Label {
                                    Text(choice.title)
                                } icon: {
                                    Image(systemName: "circle.fill")
                                        .foregroundStyle(Color(hex: choice.hex))
                                }
                                .tag(choice.hex)
                            }
                        }
                        .pickerStyle(.navigationLink)
                    } footer: {
                        Text("フリックしたときの表示、変換候補の選択、定型文の選択、確定キーの色。次にキーボードを出したときから変わります。")
                    }
                    .onChange(of: accentColor) { _, color in
                        KeyboardSettings.accentColor = color
                    }
                }
                Section {
                    KeyStylePicker(selection: $keyStyle, accentHex: shownAccent)
                }
                .onChange(of: keyStyle) { _, style in
                    KeyboardSettings.keyStyle = style
                }
                ThemeSection()
                    // Also when coming back from the themes
                    .onAppear { activeTheme = KeyboardSettings.activeTheme }
                if showsFoldingScreens {
                    OuterScreenSection(
                        alignment: $outerAlignment, width: $outerWidth,
                        qwertyAlignment: $qwertyOuterAlignment, qwertyWidth: $qwertyOuterWidth, accentHex: shownAccent
                    )
                    WideScreenSection(
                        alignment: $wideAlignment, width: $wideWidth, gap: $sideGap,
                        qwertyAlignment: $qwertyWideAlignment, qwertyWidth: $qwertyWideWidth, qwertyGap: $qwertySideGap,
                        accentHex: shownAccent
                    )
                }
                Section {
                    Toggle("QWERTYの上に数字の段を出す", isOn: $qwertyNumberRow)
                        .accessibilityIdentifier("qwerty-number-row")
                    QwertyOptionPicture(option: .numberRow, isOn: qwertyNumberRow, accentHex: shownAccent)
                } footer: {
                    Text("QWERTYのときだけ、キーボードが1段高くなります。")
                }
                .onChange(of: qwertyNumberRow) { _, isOn in
                    KeyboardSettings.qwertyNumberRow = isOn
                }
                Section {
                    Toggle("QWERTYの上の段を下にフリックで数字", isOn: $qwertyFlickDigits)
                        .accessibilityIdentifier("qwerty-flick-digits")
                    QwertyOptionPicture(option: .flickDigits, isOn: qwertyFlickDigits, accentHex: shownAccent)
                }
                .onChange(of: qwertyFlickDigits) { _, isOn in
                    KeyboardSettings.qwertyFlickDigits = isOn
                }
                Section {
                    Toggle("QWERTYの英字を上にフリックで大文字", isOn: $qwertyFlickUppercase)
                        .accessibilityIdentifier("qwerty-flick-uppercase")
                    QwertyOptionPicture(option: .flickUppercase, isOn: qwertyFlickUppercase, accentHex: shownAccent)
                } footer: {
                    Text("指が少し動いただけで大文字になるときは、フリックの感度でQWERTYのキーを鈍めにしてください。")
                }
                .onChange(of: qwertyFlickUppercase) { _, isOn in
                    KeyboardSettings.qwertyFlickUppercase = isOn
                }
                FunctionKeyLayoutSection(layout: $functionKeyLayout)
                SymbolLayoutSection(changeCount: $symbolChangeCount)
                FlickSymbolsSection(changeCount: $flickSymbolChangeCount, showsHints: $flickSymbolHints)
                FlickSensitivitySection(distance: $flickDistance, overrideCount: $flickOverrideCount)
                QuickTapSection(time: $quickTapTime)
                Section {
                    NavigationLink("単語の登録") {
                        UserDictionaryListView()
                    }
                    .accessibilityIdentifier("user-dictionary")
                    NavigationLink("絵文字の別名") {
                        EmojiAliasListView()
                    }
                    .accessibilityIdentifier("emoji-aliases")
                    NavigationLink("誤変換の報告") {
                        ConversionReportView()
                    }
                    .accessibilityIdentifier("conversion-report")
                    Button("変換の学習を消す", role: .destructive) {
                        isConfirmingLearningReset = true
                    }
                    .accessibilityIdentifier("learning-reset")
                    if let text = learningResetText {
                        Text(text)
                            .font(.lineSeed(.footnote))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("learning-reset-status")
                    }
                } header: {
                    Text("変換")
                } footer: {
                    Text("単語の登録: よみを打つと、登録した単語が変換の候補に出ます。絵文字の別名: 「:」に続けて別名を打つと、絵文字が候補に出ます。変換の学習: キーボードは、どの候補を選んだかを覚えて、よく選ぶ候補を先に出します。消すと、最初の並びに戻ります。")
                }
                .confirmationDialog("変換の学習を消しますか？", isPresented: $isConfirmingLearningReset, titleVisibility: .visible) {
                    Button("学習を消す", role: .destructive) {
                        LearningReset.request()
                        reloadLearningResetStatus()
                    }
                    .accessibilityIdentifier("learning-reset-confirm")
                    Button("キャンセル", role: .cancel) {}
                } message: {
                    Text("どの候補を選んだかの記録を消します。登録した単語、定型文、キーボードの設定は消えません。元に戻せません。消えるのは、次にキーボードを開いたときです。")
                }
                Section {
                    Picker("変換エンジン", selection: $conversionEngine) {
                        ForEach(KeyboardSettings.ConversionEngineKind.available) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .accessibilityIdentifier("conversion-engine")
                } footer: {
                    Text("かなを漢字に変えるしくみを選びます。登録した単語は、どれでも候補に出ます。次にキーボードを出したときから変わります。")
                }
                .onChange(of: conversionEngine) { _, kind in
                    KeyboardSettings.conversionEngine = kind
                }
                // Zenzai: azooKey's own, or ordering Mozc's best conversions (MozcEngine). Syrinx does not use it yet
                if conversionEngine != .syrinx {
                    Section {
                        Toggle("Zenzai（実験）", isOn: $zenzaiEnabled)
                            .accessibilityIdentifier("zenzai")
                    } footer: {
                        Text(conversionEngine == .mozc
                            ? "文の流れを読む小さな言語モデルで、Mozcが出した上位の候補を並べ替えます（「冷凍食品をかいとう」→「解凍」が先頭に）。Mozcの候補に無いものは出ません。メモリを多く使うので、キーボードが落ちることがあります。変換も少し遅くなります。次にキーボードを出したときから変わります。モデル: zenz-v3-small（Keita Miwa、CC BY-SA 4.0）"
                            : "文の流れを読む小さな言語モデルで、1 番目の候補を選び直します（「じかんたったから」→「時間経ったから」など）。メモリを多く使うので、キーボードが落ちることがあります。変換も少し遅くなります。次にキーボードを出したときから変わります。モデル: zenz-v3-small（Keita Miwa、CC BY-SA 4.0）")
                    }
                    .onChange(of: zenzaiEnabled) { _, isOn in
                        KeyboardSettings.zenzaiEnabled = isOn
                    }
                }
                // The toggle table is Mozc's
                if conversionEngine == .mozc {
                    Section {
                        Toggle("トグル入力の変換表を使う", isOn: $mozcToggleTable)
                            .accessibilityIdentifier("mozc-toggle-table")
                    } footer: {
                        Text("オンにすると、Mozcが打った文字をトグル入力（同じキーを続けて押すと次の文字に進む）の表に通してから変換します。「、、」は「。」、「、、、」は「？」、「ああ」は「い」として変換され、「かかく」から「価格」は出なくなります。キーボードの打ち方は変わりません。")
                    }
                    .onChange(of: mozcToggleTable) { _, isOn in
                        KeyboardSettings.mozcToggleTable = isOn
                    }
                }
                Section {
                    Toggle("半角カタカナを候補に出す", isOn: $halfWidthKatakana)
                        .accessibilityIdentifier("half-width-katakana")
                } footer: {
                    Text("かなだけを打ったとき、全角カタカナの候補のすぐ後ろに半角カタカナを出します。先頭には出ません。")
                }
                .onChange(of: halfWidthKatakana) { _, isOn in
                    KeyboardSettings.halfWidthKatakana = isOn
                }
                Section {
                    Button("データを書き出す", action: exportData)
                    Button("データを読み込む") { isImporting = true }
                    if let backupMessage {
                        Text(backupMessage)
                            .font(.lineSeed(.footnote))
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("データの引き継ぎ")
                } footer: {
                    Text("定型文・登録した単語・絵文字の別名・キーボードの設定を 1 つのファイルにして、「ファイル」で選んだ場所に保存します。読み込むと、まだない定型文・単語・絵文字の別名が足され、設定はファイルのものに変わります。変換の学習は入りません。")
                }
                // Rarely used (for troubleshooting), so it sits at the bottom
                Section {
                    NavigationLink("キーボードのログ") {
                        KeyboardLogView()
                    }
                    .accessibilityIdentifier("keyboard-log")
                }
            }
            .navigationTitle("キーボード")
            .modifier(AboutButton(isPresented: $isShowingAbout))
            .onAppear(perform: reloadLearningResetStatus)
            .onChange(of: scenePhase) { _, phase in
                // Coming back from Settings after adding the keyboard
                if phase == .active { isKeyboardAdded = KeyboardInstallation.isAdded }
            }
            .fileExporter(
                isPresented: $isExporting,
                document: backupDocument,
                contentType: .json,
                defaultFilename: BackupFile.filename("keyboard")
            ) { result in
                switch result {
                case .success:
                    backupMessage = "書き出しました。"
                case .failure(let error):
                    backupMessage = "書き出せませんでした: \(error.localizedDescription)"
                }
                backupDocument = nil
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                do {
                    pendingImport = try KeyboardBackup.decode(BackupFile.read(result.get(), maxSize: KeyboardBackup.maxFileSize))
                } catch {
                    backupMessage = "読み込めませんでした: \(error.localizedDescription)"
                }
            }
            .alert(
                "データを読み込みますか？",
                isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                presenting: pendingImport
            ) { backup in
                Button("読み込む") { applyImport(backup) }
                Button("キャンセル", role: .cancel) {}
            } message: { backup in
                Text("まだない定型文 \(backup.newSnippetCount(existing: SnippetStore.load()))件、単語 \(backup.newWordCount(existing: UserDictionaryStore.load()))件、絵文字の別名 \(backup.newEmojiAliasCount(existing: EmojiAliasStore.load()))件を足し、キーボードの設定をファイルのものに変えます。")
            }
        }
    }

    private func exportData() {
        do {
            backupDocument = JSONBackupDocument(data: try KeyboardBackup.current().fileData())
            isExporting = true
        } catch {
            backupMessage = "書き出せませんでした: \(error.localizedDescription)"
        }
    }

    /// The state after asking for learning to be cleared: shown only while it is still waiting for the keyboard.
    /// Once cleared nothing is shown (the owner found a "cleared" note unnecessary).
    /// Whether it was cleared is known only when the keyboard has Full Access
    private var learningResetText: String? {
        switch learningResetStatus {
        case .none, .done:
            return nil
        case .pending:
            return "次にキーボードを開いたときに消えます。（フルアクセスがオフのときは、消えたかどうかをここには出せません）"
        }
    }

    private func reloadLearningResetStatus() {
        learningResetStatus = LearningReset.status(requested: LearningReset.requestedAt, done: LearningReset.doneAt)
    }

    private func applyImport(_ backup: KeyboardBackup) {
        let added = backup.newSnippetCount(existing: SnippetStore.load())
        let addedWords = backup.newWordCount(existing: UserDictionaryStore.load())
        let addedAliases = backup.newEmojiAliasCount(existing: EmojiAliasStore.load())
        backup.apply()
        // Make the screen's selection match the re-saved setting too (this only saves the same value again via onChange)
        accentColor = KeyboardSettings.accentColor
        keyStyle = KeyboardSettings.keyStyle
        wideAlignment = KeyboardSettings.wideAlignment
        qwertyWideAlignment = KeyboardSettings.qwertyWideAlignment
        wideWidth = KeyboardSettings.wideWidth
        qwertyWideWidth = KeyboardSettings.qwertyWideWidth
        sideGap = KeyboardSettings.sideGap
        qwertySideGap = KeyboardSettings.qwertySideGap
        outerAlignment = KeyboardSettings.outerAlignment
        qwertyOuterAlignment = KeyboardSettings.qwertyOuterAlignment
        outerWidth = KeyboardSettings.outerWidth
        qwertyOuterWidth = KeyboardSettings.qwertyOuterWidth
        qwertyNumberRow = KeyboardSettings.qwertyNumberRow
        qwertyFlickDigits = KeyboardSettings.qwertyFlickDigits
        qwertyFlickUppercase = KeyboardSettings.qwertyFlickUppercase
        functionKeyLayout = KeyboardSettings.functionKeyLayout
        symbolChangeCount = KeyboardSettings.symbolLayout.changes.count
        flickSymbolChangeCount = KeyboardSettings.flickSymbols.changes.count
        flickSymbolHints = KeyboardSettings.flickSymbolHints
        halfWidthKatakana = KeyboardSettings.halfWidthKatakana
        flickDistance = KeyboardSettings.flickDistance
        flickOverrideCount = KeyboardSettings.flickDistanceOverrides.count
        quickTapTime = KeyboardSettings.quickTapTime
        backupMessage = "読み込みました（定型文 \(added)件、単語 \(addedWords)件、絵文字の別名 \(addedAliases)件を追加）。"
    }
}

#Preview {
    KeyboardGuideView()
}

/// The (i) button in the navigation bar that opens "about this app" (kept apart so the long body type-checks quickly)
private struct AboutButton: ViewModifier {
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isPresented = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .accessibilityLabel("このアプリについて")
                    .accessibilityIdentifier("about")
                }
            }
            .sheet(isPresented: $isPresented) {
                AboutView()
            }
    }
}

#if DEBUG
/// For the E2E tests of the real keyboard extension: what the text field itself sees (lengths and ranges only),
/// written to the system log next to the keyboard's lines. Launch with `-KanariaPlainTextView` for a plain UITextView
enum FieldProbe {
    static var usesPlainTextView: Bool { ProcessInfo.processInfo.arguments.contains("-KanariaPlainTextView") }

    static func log(_ message: String) {
        KeyboardLog.add(.conversion, "FIELD \(message)")
    }
}

struct PlainProbeTextView: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.font = .preferredFont(forTextStyle: .body)
        view.backgroundColor = .clear
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        // Only the "消去" button changes the text from outside. Never touch the view while it has composing text
        if text.isEmpty, !view.text.isEmpty, view.markedTextRange == nil {
            view.text = ""
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        let parent: PlainProbeTextView

        init(_ parent: PlainProbeTextView) {
            self.parent = parent
        }

        private func describe(_ view: UITextView) -> String {
            var marked = "なし"
            if let range = view.markedTextRange {
                let start = view.offset(from: view.beginningOfDocument, to: range.start)
                let end = view.offset(from: view.beginningOfDocument, to: range.end)
                marked = "\(start)..<\(end)"
            }
            let selected = view.selectedRange
            return "全体\((view.text as NSString).length)、入力中の範囲 \(marked)、選択 \(selected.location)..<\(selected.location + selected.length)"
        }

        func textViewDidChange(_ view: UITextView) {
            FieldProbe.log("UITextView: 文字が変わった（\(describe(view))）")
            if view.markedTextRange == nil {
                parent.text = view.text
            }
        }

        func textViewDidChangeSelection(_ view: UITextView) {
            FieldProbe.log("UITextView: 選択が変わった（\(describe(view))）")
        }
    }
}
#endif
