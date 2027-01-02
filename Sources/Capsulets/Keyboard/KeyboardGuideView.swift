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
    @State private var candidatesMatchKeyWidth = KeyboardSettings.candidatesMatchKeyWidth
    @State private var outerAlignment = KeyboardSettings.outerAlignment
    @State private var qwertyOuterAlignment = KeyboardSettings.qwertyOuterAlignment
    @State private var outerWidth = KeyboardSettings.outerWidth
    @State private var qwertyOuterWidth = KeyboardSettings.qwertyOuterWidth
    @State private var qwertyNumberRow = KeyboardSettings.qwertyNumberRow
    @State private var qwertyNumberRowWideOnly = KeyboardSettings.qwertyNumberRowWideOnly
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
    /// Changes when a file was read in, so that the sections with their own state show what is set now
    @State private var importCount = 0
    /// To write the report again if the form showed a mistake in it
    @State private var lastOpenedReport: ConversionReport?
    // Clear conversion learning
    @State private var isConfirmingLearningReset = false
    // The (i) button: about this app
    @State private var isShowingAbout = false
    @State private var isKeyboardAdded = KeyboardInstallation.isAdded
    @Environment(\.scenePhase) private var scenePhase
    @State private var learningResetStatus = LearningReset.status(requested: LearningReset.requestedAt, done: LearningReset.doneAt)

    /// Settings only Kanaria Dev has
    private let addedSection: AnyView?

    init(deviceModel: String = DeviceModel.identifier, addedSection: AnyView? = nil) {
        self.addedSection = addedSection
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
                    if FieldProbe.showsOneTimeCodeFields {
                        OneTimeCodeProbeFields()
                    }
                    if FieldProbe.showsSwitchingFields {
                        SwitchingProbeFields()
                    }
                    if FieldProbe.showsCommitFields {
                        CommitProbeFields()
                    }
                    if FieldProbe.showsSearchField {
                        EmptyingProbeField()
                            .frame(height: 30)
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
                // What the user registers to type later
                Section {
                    NavigationLink("定型文") {
                        SnippetListView()
                    }
                    NavigationLink("単語の登録") {
                        UserDictionaryListView()
                    }
                    .accessibilityIdentifier("user-dictionary")
                    NavigationLink("絵文字の別名") {
                        EmojiAliasListView()
                    }
                    .accessibilityIdentifier("emoji-aliases")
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
                LayoutsAndHeightSection()
                    .id(importCount)
                if showsFoldingScreens {
                    OuterScreenSection(
                        alignment: $outerAlignment, width: $outerWidth,
                        qwertyAlignment: $qwertyOuterAlignment, qwertyWidth: $qwertyOuterWidth, accentHex: shownAccent
                    )
                    WideScreenSection(
                        alignment: $wideAlignment, width: $wideWidth, gap: $sideGap,
                        qwertyAlignment: $qwertyWideAlignment, qwertyWidth: $qwertyWideWidth, qwertyGap: $qwertySideGap,
                        matchesKeyWidth: $candidatesMatchKeyWidth,
                        accentHex: shownAccent
                    )
                }
                Section {
                    Toggle("QWERTYの上に数字の段を出す", isOn: $qwertyNumberRow)
                        .accessibilityIdentifier("qwerty-number-row")
                    if showsFoldingScreens, qwertyNumberRow {
                        Toggle("広い画面でだけ出す", isOn: $qwertyNumberRowWideOnly)
                            .accessibilityIdentifier("qwerty-number-row-wide-only")
                    }
                    QwertyOptionPicture(option: .numberRow, isOn: qwertyNumberRow, accentHex: shownAccent)
                }
                .onChange(of: qwertyNumberRowWideOnly) { _, isOn in
                    KeyboardSettings.qwertyNumberRowWideOnly = isOn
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
                }
                .onChange(of: qwertyFlickUppercase) { _, isOn in
                    KeyboardSettings.qwertyFlickUppercase = isOn
                }
                addedSection
                FunctionKeyLayoutSection(layout: $functionKeyLayout)
                SymbolLayoutSection(changeCount: $symbolChangeCount)
                FlickSymbolsSection(changeCount: $flickSymbolChangeCount, showsHints: $flickSymbolHints)
                    .id(importCount)
                FlickSensitivitySection(distance: $flickDistance, overrideCount: $flickOverrideCount)
                QuickTapSection(time: $quickTapTime)
                CursorMoveSection()
                    .id(importCount)
                Section {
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
                    DescribedSectionHeader(title: "変換")
                }
                .confirmationDialog("変換の学習を消しますか？", isPresented: $isConfirmingLearningReset, titleVisibility: .visible) {
                    Button("学習を消す", role: .destructive) {
                        LearningReset.request()
                        reloadLearningResetStatus()
                    }
                    .accessibilityIdentifier("learning-reset-confirm")
                    Button("キャンセル", role: .cancel) {}
                } message: {
                    Text("どの候補を選んだかの記録を消します。元に戻せません。登録した単語は消えません。")
                }
                LearningSection()
                    .id(importCount)
                ConversionEngineSection()
                    .id(importCount)
                Section {
                    Toggle("半角カタカナを候補に出す", isOn: $halfWidthKatakana)
                        .accessibilityIdentifier("half-width-katakana")
                }
                .onChange(of: halfWidthKatakana) { _, isOn in
                    KeyboardSettings.halfWidthKatakana = isOn
                }
                OneTimeCodeSection(isOn: $leavesOneTimeCodeFields)
                SearchTextSection()
                    .id(importCount)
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
                        description: "定型文、登録した単語、絵文字の別名、キーボードの設定が入ります。変換の学習は入りません。"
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
        .modifier(WhatsNewSheet())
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
        candidatesMatchKeyWidth = KeyboardSettings.candidatesMatchKeyWidth
        outerAlignment = KeyboardSettings.outerAlignment
        qwertyOuterAlignment = KeyboardSettings.qwertyOuterAlignment
        outerWidth = KeyboardSettings.outerWidth
        qwertyOuterWidth = KeyboardSettings.qwertyOuterWidth
        qwertyNumberRow = KeyboardSettings.qwertyNumberRow
        qwertyNumberRowWideOnly = KeyboardSettings.qwertyNumberRowWideOnly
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
        importCount += 1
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
        }
        .onChange(of: isOn) { _, isOn in
            KeyboardSettings.leavesOneTimeCodeFields = isOn
        }
    }
}

/// Putting back composing text that a search field lost
private struct SearchTextSection: View {
    @State private var isOn = KeyboardSettings.restoresSearchText

    var body: some View {
        Section {
            Toggle("自動で入れ直す", isOn: $isOn)
                .accessibilityIdentifier("restores-search-text")
        } header: {
            DescribedSectionHeader(
                title: "検索欄で消えた文字",
                description: "FirefoxのURLバーなどで、確定していない文字が消えたときに入れ直します。×ボタンで消したときも一度戻るので、もう一度押してください。"
            )
        }
        .onChange(of: isOn) { _, isOn in
            KeyboardSettings.restoresSearchText = isOn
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

    /// `-KanariaSwitchingFields`: also show fields to go back and forth between, and a sheet with one
    static var showsSwitchingFields: Bool { ProcessInfo.processInfo.arguments.contains("-KanariaSwitchingFields") }

    /// `-KanariaSearchField`: also show a search field that empties itself once while the user is typing
    static var showsSearchField: Bool { ProcessInfo.processInfo.arguments.contains("-KanariaSearchField") }

    /// `-KanariaCommitFields`: also show fields that handle a commit in different ways (of web pages, and of a chat app)
    static var showsCommitFields: Bool { ProcessInfo.processInfo.arguments.contains("-KanariaCommitFields") }

    static func log(_ message: String) {
        KeyboardLog.add(.conversion, "FIELD \(message)")
    }
}

/// Fields for which the keyboard changes its layout (letters only) or its height (the row of syntax keys), and a sheet with
/// an ordinary field: coming back from one like it, iOS sometimes kept the old height
struct SwitchingProbeFields: View {
    @State private var plain = ""
    @State private var letters = ""
    @State private var markdown = ""
    @State private var inSheet = ""
    @State private var isSheetShown = false

    /// Whether the field still has unconfirmed text
    private static func log(_ event: String, _ notification: Notification) {
        guard let field = notification.object as? UITextField else { return }
        let marked = field.markedTextRange.map { field.offset(from: $0.start, to: $0.end) } ?? 0
        FieldProbe.log("\(field.placeholder ?? ""): \(event)（\(field.text?.count ?? 0)文字、未確定\(marked)文字）")
    }

    var body: some View {
        TextField("ふつう", text: $plain)
            .accessibilityIdentifier("probe-plain")
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { Self.log("入った", $0) }
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidChangeNotification)) { Self.log("変わった", $0) }
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidEndEditingNotification)) { Self.log("出た", $0) }
        TextField("英字", text: $letters)
            .keyboardType(.URL)
            .accessibilityIdentifier("probe-letters")
        TextField("Markdown", text: $markdown)
            .textContentType(UITextContentType(rawValue: "markdown"))
            .accessibilityIdentifier("probe-markdown")
        Button("シートを開く") { isSheetShown = true }
            .accessibilityIdentifier("probe-sheet")
            .sheet(isPresented: $isSheetShown) {
                Form {
                    TextField("シートの中", text: $inSheet)
                        .accessibilityIdentifier("probe-in-sheet")
                    Button("シートを閉じる") { isSheetShown = false }
                        .accessibilityIdentifier("probe-close-sheet")
                }
            }
    }
}

/// A search field that loses its text as the address bar of Firefox for iOS seems to: the first time it has three
/// unconfirmed characters, the app sets its text to nothing. After that it behaves normally, and has a clear button
struct EmptyingProbeField: UIViewRepresentable {
    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.placeholder = "検索"
        field.accessibilityIdentifier = "probe-search"
        field.autocorrectionType = .no
        field.keyboardType = .webSearch
        field.clearButtonMode = .whileEditing
        field.addTarget(field, action: #selector(Field.changed), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: Field, context: Context) {}

    final class Field: UITextField {
        private var hasEmptied = false

        @objc func changed() {
            let marked = markedTextRange.map { offset(from: $0.start, to: $0.end) } ?? 0
            FieldProbe.log("検索: 変わった（\(text?.count ?? 0)文字、未確定\(marked)文字）")
            guard !hasEmptied, marked == 3 else { return }
            hasEmptied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.text = nil
                FieldProbe.log("検索: アプリが空にした")
            }
        }
    }
}

/// Fields to commit text in: a web page's text area, one the page writes back into, an editable element,
/// and an app's field that a button empties, as in a chat
struct CommitProbeFields: View {
    @State private var message = ""

    var body: some View {
        HStack {
            TextField("メッセージ", text: $message, axis: .vertical)
                .accessibilityIdentifier("probe-chat")
                .onChange(of: message) { _, new in FieldProbe.log("チャット: 変わった（\(new.count)文字）") }
            Button("送信") { message = "" }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("probe-send")
        }
        ForEach(RewritingField.Way.allCases, id: \.self) { way in
            RewritingField(way: way).frame(height: 30)
        }
        WebProbe()
            .frame(height: 130)
    }

    /// An app that sets the field's text again (to the same) while the user is typing: nothing is unconfirmed afterwards
    private struct RewritingField: UIViewRepresentable {
        enum Way: String, CaseIterable { case same, emptied }
        let way: Way

        func makeUIView(context: Context) -> Field {
            let field = Field()
            field.way = way
            field.font = .preferredFont(forTextStyle: .body)
            field.accessibilityIdentifier = "probe-rewrite-\(way.rawValue)"
            field.delegate = field
            return field
        }

        func updateUIView(_ field: Field, context: Context) {}

        final class Field: UITextView, UITextViewDelegate {
            var way = Way.same
            private var rewritten = 0

            func textViewDidChange(_ view: UITextView) {
                let marked = markedTextRange.map { offset(from: $0.start, to: $0.end) } ?? 0
                FieldProbe.log("書き直す欄（\(way.rawValue)）: 変わった（\(text.count)文字、未確定\(marked)文字）")
                // While the first word is typed, and after a part of it was committed
                guard (rewritten == 0 && marked == 3) || (rewritten == 1 && marked == 1 && text.count > 1) else { return }
                rewritten += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    let text = self.text
                    if self.way == .emptied { self.text = "" }
                    self.text = text
                    FieldProbe.log("書き直す欄（\(self.way.rawValue)）: アプリが書き直した")
                }
            }
        }
    }

    private struct WebProbe: UIViewRepresentable {
        final class Coordinator: NSObject, WKScriptMessageHandler {
            func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
                FieldProbe.log("Web: \(message.body)")
            }
        }

        func makeCoordinator() -> Coordinator { Coordinator() }

        func makeUIView(context: Context) -> WKWebView {
            let configuration = WKWebViewConfiguration()
            configuration.userContentController.add(context.coordinator, name: "probe")
            let view = WKWebView(frame: .zero, configuration: configuration)
            view.loadHTMLString(
                """
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <style>textarea, div { font-size: 17px; width: 280px; height: 28px; display: block; margin: 4px; border: 1px solid }</style>
                <textarea aria-label="probe-web-plain"></textarea>
                <textarea aria-label="probe-web-written" id="written"></textarea>
                <div aria-label="probe-web-editable" role="textbox" contenteditable="true"></div>
                <script>
                const length = e => (e.value ?? e.textContent).length
                for (const type of ["compositionstart", "compositionupdate", "compositionend", "input"]) {
                  document.addEventListener(type, e => webkit.messageHandlers.probe.postMessage(
                    `${e.target.getAttribute("aria-label")} ${type} ${e.inputType ?? ""} ${length(e.target)}文字、渡された${(e.data ?? "").length}文字`))
                }
                // Writes the text back a little later, as pages do that keep it themselves
                written.addEventListener("input", e => { const v = written.value; setTimeout(() => { written.value = v }, 0) })
                </script>
                """,
                baseURL: nil
            )
            return view
        }

        func updateUIView(_ view: WKWebView, context: Context) {}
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
            .frame(height: 90)
    }

    /// A field for a code, and a field for an ID that turns into one for a code while it is being typed in, as login pages do
    /// without loading another page. The page moves the focus itself, since a test's tap in it misses while a keyboard is up
    private struct WebProbe: UIViewRepresentable {
        func makeUIView(context: Context) -> WKWebView {
            let view = WKWebView()
            view.loadHTMLString(
                """
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <style>input { font-size: 17px; width: 120px }</style>
                <input aria-label="probe-code-web" autocomplete="one-time-code">
                <p><input aria-label="probe-id-web" id="field" onfocus="setTimeout(next, 25000)"></p>
                <script>
                function next() {
                  const id = document.getElementById("field")
                  if (!id) return
                  const code = document.createElement("input")
                  code.setAttribute("aria-label", "probe-next-code-web")
                  code.autocomplete = "one-time-code"
                  code.inputMode = "numeric"
                  id.after(code)
                  code.focus()
                  id.remove()
                }
                </script>
                """,
                baseURL: nil
            )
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
