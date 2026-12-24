import SwiftUI

/// Choosing the keyboard's position by a picture of how it looks (left, center, right, full width, both sides).
/// Each choice is a small screen (a wide one, or the outer screen of the iPhone Duo) with the keyboard drawn where it will be
struct WideAlignmentPicker: View {
    enum Layout {
        case flick, qwerty
    }

    enum Screen {
        /// A wide screen, such as the inner screen of the iPhone Duo, with the width (pt) of the keyboard when narrowed
        /// and the space (pt) between the two sides
        case wide(keyboardWidth: Double, gap: Double)
        /// The outer screen of the iPhone Duo, with the width (pt) of the keyboard when narrowed
        case outer(keyboardWidth: Double)

        var choices: [KeyboardSettings.WideAlignment] {
            switch self {
            case .wide: KeyboardSettings.WideAlignment.allCases
            case .outer: KeyboardSettings.outerAlignmentChoices
            }
        }

        /// Width / height of the picture
        var aspectRatio: CGFloat {
            switch self {
            case .wide: 4 / 3
            case .outer: 466 / 678
            }
        }

        /// The narrowed keyboard's share of the screen's width
        var narrowShare: CGFloat {
            switch self {
            case .wide(let keyboardWidth, _): keyboardWidth / Self.wideScreenWidth
            case .outer(let keyboardWidth): keyboardWidth / 466
            }
        }

        /// The share of each side when the keys are on both sides (offered only on a wide screen)
        var sideShare: CGFloat {
            switch self {
            case .wide(_, let gap): (1 - gap / Self.wideScreenWidth) / 2
            case .outer: 0.5
            }
        }

        /// The width the inner screen of the iPhone Duo gives a keyboard (about 790pt)
        private static let wideScreenWidth: Double = 790

        /// The keyboard's share of the screen's height
        var keyboardShare: CGFloat {
            switch self {
            case .wide: 0.48
            case .outer: 0.44
            }
        }
    }

    let title: String
    let layout: Layout
    let screen: Screen
    @Binding var selection: KeyboardSettings.WideAlignment
    /// The color chosen for the keyboard (the frame around the chosen picture)
    let accentHex: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.lineSeed(.subheadline))
            HStack(spacing: 8) {
                ForEach(screen.choices, id: \.self) { alignment in
                    option(alignment)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private func option(_ alignment: KeyboardSettings.WideAlignment) -> some View {
        let isSelected = alignment == selection
        return Button {
            selection = alignment
        } label: {
            VStack(spacing: 4) {
                ScreenPicture(screen: screen, alignment: alignment, layout: layout, isSelected: isSelected, accent: Color(hex: accentHex))
                Text(alignment.title)
                    .font(.lineSeed(.caption2))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        // Several buttons in one Form row: without this, a tap anywhere in the row presses them all
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(alignment.title)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("\(identifier)-\(alignment.rawValue)")
    }
}

/// A screen with the keyboard at the bottom
private struct ScreenPicture: View {
    let screen: WideAlignmentPicker.Screen
    let alignment: KeyboardSettings.WideAlignment
    let layout: WideAlignmentPicker.Layout
    let isSelected: Bool
    let accent: Color

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let inset: CGFloat = 3
            let inner = CGSize(width: size.width - inset * 2, height: size.height - inset * 2)
            let keyboardWidth = alignment.isNarrowed ? inner.width * screen.narrowShare : inner.width
            let keyboardHeight = inner.height * screen.keyboardShare
            ZStack(alignment: Alignment(horizontal: alignment.alignment.horizontal, vertical: .bottom)) {
                Color.clear
                Group {
                    if alignment == .both {
                        HStack(spacing: 0) {
                            KeysPicture(layout: layout, isHalf: true)
                                .frame(width: inner.width * screen.sideShare)
                            Spacer(minLength: 0)
                            KeysPicture(layout: layout, isHalf: true)
                                .frame(width: inner.width * screen.sideShare)
                        }
                    } else {
                        KeysPicture(layout: layout)
                    }
                }
                .frame(width: keyboardWidth, height: keyboardHeight)
                .background(Color(.systemGray4), in: RoundedRectangle(cornerRadius: 3))
            }
            .frame(width: inner.width, height: inner.height)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .position(x: size.width / 2, y: size.height / 2)
        }
        .aspectRatio(screen.aspectRatio, contentMode: .fit)
        .background(Color(.systemGray6), in: RoundedRectangle(cornerRadius: 7))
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
        .accessibilityHidden(true)
    }
}

/// The keys, drawn small: the flick keyboard's 5 columns by 4 rows, or QWERTY's rows of letters
private struct KeysPicture: View {
    let layout: WideAlignmentPicker.Layout
    /// One side of the keyboard with keys on both sides: all the flick keys, or half of QWERTY
    var isHalf = false

    /// Number of keys in each row
    private var rows: [Int] {
        switch layout {
        case .flick: [5, 5, 5, 5]
        case .qwerty: isHalf ? [5, 5, 4, 1] : [10, 9, 7, 3]
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let gap: CGFloat = 1
            let pad: CGFloat = 2
            let rowHeight = (geometry.size.height - pad * 2 - gap * CGFloat(rows.count - 1)) / CGFloat(rows.count)
            // Every row uses the key width of the fullest row (so shorter rows are centered, as on the real keyboard)
            let columns = CGFloat(rows.max() ?? 1)
            let keyWidth = (geometry.size.width - pad * 2 - gap * (columns - 1)) / columns
            VStack(spacing: gap) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, count in
                    HStack(spacing: gap) {
                        ForEach(0..<count, id: \.self) { column in
                            RoundedRectangle(cornerRadius: 1)
                                .fill(Color(.systemBackground))
                                .frame(width: width(row: index, column: column, count: count, keyWidth: keyWidth, gap: gap, columns: columns),
                                       height: max(rowHeight, 0))
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    /// QWERTY's bottom row has a wide space bar in the middle
    private func width(row: Int, column: Int, count: Int, keyWidth: CGFloat, gap: CGFloat, columns: CGFloat) -> CGFloat {
        let width: CGFloat
        if layout == .qwerty && isHalf && row == rows.count - 1 {
            width = keyWidth * columns + gap * (columns - 1)
        } else if layout == .qwerty && row == rows.count - 1 && column == 1 {
            width = keyWidth * (columns - 4) + gap * (columns - 5)
        } else if layout == .qwerty && row == rows.count - 1 {
            width = keyWidth * 2 + gap
        } else {
            width = keyWidth
        }
        return max(width, 0)
    }
}

#Preview {
    @Previewable @State var flick: KeyboardSettings.WideAlignment = .center
    @Previewable @State var qwerty: KeyboardSettings.WideAlignment = .stretch
    Form {
        WideAlignmentPicker(title: "フリック", layout: .flick, screen: .wide(keyboardWidth: 440, gap: 150), selection: $flick, accentHex: "3478F6", identifier: "flick")
        WideAlignmentPicker(title: "QWERTY", layout: .qwerty, screen: .wide(keyboardWidth: 440, gap: 150), selection: $qwerty, accentHex: "3478F6", identifier: "qwerty")
    }
}
