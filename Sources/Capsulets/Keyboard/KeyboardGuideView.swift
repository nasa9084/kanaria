import SwiftUI

/// The keyboard's test-typing field and settings (the usage instructions are in docs/keyboard-guide.md)
struct KeyboardGuideView: View {
    @State private var text = ""
    @State private var flickDistance = KeyboardSettings.flickDistance
    @State private var flickOverrideCount = KeyboardSettings.flickDistanceOverrides.count
    @State private var accentColor = KeyboardSettings.accentColor
    @State private var wideAlignment = KeyboardSettings.wideAlignment
    @State private var zenzaiEnabled = KeyboardSettings.zenzaiEnabled
    @State private var qwertyWideAlignment = KeyboardSettings.qwertyWideAlignment
    @State private var qwertyFlickDigits = KeyboardSettings.qwertyFlickDigits
    /// "" while the syntax keys are not used
    @State private var syntaxProfileID = KeyboardSettings.syntaxProfileID ?? ""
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

    var body: some View {
        NavigationStack {
            Form {
                KeyboardSetupSection(isKeyboardAdded: isKeyboardAdded)
                Section("試し打ち") {
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                    Button("消去", role: .destructive) { text = "" }
                        .disabled(text.isEmpty)
                }
                Section {
                    NavigationLink("定型文") {
                        SnippetListView()
                    }
                }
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
                Section {
                    LabeledContent("フリック") {
                        Picker("フリック", selection: $wideAlignment) {
                            ForEach(KeyboardSettings.WideAlignment.allCases, id: \.self) { alignment in
                                Text(alignment.title).tag(alignment)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityIdentifier("wide-alignment-flick")
                    }
                    LabeledContent("QWERTY") {
                        Picker("QWERTY", selection: $qwertyWideAlignment) {
                            ForEach(KeyboardSettings.WideAlignment.allCases, id: \.self) { alignment in
                                Text(alignment.title).tag(alignment)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityIdentifier("wide-alignment-qwerty")
                    }
                } header: {
                    Text("広い画面での位置")
                } footer: {
                    Text("iPhone Duo の内側の画面など横に広いときは、キーボードを iPhone くらいの幅にして、ここで選んだ側に寄せます。「全幅」にすると、幅を狭めずに画面の横いっぱいに広げます（QWERTY を両手で打つときなど）。次にキーボードを出したときから変わります。")
                }
                .onChange(of: wideAlignment) { _, alignment in
                    KeyboardSettings.wideAlignment = alignment
                    // QWERTY follows the flick keyboard until it is chosen on its own
                    qwertyWideAlignment = KeyboardSettings.qwertyWideAlignment
                }
                .onChange(of: qwertyWideAlignment) { _, alignment in
                    if alignment != KeyboardSettings.qwertyWideAlignment {
                        KeyboardSettings.qwertyWideAlignment = alignment
                    }
                }
                Section {
                    Toggle("QWERTY の上の段を下にフリックで数字", isOn: $qwertyFlickDigits)
                        .accessibilityIdentifier("qwerty-flick-digits")
                } footer: {
                    Text("オンにすると、QWERTY の英字の上の段（q〜p）を下にフリックしたとき、1〜0 が入ります。キーの右上に小さく数字が出ます。次にキーボードを出したときから変わります。")
                }
                .onChange(of: qwertyFlickDigits) { _, isOn in
                    KeyboardSettings.qwertyFlickDigits = isOn
                }
                Section {
                    Picker("記法キー", selection: $syntaxProfileID) {
                        Text("使わない").tag("")
                        ForEach(SyntaxProfiles.all) { profile in
                            Text(profile.title).tag(profile.id)
                        }
                    }
                    .accessibilityIdentifier("syntax-profile")
                } footer: {
                    Text("選ぶと、候補の下に Markdown などの記法を入れるキーの列が出ます（見出し・リスト・強調・コード・リンクなど。フリックでほかの記法も入ります）。地球儀キーを長押しして、一番上の項目で出したり隠したりできます。「Markdown + Hugo」は、見出しが ## から始まり、ショートコードのキーが加わります。次にキーボードを出したときから変わります。")
                }
                .onChange(of: syntaxProfileID) { _, id in
                    KeyboardSettings.syntaxProfileID = id.isEmpty ? nil : id
                }
                FlickSensitivitySection(distance: $flickDistance, overrideCount: $flickOverrideCount)
                Section {
                    NavigationLink("単語の登録") {
                        UserDictionaryListView()
                    }
                    .accessibilityIdentifier("user-dictionary")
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
                    Text("単語の登録: よみを打つと、登録した単語が変換の候補に出ます。変換の学習: キーボードは、どの候補を選んだかを覚えて、よく選ぶ候補を先に出します。消すと、最初の並びに戻ります。")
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
                    Toggle("Zenzai（実験）", isOn: $zenzaiEnabled)
                        .accessibilityIdentifier("zenzai")
                } footer: {
                    Text("文の流れを読む小さな言語モデルで、1 番目の候補を選び直します（「じかんたったから」→「時間経ったから」など）。メモリを多く使うので、キーボードが落ちることがあります。変換も少し遅くなります。次にキーボードを出したときから変わります。モデル: zenz-v3-small（Keita Miwa、CC BY-SA 4.0）")
                }
                .onChange(of: zenzaiEnabled) { _, isOn in
                    KeyboardSettings.zenzaiEnabled = isOn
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
                    Text("定型文・登録した単語・キーボードの設定を 1 つのファイルにして、「ファイル」で選んだ場所に保存します。読み込むと、まだない定型文と単語が足され、設定はファイルのものに変わります。変換の学習は入りません。")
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
                Text("まだない定型文 \(backup.newSnippetCount(existing: SnippetStore.load()))件と単語 \(backup.newWordCount(existing: UserDictionaryStore.load()))件を足し、キーボードの設定をファイルのものに変えます。")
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
        backup.apply()
        // Make the screen's selection match the re-saved setting too (this only saves the same value again via onChange)
        accentColor = KeyboardSettings.accentColor
        wideAlignment = KeyboardSettings.wideAlignment
        qwertyWideAlignment = KeyboardSettings.qwertyWideAlignment
        qwertyFlickDigits = KeyboardSettings.qwertyFlickDigits
        syntaxProfileID = KeyboardSettings.syntaxProfileID ?? ""
        flickDistance = KeyboardSettings.flickDistance
        flickOverrideCount = KeyboardSettings.flickDistanceOverrides.count
        backupMessage = "読み込みました（定型文 \(added)件、単語 \(addedWords)件を追加）。"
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
