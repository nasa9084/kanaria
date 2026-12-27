import SwiftUI

/// The way to the symbols on the flicks, and whether they are shown on the keys (a section of the settings screen)
struct FlickSymbolsSection: View {
    /// The number of changed flicks (reloaded when coming back from the screen)
    @Binding var changeCount: Int
    @Binding var showsHints: Bool
    @State private var punctuation = KeyboardSettings.flickSymbols.punctuation

    var body: some View {
        Section {
            Picker("句読点", selection: $punctuation) {
                ForEach(FlickSymbols.punctuationPairs, id: \.self) { Text($0).tag($0) }
                // Changed one by one in the screen below
                if !FlickSymbols.punctuationPairs.contains(punctuation) {
                    Text(punctuation).tag(punctuation)
                }
            }
            .accessibilityIdentifier("punctuation")
            NavigationLink {
                FlickSymbolsView()
                    .onDisappear {
                        changeCount = KeyboardSettings.flickSymbols.changes.count
                        punctuation = KeyboardSettings.flickSymbols.punctuation
                    }
            } label: {
                LabeledContent("フリックの記号", value: changeCount == 0 ? "標準" : "\(changeCount)個変更")
            }
            .accessibilityIdentifier("flick-symbols")
            Toggle("フリックの記号をキーに薄く出す", isOn: $showsHints)
                .accessibilityIdentifier("flick-symbol-hints")
        }
        .onChange(of: punctuation) { _, punctuation in
            var symbols = KeyboardSettings.flickSymbols
            guard punctuation != symbols.punctuation else { return }
            symbols.setPunctuation(punctuation)
            KeyboardSettings.flickSymbols = symbols
            changeCount = symbols.changes.count
        }
        .onChange(of: showsHints) { _, isOn in
            KeyboardSettings.flickSymbolHints = isOn
        }
    }
}

/// Choosing the symbols of the flick keyboard and of the QWERTY letters' flicks: tap a key in the picture of the keyboard,
/// then a direction and its symbol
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
    /// "," is next to the letters only on wide screens (QwertyKeys.wideLetters)
    private let showsComma = DeviceModel.mayFold(DeviceModel.identifier)

    /// The rows of the picture, as the labels of the keys without any change. A key with only a title cannot be changed
    private static let kanaRows: [[[String]]] = KanaTable.kanaRows + [[[KanaTable.modifier[0]], KanaTable.wa, KanaTable.punctuation]]
    private static let englishRows: [[[String]]] =
        KanaTable.englishRows + [[["⇧"], KanaTable.quotes, KanaTable.englishPunctuation]]
    private static let numberRows: [[[String]]] =
        KanaTable.numberRows + [[KanaTable.brackets, KanaTable.zero, KanaTable.dots]]

    private static let kanaChoices = unique(
        ["「", "」", "『", "』", "（", "）", "【", "】", "〈", "〉", "《", "》", "、", "。", "，", "．", "？", "！", "・", "：", "；", "…", "〜", "ー", "※"]
            + qwertyChoices
    )
    /// The page's own symbols first
    private static let numberChoices = unique(
        numberRows.joined().joined().filter { !$0.isEmpty && !("0"..."9").contains($0) } + kanaChoices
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
            Text("かな・英字・数字・QWERTYのすべてのキーが、最初の記号に戻ります。")
        }
    }

    // MARK: - The picture of the keyboard

    private var pictureSection: some View {
        Section {
            Picker("キーボード", selection: $page) {
                ForEach(FlickSensitivity.Page.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("flick-symbols-page")
            keyPicture
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
        } footer: {
            Text("変えるキーをタップしてください。")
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
        switch page {
        case .kana: return Self.kanaRows
        case .english: return Self.englishRows
        case .number: return Self.numberRows
        case .qwerty:
            return ["qwertyuiop", "asdfghjkl.", showsComma ? "zxcvbnm," : "zxcvbnm"].map { row in
                row.map { FlickSymbols.qwertyOriginal(key: String($0), digits: digits, uppercase: uppercase) }
            }
        }
    }

    private func keyID(_ original: [String]) -> String {
        FlickSensitivity.keyID(page: page, center: original[0])
    }

    /// What is written on the key, as on the keyboard: all its characters on the keys of letters and symbols
    private func title(_ original: [String], _ labels: [String]) -> String {
        switch page {
        case .kana: original == KanaTable.punctuation ? FlickSymbols.punctuationTitle(labels) : labels[0]
        case .english: FlickSymbols.symbolKeyTitle(labels)
        case .number: FlickSymbols.directions(of: keyID(original)).contains(0) ? FlickSymbols.symbolKeyTitle(labels) : labels[0]
        case .qwerty: labels[0]
        }
    }

    /// The small characters in the corner: the symbols that are not in the title
    private func hint(_ original: [String], _ labels: [String]) -> String {
        switch page {
        case .kana: original == KanaTable.punctuation ? "" : FlickSymbols.kanaHint(labels) ?? ""
        case .english: ""
        case .number: title(original, labels) == labels[0] ? labels.dropFirst().joined() : ""
        case .qwerty: FlickSymbols.hint(labels) ?? ""
        }
    }

    private var choices: [String] {
        switch page {
        case .kana: Self.kanaChoices
        case .number: Self.numberChoices
        case .english, .qwerty: Self.qwertyChoices
        }
    }

    private func keyButton(_ original: [String]) -> some View {
        let keyID = keyID(original)
        let labels = symbols.labels(original, page: page)
        let isSelected = original == selected
        return Button {
            selected = original
            direction = FlickSymbols.directions(of: keyID).first ?? 1
        } label: {
            SymbolPictureKey(
                title: title(original, labels),
                hint: hint(original, labels),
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
                choices: choices,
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
            DescribedSectionHeader(title: "「\(original[0])」のキー")
        }
    }
}

#Preview {
    NavigationStack {
        FlickSymbolsView()
    }
}
