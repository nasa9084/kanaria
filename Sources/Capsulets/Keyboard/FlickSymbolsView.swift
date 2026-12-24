import SwiftUI

/// The way to the symbols on the flicks, and whether they are shown on the keys (a section of the settings screen)
struct FlickSymbolsSection: View {
    /// The number of changed flicks (reloaded when coming back from the screen)
    @Binding var changeCount: Int
    @Binding var showsHints: Bool

    var body: some View {
        Section {
            NavigationLink {
                FlickSymbolsView()
                    .onDisappear { changeCount = KeyboardSettings.flickSymbols.changes.count }
            } label: {
                LabeledContent("フリックの記号", value: changeCount == 0 ? "標準" : "\(changeCount)個変更")
            }
            .accessibilityIdentifier("flick-symbols")
            Toggle("フリックの記号をキーに薄く出す", isOn: $showsHints)
                .accessibilityIdentifier("flick-symbol-hints")
        } footer: {
            Text("かなの「や」などの記号と、QWERTYの英字のキーを上下左右にフリックして出す文字を選べます。薄く出すと、「や」の「」のように、キーに書かれていない記号が右上に小さく見えます。")
        }
        .onChange(of: showsHints) { _, isOn in
            KeyboardSettings.flickSymbolHints = isOn
        }
    }
}

/// Choosing the symbols of the flicks: tap a key in the picture of the keyboard, then a direction and its symbol
struct FlickSymbolsView: View {
    @State private var symbols = KeyboardSettings.flickSymbols
    @State private var page: FlickSensitivity.Page = .kana
    /// The labels of the chosen key without any change
    @State private var selected: [String]?
    @State private var direction = 1
    @State private var text = ""
    @State private var isConfirmingResetAll = false
    /// What the QWERTY letters flick to without any change depends on these
    private let digits = KeyboardSettings.qwertyFlickDigits
    private let uppercase = KeyboardSettings.qwertyFlickUppercase

    /// The rows of the picture, as the labels of the keys without any change. A key with only a title cannot be changed
    private static let kanaRows: [[[String]]] = KanaTable.kanaRows + [[["゛゜小"], KanaTable.wa, KanaTable.punctuation]]
    private static let qwertyRows: [[String]] = ["qwertyuiop", "asdfghjkl.", "zxcvbnm"].map { row in row.map { String($0) } }

    private static let kanaChoices = unique(
        ["「", "」", "『", "』", "（", "）", "【", "】", "〈", "〉", "《", "》", "、", "。", "，", "．", "？", "！", "・", "：", "；", "…", "〜", "ー", "※"]
            + qwertyChoices
    )
    private static let qwertyChoices = unique(
        SymbolLayout.defaultSymbols.joined().joined() + SymbolLayout.extraSymbols
    )

    private static func unique(_ symbols: [String]) -> [String] {
        var seen: Set<String> = []
        return symbols.filter { seen.insert($0).inserted }
    }

    var body: some View {
        Form {
            Section {
                TextField("ここで打って試せます", text: $text, axis: .vertical)
                    .accessibilityIdentifier("flick-symbols-try")
            } header: {
                DescribedSectionHeader(
                    title: "試し打ち",
                    description: "変えた記号は、次にキーボードを出したときから使われます。"
                )
            }
            pictureSection
            if let selected {
                keySection(selected)
            }
            if !symbols.changes.isEmpty {
                Section {
                    Button("すべて標準に戻す", role: .destructive) { isConfirmingResetAll = true }
                        .accessibilityIdentifier("flick-symbols-reset-all")
                }
            }
        }
        .navigationTitle("フリックの記号")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: symbols) { _, symbols in
            KeyboardSettings.flickSymbols = symbols
        }
        .onChange(of: page) { _, _ in selected = nil }
        .confirmationDialog("フリックの記号を標準に戻しますか？", isPresented: $isConfirmingResetAll, titleVisibility: .visible) {
            Button("標準に戻す", role: .destructive) { symbols = FlickSymbols() }
                .accessibilityIdentifier("flick-symbols-reset-all-confirm")
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("かなとQWERTYのすべてのキーが、最初の記号に戻ります。")
        }
    }

    // MARK: - The picture of the keyboard

    private var pictureSection: some View {
        Section {
            Picker("キーボード", selection: $page) {
                Text("かな").tag(FlickSensitivity.Page.kana)
                Text("QWERTY").tag(FlickSensitivity.Page.qwerty)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("flick-symbols-page")
            keyPicture
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
        } footer: {
            Text(page == .kana
                ? "変えるキーをタップして選びます。変えられるのは、記号が入っているキーだけです。"
                : "変えるキーをタップして選びます。右上の小さい文字はフリックで出る文字です。左右は隣のキーに触れやすいので、間違えるときは「キーごとの感度」で鈍めにしてください。")
        }
    }

    private var keyPicture: some View {
        let gap: CGFloat = 4
        return GeometryReader { geometry in
            let letterWidth = max((geometry.size.width - gap * 9) / 10, 0)
            VStack(spacing: gap) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(row, id: \.self) { original in
                            keyButton(original).frame(width: page == .qwerty ? letterWidth : nil)
                        }
                    }
                }
            }
            .frame(width: geometry.size.width)
        }
        .frame(height: (SymbolPictureKey.height + gap) * CGFloat(rows.count) - gap)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray5)))
    }

    private var rows: [[[String]]] {
        guard page == .qwerty else { return Self.kanaRows }
        return Self.qwertyRows.map { row in
            row.map { FlickSymbols.qwertyOriginal(key: $0, digits: digits, uppercase: uppercase) }
        }
    }

    private func keyID(_ original: [String]) -> String {
        FlickSensitivity.keyID(page: page, center: original[0])
    }

    private func keyButton(_ original: [String]) -> some View {
        let keyID = keyID(original)
        let labels = symbols.labels(original, page: page)
        let isPunctuation = page == .kana && original == KanaTable.punctuation
        let hint = page == .qwerty ? FlickSymbols.hint(labels) : isPunctuation ? nil : FlickSymbols.kanaHint(labels)
        let isSelected = original == selected
        return Button {
            selected = original
            direction = FlickSymbols.directions(of: keyID).first ?? 1
        } label: {
            SymbolPictureKey(
                title: isPunctuation ? FlickSymbols.punctuationTitle(labels) : labels[0],
                hint: hint ?? "",
                isSelected: isSelected,
                isEnabled: !FlickSymbols.directions(of: keyID).isEmpty
            )
        }
        .buttonStyle(.plain)
        .disabled(FlickSymbols.directions(of: keyID).isEmpty)
        .accessibilityLabel(labels[0])
        .accessibilityValue(symbols.isChanged(keyID) ? "変更あり" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("flick-symbol-key-\(original[0])")
    }

    // MARK: - The chosen key

    private func keySection(_ original: [String]) -> some View {
        let keyID = keyID(original)
        return Section {
            SymbolChooser(
                labels: symbols.labels(original, page: page),
                directions: FlickSymbols.directions(of: keyID),
                choices: page == .kana ? Self.kanaChoices : Self.qwertyChoices,
                identifier: "flick-symbol",
                direction: $direction
            ) { symbol in
                symbols.set(symbol, at: .init(keyID: keyID, direction: direction), original: original[direction])
            }
            if symbols.isChanged(keyID) {
                Button("このキーを標準に戻す") { symbols.reset(keyID) }
                    .accessibilityIdentifier("flick-symbol-reset-key")
            }
        } header: {
            DescribedSectionHeader(
                title: "「\(original[0])」のキー",
                description: "フリックの向きを選んでから、入れる記号を選びます。"
            )
        }
    }
}

#Preview {
    NavigationStack {
        FlickSymbolsView()
    }
}
