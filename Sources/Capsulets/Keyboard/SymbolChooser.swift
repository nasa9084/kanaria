import SwiftUI

/// Choosing the symbols of one key (rows of a Form section): the direction, then a symbol from the list or typed.
/// Used for the QWERTY symbol pages (SymbolLayoutView) and the flicks of the other keys (FlickSymbolsView)
struct SymbolChooser: View {
    /// The key's symbols, [center, left, up, right, down]
    let labels: [String]
    /// The directions that can be changed (0: the tap)
    let directions: [Int]
    let choices: [String]
    /// The start of the accessibility identifiers
    let identifier: String
    @Binding var direction: Int
    /// Put a symbol on the chosen direction ("" removes it)
    let set: (String) -> Void
    @State private var customSymbol = ""

    private static let directionTitles = ["タップ", "左", "上", "右", "下"]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.directionTitles.indices, id: \.self) { directionButton($0) }
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 38), spacing: 6)], spacing: 6) {
            ForEach(choices, id: \.self) { choiceButton($0) }
        }
        HStack {
            TextField("ほかの文字（1文字）", text: $customSymbol)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("\(identifier)-custom")
            Button("入れる") {
                set(customSymbol)
                customSymbol = ""
            }
            .buttonStyle(.borderless)
            .disabled(!SymbolLayout.isSymbol(customSymbol))
            .accessibilityIdentifier("\(identifier)-custom-set")
        }
        if direction != 0, !labels[direction].isEmpty {
            Button("\(Self.directionTitles[direction])フリックの記号を外す") { set("") }
                .accessibilityIdentifier("\(identifier)-remove-flick")
        }
    }

    private func directionButton(_ index: Int) -> some View {
        let isSelected = index == direction
        let isEnabled = directions.contains(index)
        let symbol = labels[index]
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
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        // Several buttons in one Form row: without this, a tap anywhere in the row presses them all
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(index == 0 ? "タップ" : "\(Self.directionTitles[index])フリック")
        .accessibilityValue(symbol.isEmpty ? "なし" : symbol)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("\(identifier)-direction-\(index)")
    }

    private func choiceButton(_ symbol: String) -> some View {
        let isSelected = labels[direction] == symbol
        return Button {
            set(symbol)
        } label: {
            Text(symbol)
                .font(.system(size: 17))
                .frame(maxWidth: .infinity, minHeight: 38)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(RoundedRectangle(cornerRadius: 5).fill(isSelected ? Color.accentColor : Color(.systemGray6)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("\(identifier)-choice-\(symbol)")
    }
}

/// A key in the picture of the keyboard, with the symbols of its flicks small in the corner
struct SymbolPictureKey: View {
    let title: String
    let hint: String
    let isSelected: Bool
    /// false: shown, but cannot be chosen
    var isEnabled = true
    @Environment(\.colorScheme) private var colorScheme

    static let height: CGFloat = 42

    var body: some View {
        Text(title)
            .font(.system(size: 17))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .foregroundStyle(isSelected ? Color.white : isEnabled ? Color.primary : Color.secondary)
            .background(RoundedRectangle(cornerRadius: 5).fill(isSelected ? Color.accentColor : keyColor))
            .overlay(alignment: .topTrailing) {
                Text(hint)
                    .font(.system(size: 8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                    .padding(.top, 2)
                    .padding(.trailing, 3)
            }
    }

    private var keyColor: Color {
        guard isEnabled else { return Color(.systemGray4) }
        return colorScheme == .dark ? Color(.systemGray2) : Color.white
    }
}
