import SwiftUI

/// The switch for romaji on QWERTY and the order of the globe key, among the keyboard's settings
struct RomajiSection: View {
    @State private var isOn = RomajiSetting.isOn
    @State private var order = RomajiSetting.boardOrder

    var body: some View {
        Section {
            Toggle("QWERTYで日本語をローマ字入力", isOn: $isOn)
                .accessibilityIdentifier("romaji")
            if isOn {
                ForEach(order) { board in
                    HStack {
                        Text(title(board))
                        Spacer()
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                }
                .onMove { order.move(fromOffsets: $0, toOffset: $1) }
            }
        } footer: {
            if isOn {
                Text("地球儀キーをタップすると、上から順に切り替わります。長押ししてドラッグすると、並べ替えられます。")
            }
        }
        .onChange(of: isOn) { _, isOn in
            RomajiSetting.isOn = isOn
        }
        .onChange(of: order) { _, order in
            RomajiSetting.boardOrder = order
        }
    }

    private func title(_ board: KeyboardBoard) -> String {
        switch board {
        case .flick: "フリック"
        case .qwerty: "QWERTY（英語）"
        case .romaji: "QWERTY（ローマ字）"
        }
    }
}
