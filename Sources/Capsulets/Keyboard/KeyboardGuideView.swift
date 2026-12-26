import SwiftUI
#if DEBUG
import WebKit
#endif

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
    @State private var leavesOneTimeCodeFields = KeyboardSettings.leavesOneTimeCodeFields
    // Exporting and importing data (for carrying over to another app)
    @State private var backupDocument: JSONBackupDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var pendingImport: KeyboardBackup?
    @State private var backupMessage: String?
    /// To write the report again if the form showed a mistake in it
    @State private var lastOpenedReport: ConversionReport?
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
                    if let kind = ProcessInfo.processInfo.environment["PROBE_FIELD"] {
                        LoginProbeField(kind: kind)
                    }
                    if FieldProbe.showsOneTimeCodeFields {
                        OneTimeCodeProbeFields()
                    }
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
                Section {
                    KeyStylePicker(selection: $keyStyle, accentHex: shownAccent)
                }
                .onChange(of: keyStyle) { _, style in
                    KeyboardSettings.keyStyle = style
                }
                ThemeSection()
                    // Also when coming back from the themes, where both are set
                    .onAppear {
                        activeTheme = KeyboardSettings.activeTheme
                        accentColor = KeyboardSettings.accentColor
                    }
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
                        ConversionReportView(lastOpened: $lastOpenedReport)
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
                    DescribedSectionHeader(
                        title: "変換",
                        description: "単語の登録: よみを打つと、登録した単語が変換の候補に出ます。絵文字の別名: 「:」に続けて別名を打つと、絵文字が候補に出ます。変換の学習: キーボードは、どの候補を選んだかを覚えて、よく選ぶ候補を先に出します。消すと、最初の並びに戻ります。"
                    )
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
                ConversionEngineSection()
                Section {
                    Toggle("半角カタカナを候補に出す", isOn: $halfWidthKatakana)
                        .accessibilityIdentifier("half-width-katakana")
                } footer: {
                    Text("かなだけを打ったとき、全角カタカナの候補のすぐ後ろに半角カタカナを出します。先頭には出ません。")
                }
                .onChange(of: halfWidthKatakana) { _, isOn in
                    KeyboardSettings.halfWidthKatakana = isOn
                }
                OneTimeCodeSection(isOn: $leavesOneTimeCodeFields)
                Section {
                    Button("データを書き出す", action: exportData)
                    Button("データを読み込む") { isImporting = true }
                    if let backupMessage {
                        Text(backupMessage)
                            .font(.lineSeed(.footnote))
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    DescribedSectionHeader(
                        title: "データの引き継ぎ",
                        description: "定型文・登録した単語・絵文字の別名・キーボードの設定を 1 つのファイルにして、「ファイル」で選んだ場所に保存します。読み込むと、まだない定型文・単語・絵文字の別名が足され、設定はファイルのものに変わります。変換の学習は入りません。"
                    )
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
        leavesOneTimeCodeFields = KeyboardSettings.leavesOneTimeCodeFields
        flickDistance = KeyboardSettings.flickDistance
        flickOverrideCount = KeyboardSettings.flickDistanceOverrides.count
        quickTapTime = KeyboardSettings.quickTapTime
        backupMessage = "読み込みました（定型文 \(added)件、単語 \(addedWords)件、絵文字の別名 \(addedAliases)件を追加）。"
    }
}

#Preview {
    KeyboardGuideView()
}

/// Leaving the fields for one-time codes to iOS's own keyboard
private struct OneTimeCodeSection: View {
    @Binding var isOn: Bool

    var body: some View {
        Section {
            Toggle("認証コードの欄では標準のキーボードを使う", isOn: $isOn)
                .accessibilityIdentifier("one-time-code-leave")
        } footer: {
            Text("SMSやメールで届いた認証コードは、iOS標準のキーボードの候補にだけ出ます。オンにすると、認証コードの欄を選んだときに次のキーボードへ切り替えます。どのキーボードになるかはiOSが決めるので、絵文字などになることもあります。そのときは、もう一度切り替えてください。Kanariaには自動で戻らないので、地球儀キーで戻してください。")
        }
        .onChange(of: isOn) { _, isOn in
            KeyboardSettings.leavesOneTimeCodeFields = isOn
        }
    }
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

    /// `-KanariaOneTimeCodeFields`: also show fields for one-time codes, and turn on leaving them for the next keyboard
    static var showsOneTimeCodeFields: Bool { ProcessInfo.processInfo.arguments.contains("-KanariaOneTimeCodeFields") }

    static func log(_ message: String) {
        KeyboardLog.add(.conversion, "FIELD \(message)")
    }
}

/// Fields for one-time codes, of an app and of a web page
struct OneTimeCodeProbeFields: View {
    @State private var code = ""

    var body: some View {
        TextField("コード", text: $code)
            .textContentType(.oneTimeCode)
            .accessibilityIdentifier("probe-code-app")
            .onAppear { KeyboardSettings.leavesOneTimeCodeFields = true }
        TextField("コード（数字）", text: $code)
            .textContentType(.oneTimeCode)
            .keyboardType(.numberPad)
            .accessibilityIdentifier("probe-code-number")
        WebProbe()
            .frame(height: 44)
    }

    private struct WebProbe: UIViewRepresentable {
        func makeUIView(context: Context) -> WKWebView {
            let view = WKWebView()
            view.loadHTMLString(
                """
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <input aria-label="probe-code-web" autocomplete="one-time-code" style="font-size: 17px">
                """,
                baseURL: nil
            )
            return view
        }

        func updateUIView(_ view: WKWebView, context: Context) {}
    }
}

/// Throwaway probe: one field of the given kind ("app:..." or "web:<html>")
struct LoginProbeField: View {
    let kind: String
    @State private var value = ""
    @State private var secret = ""

    private var contentType: UITextContentType? {
        switch kind {
        case "app:username", "app:username+password": .username
        case "app:email", "app:email+keyboard": .emailAddress
        case "app:password-visible": .password
        case "app:newPassword-visible": .newPassword
        case "app:name": .name
        default: nil
        }
    }

    private var keyboard: UIKeyboardType {
        switch kind {
        case "app:email+keyboard", "app:keyboard-email": .emailAddress
        case "app:keyboard-ascii": .asciiCapable
        case "app:keyboard-url": .URL
        case "app:keyboard-number": .numberPad
        case "app:keyboard-phone": .phonePad
        case "app:keyboard-namephone": .namePhonePad
        default: .default
        }
    }

    var body: some View {
        if kind.hasPrefix("web:") {
            Web(html: String(kind.dropFirst(4))).frame(height: 90)
        } else if kind == "app:secure" {
            SecureField("probe", text: $value).accessibilityIdentifier("probe-login")
        } else {
            TextField("probe", text: $value)
                .textContentType(contentType)
                .keyboardType(keyboard)
                .accessibilityIdentifier("probe-login")
            if kind.hasSuffix("+password") {
                SecureField("secret", text: $secret).textContentType(.password)
            }
        }
    }

    private struct Web: UIViewRepresentable {
        let html: String

        func makeUIView(context: Context) -> WKWebView {
            let view = WKWebView()
            view.loadHTMLString("<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><style>input{font-size:17px;display:block}</style>" + html, baseURL: URL(string: "https://login.example.com/"))
            return view
        }

        func updateUIView(_ view: WKWebView, context: Context) {}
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
