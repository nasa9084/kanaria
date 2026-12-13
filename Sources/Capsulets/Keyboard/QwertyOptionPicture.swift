import SwiftUI

/// A small picture of the QWERTY keys showing what a setting does when it is on.
/// Drawn in full while the setting is on, faded while it is off
struct QwertyOptionPicture: View {
    enum Option {
        /// The 1–0 row above the letters
        case numberRow
        /// Flicking the top row down types its digit
        case flickDigits
        /// Flicking a letter up types its capital
        case flickUppercase
    }

    let option: Option
    let isOn: Bool
    let accentHex: String

    private var accent: Color { Color(hex: accentHex) }
    private static let topRow = Array("qwertyuiop").map(String.init)
    private static let middleRow = Array("asdfghjkl").map(String.init)

    var body: some View {
        content
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 8))
            .opacity(isOn ? 1 : 0.45)
            .animation(.easeInOut(duration: 0.2), value: isOn)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch option {
        case .numberRow:
            VStack(spacing: 3) {
                row((1...10).map { String($0 % 10) }, highlighted: true)
                row(Self.topRow)
                row(Self.middleRow)
            }
        case .flickDigits:
            HStack(alignment: .bottom, spacing: 10) {
                VStack(spacing: 3) {
                    row(Self.topRow, digits: true)
                    row(Self.middleRow)
                }
                flick(from: "w", to: "2", up: false)
            }
        case .flickUppercase:
            HStack(alignment: .bottom, spacing: 10) {
                VStack(spacing: 3) {
                    row(Self.topRow)
                    row(Self.middleRow)
                }
                flick(from: "a", to: "A", up: true)
            }
        }
    }

    private func row(_ labels: [String], highlighted: Bool = false, digits: Bool = false) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                key(label, highlighted: highlighted)
                    .overlay(alignment: .topTrailing) {
                        if digits {
                            Text(String((index + 1) % 10))
                                .font(.system(size: 6, weight: .semibold))
                                .foregroundStyle(accent)
                                .padding(.top, 1)
                                .padding(.trailing, 1.5)
                        }
                    }
            }
        }
        .frame(maxWidth: 200)
    }

    private func key(_ label: String, highlighted: Bool = false) -> some View {
        Text(label)
            .font(.system(size: 10))
            .foregroundStyle(highlighted ? .white : .primary)
            .frame(maxWidth: .infinity)
            .frame(height: 20)
            .background(highlighted ? accent : Color(.systemBackground), in: RoundedRectangle(cornerRadius: 3))
    }

    /// One key being flicked: the key, an arrow, and what comes out
    private func flick(from: String, to: String, up: Bool) -> some View {
        let result = Text(to)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 26, height: 26)
            .background(accent, in: RoundedRectangle(cornerRadius: 5))
        let arrow = Image(systemName: up ? "arrow.up" : "arrow.down")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(accent)
        let source = key(from).frame(width: 26)
        return VStack(spacing: 2) {
            if up {
                result
                arrow
                source
            } else {
                source
                arrow
                result
            }
        }
    }
}

#Preview {
    Form {
        QwertyOptionPicture(option: .numberRow, isOn: true, accentHex: "3478F6")
        QwertyOptionPicture(option: .flickDigits, isOn: true, accentHex: "3478F6")
        QwertyOptionPicture(option: .flickUppercase, isOn: false, accentHex: "3478F6")
    }
}
