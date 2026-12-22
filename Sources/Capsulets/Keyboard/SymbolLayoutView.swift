import SwiftUI

/// The way to the arrangement of the QWERTY numbers/symbols pages (a section of the settings screen)
struct SymbolLayoutSection: View {
    /// The number of changed keys (reloaded when coming back from the screen)
    @Binding var changeCount: Int

    var body: some View {
        Section {
            NavigationLink {
                SymbolLayoutView()
                    .onDisappear { changeCount = KeyboardSettings.symbolLayout.changes.count }
            } label: {
                LabeledContent("QWERTYの記号の並び", value: changeCount == 0 ? "標準" : "\(changeCount)個変更")
            }
            .accessibilityIdentifier("symbol-layout")
        } footer: {
            Text("「123」と「#+=」のページのキーの記号を選び直したり、入れ替えたりできます。フリックで出す記号も足せます。")
        }
    }
}

/// Arranging the symbols: tap a key in the picture of the page, then choose its symbols or the key to swap it with
struct SymbolLayoutView: View {
    @State private var layout = KeyboardSettings.symbolLayout
    @State private var page = 0
    @State private var selected: SymbolLayout.Position?
    /// The direction whose symbol is being chosen, in the order of SymbolLayout.Key.labels (0: tap)
    @State private var direction = 0
    /// Waiting for a tap on the key to swap the selected one with
    @State private var isSwapping = false
    @State private var customSymbol = ""
    @State private var text = ""
    @State private var isConfirmingResetAll = false
    @Environment(\.colorScheme) private var colorScheme

    private static let pageTitles = ["123", "#+="]
    private static let directionTitles = ["タップ", "左", "上", "右", "下"]
    /// The symbols to choose from: the default ones, then the extra ones, each once
    private static let choices: [String] = {
        var seen: Set<String> = []
        return (SymbolLayout.defaultSymbols.joined().joined() + SymbolLayout.extraSymbols).filter { seen.insert($0).inserted }
    }()

    var body: some View {
        Form {
            Section {
                TextField("ここで打って試せます", text: $text, axis: .vertical)
                    .accessibilityIdentifier("symbol-layout-try")
            } header: {
                Text("試し打ち")
            } footer: {
                Text("変えた並びは、次にキーボードを出したときから使われます。")
            }
            pictureSection
            if let selected {
                if isSwapping {
                    Section {
                        Button("入れ替えをやめる") {
                            isSwapping = false
                            page = selected.page
                        }
                            .accessibilityIdentifier("symbol-swap-cancel")
                    }
                } else {
                    keySection(selected)
                }
            }
            if !layout.changes.isEmpty {
                Section {
                    Button("すべて標準の並びに戻す", role: .destructive) { isConfirmingResetAll = true }
                        .accessibilityIdentifier("symbol-reset-all")
                }
            }
        }
        .navigationTitle("記号の並び")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: layout) { _, layout in
            KeyboardSettings.symbolLayout = layout
        }
        // While swapping, the other key can be on the other page
        .onChange(of: page) { _, page in if !isSwapping, selected?.page != page { selected = nil } }
        .confirmationDialog("記号の並びを標準に戻しますか？", isPresented: $isConfirmingResetAll, titleVisibility: .visible) {
            Button("標準に戻す", role: .destructive) {
                layout = SymbolLayout()
                selected = nil
                isSwapping = false
            }
            .accessibilityIdentifier("symbol-reset-all-confirm")
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("2つのページのすべてのキーが、最初の記号に戻ります。")
        }
    }

    // MARK: - The picture of the page

    private var pictureSection: some View {
        Section {
            Picker("ページ", selection: $page) {
                ForEach(Self.pageTitles.indices, id: \.self) { page in
                    Text(Self.pageTitles[page]).tag(page)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("symbol-page")
            keyPicture
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if isSwapping, let selected {
                    Text("「\(layout[selected].center)」と入れ替えるキーをタップしてください。もう一方のページのキーも選べます。")
                } else {
                    Text("キーをタップして選びます。右上の小さい文字はフリックで出る記号です。")
                }
                if !layout.missingSymbols.isEmpty {
                    Text("どのキーにもない標準の記号: \(layout.missingSymbols.joined(separator: " "))")
                        .accessibilityIdentifier("symbol-missing")
                }
            }
        }
    }

    private var keyPicture: some View {
        GeometryReader { geometry in
            let gap: CGFloat = 4
            let keyWidth = max((geometry.size.width - gap * 9) / 10, 0)
            VStack(spacing: gap) {
                ForEach(SymbolLayout.positions(page: page), id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(row, id: \.self) { position in
                            keyButton(position).frame(width: keyWidth)
                        }
                    }
                }
            }
            .frame(width: geometry.size.width)
        }
        .frame(height: Self.keyHeight * 3 + 8)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray5)))
    }

    private static let keyHeight: CGFloat = 42

    private func keyButton(_ position: SymbolLayout.Position) -> some View {
        let key = layout[position]
        let isSelected = position == selected
        return Button {
            tapped(position)
        } label: {
            Text(key.center)
                .font(.system(size: 17))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity)
                .frame(height: Self.keyHeight)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(RoundedRectangle(cornerRadius: 5).fill(isSelected ? Color.accentColor : keyColor))
                .overlay(alignment: .topTrailing) {
                    Text(key.flicks.joined())
                        .font(.system(size: 8))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(isSelected ? Color.white : Color.secondary)
                        .padding(.top, 2)
                        .padding(.trailing, 3)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(key.center)
        .accessibilityValue(layout.isChanged(position) ? "変更あり" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("symbol-key-\(position.id)")
    }

    private var keyColor: Color {
        colorScheme == .dark ? Color(.systemGray2) : Color.white
    }

    private func tapped(_ position: SymbolLayout.Position) {
        if isSwapping, let selected {
            layout.swap(selected, position)
            isSwapping = false
        }
        // After swapping, the key that was moved stays chosen, in its new place
        selected = position
        direction = 0
        customSymbol = ""
    }

    // MARK: - The chosen key

    private func keySection(_ position: SymbolLayout.Position) -> some View {
        let key = layout[position]
        return Section {
            // Above the long list of symbols, so that it is seen without scrolling
            Button("ほかのキーと入れ替える") { isSwapping = true }
                .accessibilityIdentifier("symbol-swap")
            HStack(spacing: 6) {
                ForEach(Self.directionTitles.indices, id: \.self) { index in
                    directionButton(index, symbol: key.labels[index])
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 38), spacing: 6)], spacing: 6) {
                ForEach(Self.choices, id: \.self) { symbol in
                    choiceButton(symbol, isSelected: key.labels[direction] == symbol, position: position)
                }
            }
            HStack {
                TextField("ほかの文字（1文字）", text: $customSymbol)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("symbol-custom")
                Button("入れる") {
                    set(customSymbol, at: position)
                    customSymbol = ""
                }
                .buttonStyle(.borderless)
                .disabled(!SymbolLayout.isSymbol(customSymbol))
                .accessibilityIdentifier("symbol-custom-set")
            }
            if direction != 0, !key.labels[direction].isEmpty {
                Button("\(Self.directionTitles[direction])フリックの記号を外す") { set("", at: position) }
                    .accessibilityIdentifier("symbol-remove-flick")
            }
            if layout.isChanged(position) {
                Button("このキーを標準に戻す") { layout.reset(position) }
                    .accessibilityIdentifier("symbol-reset-key")
            }
        } header: {
            Text("「\(key.center)」のキー")
        } footer: {
            Text("タップか、フリックの向きを選んでから、入れる記号を選びます。入れ替えると、フリックの記号も一緒に移ります。")
        }
    }

    private func directionButton(_ index: Int, symbol: String) -> some View {
        let isSelected = index == direction
        return Button {
            direction = index
        } label: {
            VStack(spacing: 2) {
                Text(symbol.isEmpty ? " " : symbol)
                    .font(.system(size: 18))
                Text(Self.directionTitles[index])
                    .font(.lineSeed(.caption2))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(.systemGray5)))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
            }
            .contentShape(Rectangle())
        }
        // Several buttons in one Form row: without this, a tap anywhere in the row presses them all
        .buttonStyle(.plain)
        .accessibilityLabel(index == 0 ? "タップ" : "\(Self.directionTitles[index])フリック")
        .accessibilityValue(symbol.isEmpty ? "なし" : symbol)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("symbol-direction-\(index)")
    }

    private func choiceButton(_ symbol: String, isSelected: Bool, position: SymbolLayout.Position) -> some View {
        Button {
            set(symbol, at: position)
        } label: {
            Text(symbol)
                .font(.system(size: 17))
                .frame(maxWidth: .infinity, minHeight: 38)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(RoundedRectangle(cornerRadius: 5).fill(isSelected ? Color.accentColor : Color(.systemGray6)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("symbol-choice-\(symbol)")
    }

    private func set(_ symbol: String, at position: SymbolLayout.Position) {
        if let key = layout[position].setting(symbol, direction: direction) {
            layout[position] = key
        }
    }
}

#Preview {
    NavigationStack {
        SymbolLayoutView()
    }
}
