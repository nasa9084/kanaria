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
            VStack(spacing: Self.rowGap) {
                row((1...10).map { String($0 % 10) })
                row(Self.topRow)
                row(Self.middleRow)
            }
        case .flickDigits:
            // "w" flicked down: "2" comes out over the row below, as on the real keyboard
            VStack(spacing: Self.rowGap) {
                row(Self.topRow, digits: true, flick: Flick(index: 1, result: "2", up: false))
                    .zIndex(1)
                row(Self.middleRow)
            }
        case .flickUppercase:
            // "a" flicked up: "A" comes out over the row above
            VStack(spacing: Self.rowGap) {
                row(Self.topRow)
                row(Self.middleRow, flick: Flick(index: 0, result: "A", up: true))
                    .zIndex(1)
            }
        }
    }

    private static let keyHeight: CGFloat = 20
    private static let rowGap: CGFloat = 3

    /// A key being flicked in the picture
    private struct Flick {
        let index: Int
        let result: String
        let up: Bool
    }

    private func row(_ labels: [String], digits: Bool = false, flick: Flick? = nil) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                let flicked = flick?.index == index ? flick : nil
                key(label, pressed: flicked != nil)
                    .overlay(alignment: .topTrailing) {
                        if digits {
                            Text(String((index + 1) % 10))
                                .font(.system(size: 6, weight: .semibold))
                                .foregroundStyle(accent)
                                .padding(.top, 1)
                                .padding(.trailing, 1.5)
                        }
                    }
                    .overlay {
                        if let flicked {
                            bubble(flicked)
                        }
                    }
                    .zIndex(flicked != nil ? 1 : 0)
            }
        }
        .frame(maxWidth: 200)
    }

    private func key(_ label: String, pressed: Bool = false) -> some View {
        Text(label)
            .font(.system(size: 10))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .frame(height: Self.keyHeight)
            .background(pressed ? accent.opacity(0.25) : Color(.systemBackground), in: RoundedRectangle(cornerRadius: 3))
    }

    /// What comes out of a flicked key: shown one row up or down from the key, with an arrow from the key to it
    private func bubble(_ flick: Flick) -> some View {
        let distance = Self.keyHeight + Self.rowGap
        return ZStack {
            Text(flick.result)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(accent, in: RoundedRectangle(cornerRadius: 5))
                .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                .offset(y: flick.up ? -distance : distance)
            Image(systemName: flick.up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                .font(.system(size: 6))
                .foregroundStyle(accent)
                .offset(y: flick.up ? -(Self.keyHeight / 2 + 2) : Self.keyHeight / 2 + 2)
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
