import SwiftUI

/// The emoji list shown inside the keyboard. Categories switch with the tabs below, and "Back" returns to the original keys
struct EmojiPicker: View {
    let state: KeyboardState
    @ObservedObject var model: EmojiModel
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.keyFont) private var keyFont

    private static let headerHeight: CGFloat = 28
    private static let tabBarHeight: CGFloat = 44
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 8)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: model.category.symbol)
                Text(model.category.title)
                Spacer()
            }
            .font(.system(size: 14))
            .foregroundStyle(Color.secondary)
            .padding(.horizontal, 12)
            .frame(height: Self.headerHeight)

            Group {
                if model.emojis.isEmpty {
                    Text("最近使った絵文字はありません")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical) {
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(model.emojis, id: \.self) { emoji in
                                Button {
                                    state.inputEmoji(emoji)
                                } label: {
                                    Text(emoji)
                                        .font(.system(size: 30))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 42)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("emoji-\(emoji)")
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                    }
                    .hidingScrollEdgeEffects()
                    // When the category changes, show it from the top
                    .id(model.category)
                }
            }
            .background(metrics.panelColor)

            HStack(spacing: 0) {
                Button {
                    state.closeEmoji()
                } label: {
                    Text("戻る").font(keyFont, size: 15)
                }
                .buttonStyle(KeyButtonStyle(color: metrics.functionColor, pressedColor: metrics.functionPressedColor, textColor: metrics.functionTextColor))
                .frame(width: 52)

                ForEach(EmojiCategory.allCases, id: \.self) { category in
                    Button {
                        state.playSound(.function)
                        model.select(category)
                    } label: {
                        Image(systemName: category.symbol)
                            .font(.system(size: 18))
                            .foregroundStyle(metrics.backgroundTextColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(model.category == category ? metrics.panelTabColor : Color.clear)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                DeleteKey(
                    flick: state.flick,
                    onDelete: { state.delete() },
                    onDeleteToLineStart: { state.deleteToLineStart() },
                    onDeleteToLineEnd: { state.deleteToLineEnd() }
                )
                .frame(width: 52)
            }
            .frame(height: Self.tabBarHeight)
            .background(metrics.panelColor)
        }
    }
}
