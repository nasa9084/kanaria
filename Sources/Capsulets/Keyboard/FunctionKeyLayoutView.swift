import SwiftUI

/// The way to the arrangement of the function keys (a section of the settings screen)
struct FunctionKeyLayoutSection: View {
    @Binding var layout: FunctionKeyLayout

    var body: some View {
        Section {
            NavigationLink {
                FunctionKeyLayoutView(layout: $layout)
            } label: {
                LabeledContent("機能キーの場所", value: layout == FunctionKeyLayout() ? "標準" : "変更あり")
            }
            .accessibilityIdentifier("function-key-layout")
        }
    }
}

/// Arranging the function keys: tap two keys in the picture of the keyboard, and they trade places
struct FunctionKeyLayoutView: View {
    @Binding var layout: FunctionKeyLayout
    @State private var board = FunctionKeyLayout.Board.flick
    /// The key tapped first, waiting for the one to swap it with
    @State private var selected: FunctionKeyLayout.Key?
    @State private var text = ""
    @State private var pausedMode = KeyboardSettings.pausedLearningMode
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Form {
            Section {
                TextField("ここで打って試せます", text: $text, axis: .vertical)
                    .accessibilityIdentifier("function-key-try")
            } header: {
                DescribedSectionHeader(
                    title: "試し打ち",
                    description: "変えた場所は、次にキーボードを出したときから使われます。"
                )
            }
            Section {
                Picker("キーボード", selection: $board) {
                    ForEach(FunctionKeyLayout.Board.allCases) { board in
                        Text(board.title).tag(board)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("function-key-board")
                picture
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let selected {
                        Text("「\(selected.title)」と入れ替えるキーをタップしてください。もう一度同じキーをタップするとやめます。")
                    } else {
                        Text("入れ替えたい2つのキーを、順にタップしてください。")
                    }
                    if board == .qwerty {
                        Text("横に広い画面では、改行は上の段の右端に出ます。")
                    }
                }
            }
            Section {
                Button("左右をまるごと入れ替える") {
                    layout.mirror(board)
                    selected = nil
                }
                .accessibilityIdentifier("function-key-mirror")
                if layout.isChanged(board) {
                    Button("\(board.title)を標準に戻す", role: .destructive) {
                        layout.reset(board)
                        selected = nil
                    }
                    .accessibilityIdentifier("function-key-reset")
                }
            }
            learningKeySection
        }
        .onChange(of: pausedMode) { _, mode in
            KeyboardSettings.pausedLearningMode = mode
        }
        .navigationTitle("機能キーの場所")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: layout) { _, layout in
            KeyboardSettings.functionKeyLayout = layout
        }
        .onChange(of: board) { selected = nil }
    }

    /// Putting the key that stops learning on the keyboard. It takes the place of another key
    private var learningKeySection: some View {
        Section {
            Picker("学習を止めるキー", selection: Binding(
                get: { layout.replacedByLearning(on: board) },
                set: {
                    layout.replaceByLearning($0, on: board)
                    selected = nil
                }
            )) {
                Text("置かない").tag(FunctionKeyLayout.Key?.none)
                ForEach(FunctionKeyLayout.Key.replaceable, id: \.self) { key in
                    Text("「\(key.title)」の代わり").tag(FunctionKeyLayout.Key?.some(key))
                }
            }
            .accessibilityIdentifier("learning-key")
            if layout.replacedByLearning(on: board) != nil {
                Picker("止めている間", selection: $pausedMode) {
                    ForEach(KeyboardSettings.pausedLearningModeChoices) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("learning-pause-mode")
            }
        } footer: {
            if layout.replacedByLearning(on: board) != nil {
                Text("もう一度押すまで、ほかのアプリでも止まったままになります。")
            }
        }
    }

    // MARK: - The picture of the keyboard

    private static let keyHeight: CGFloat = 42
    private static let gap: CGFloat = 4

    private var picture: some View {
        GeometryReader { geometry in
            switch board {
            case .flick: flickPicture(width: geometry.size.width)
            case .qwerty: qwertyPicture(width: geometry.size.width)
            }
        }
        .frame(height: Self.keyHeight * 4 + Self.gap * 3)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray5)))
    }

    private func flickPicture(width: CGFloat) -> some View {
        let unit = max((width - Self.gap * 4) / 5, 0)
        let rows = KanaTable.kanaRows.map { $0.map { $0[0] } } + [["゛゜小", KanaTable.wa[0], "、。?!"]]
        return HStack(spacing: Self.gap) {
            column(layout.leftColumn).frame(width: unit)
            VStack(spacing: Self.gap) {
                ForEach(rows, id: \.self) { characterRow($0, width: unit) }
            }
            column(layout.rightColumn).frame(width: unit)
        }
    }

    private func column(_ keys: [FunctionKeyLayout.Key]) -> some View {
        VStack(spacing: Self.gap) {
            ForEach(keys, id: \.self) { keyButton($0) }
        }
    }

    private func qwertyPicture(width: CGFloat) -> some View {
        let unit = max((width - Self.gap * 9) / 10, 0)
        let rows = ["qwertyuiop", "asdfghjkl.", "zxcvbnm"].map { $0.map(String.init) }
        return VStack(spacing: Self.gap) {
            ForEach(rows, id: \.self) { characterRow($0, width: unit) }
            HStack(spacing: Self.gap) {
                ForEach(layout[.qwerty], id: \.self) { key in
                    // About the widths on the keyboard. The space key takes the rest
                    keyButton(key)
                        .frame(width: key == .space ? nil : key.isArrow || key == .dismiss || key == .learning ? unit : unit * 1.25)
                }
            }
        }
        .frame(width: width)
    }

    /// Character keys, which stay where they are
    private func characterRow(_ characters: [String], width: CGFloat) -> some View {
        HStack(spacing: Self.gap) {
            ForEach(characters, id: \.self) { character in
                Text(character)
                    .font(.system(size: 14))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(Color(.tertiaryLabel))
                    .frame(width: width, height: Self.keyHeight)
                    .background(RoundedRectangle(cornerRadius: 5).fill(keyColor.opacity(0.4)))
            }
        }
        .accessibilityHidden(true)
    }

    private func keyButton(_ key: FunctionKeyLayout.Key) -> some View {
        let isSelected = key == selected
        return Button {
            tapped(key)
        } label: {
            keyLabel(key)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity)
                .frame(height: Self.keyHeight)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(RoundedRectangle(cornerRadius: 5).fill(isSelected ? Color.accentColor : keyColor))
                .contentShape(Rectangle())
        }
        // Several buttons in one Form row: without this, a tap anywhere in the row presses them all
        .buttonStyle(.plain)
        .accessibilityLabel(key.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("function-key-\(key.rawValue)")
    }

    /// What the key shows on the keyboard
    @ViewBuilder private func keyLabel(_ key: FunctionKeyLayout.Key) -> some View {
        switch key {
        case .dismiss: symbol("keyboard.chevron.compact.down")
        case .cursorLeft: symbol("arrow.left")
        case .cursorRight: symbol("arrow.right")
        case .switchTab: caption(board == .flick ? "ABC" : "123")
        case .globe: symbol("globe")
        case .learning: symbol("eye")
        case .delete: symbol("delete.left")
        case .space: caption(board == .flick ? "空白" : "space")
        case .enter:
            if board == .flick {
                caption("改行")
            } else {
                symbol("return")
            }
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 15))
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 13))
    }

    private var keyColor: Color {
        colorScheme == .dark ? Color(.systemGray2) : Color.white
    }

    private func tapped(_ key: FunctionKeyLayout.Key) {
        guard let first = selected else {
            selected = key
            return
        }
        // Tapping the same key again only cancels
        layout.swap(first, key, on: board)
        selected = nil
    }
}

#Preview {
    @Previewable @State var layout = FunctionKeyLayout()
    NavigationStack {
        FunctionKeyLayoutView(layout: $layout)
    }
}
