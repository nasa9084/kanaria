import SwiftUI

/// Choosing how the keys look (standard, flat or outline) by a small picture of each
struct KeyStylePicker: View {
    @Binding var selection: KeyboardSettings.KeyStyle
    /// The color chosen for the keyboard (the frame around the chosen picture)
    let accentHex: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("キーの見た目")
                .font(.lineSeed(.subheadline))
            HStack(spacing: 12) {
                ForEach(KeyboardSettings.KeyStyle.allCases) { style in
                    option(style)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("key-style")
    }

    private func option(_ style: KeyboardSettings.KeyStyle) -> some View {
        let isSelected = style == selection
        let accent = Color(hex: accentHex)
        return Button {
            selection = style
        } label: {
            VStack(spacing: 4) {
                KeyStylePicture(style: style)
                    .padding(6)
                    .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 7))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(isSelected ? accent : Color(.systemGray3), lineWidth: isSelected ? 2.5 : 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, accent)
                                .offset(x: 5, y: -5)
                        }
                    }
                Text(style.title)
                    .font(.lineSeed(.caption2))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        // Several buttons in one Form row: without this, a tap anywhere in the row presses them all
        .buttonStyle(.plain)
        .accessibilityLabel("キーの見た目 \(style.title)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("key-style-\(style.rawValue)")
    }
}

/// The flick keyboard's 5 columns by 4 rows, drawn small in the given look.
/// The outer columns are function keys, the middle three character keys, as on the keyboard
private struct KeyStylePicture: View {
    let style: KeyboardSettings.KeyStyle

    var body: some View {
        VStack(spacing: 3) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { column in
                        key(isFunction: column == 0 || column == 4)
                    }
                }
            }
        }
        .aspectRatio(5 / 3, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func key(isFunction: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        switch style {
        case .standard:
            shape.fill(isFunction ? Color(.systemGray4) : Color(.systemBackground))
                .shadow(color: .black.opacity(0.18), radius: 1, x: 0, y: 0.5)
        case .flat:
            shape.fill(isFunction ? Color(.systemGray5) : Color(.systemBackground))
        case .outline:
            shape.fill(isFunction ? Color.clear : Color(.systemBackground))
                .overlay { shape.strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.5) }
        }
    }
}

#Preview {
    @Previewable @State var style: KeyboardSettings.KeyStyle = .standard
    Form {
        KeyStylePicker(selection: $style, accentHex: "3478F6")
    }
}
