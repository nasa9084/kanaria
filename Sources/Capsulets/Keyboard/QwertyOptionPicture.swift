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
            // "w" flicked down: the key stretches down over the row below with "2" in it, as on the real keyboard
            VStack(spacing: Self.rowGap) {
                row(Self.topRow, digits: true, flick: Flick(index: 1, result: "2", up: false))
                    .zIndex(1)
                row(Self.middleRow)
            }
        case .flickUppercase:
            // "a" flicked up: the key stretches up over the row above with "A" in it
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
                key(label)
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

    private func key(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 10))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .frame(height: Self.keyHeight)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 3))
    }

    /// A flicked key as the keyboard draws it: the key stretches over the next row in the keyboard's color, with what comes out in that row
    private func bubble(_ flick: Flick) -> some View {
        let distance = Self.keyHeight + Self.rowGap
        return RoundedRectangle(cornerRadius: 3)
            .fill(accent)
            .frame(height: Self.keyHeight + distance)
            .overlay(alignment: flick.up ? .top : .bottom) {
                Text(flick.result)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(height: Self.keyHeight)
            }
            .offset(y: (flick.up ? -distance : distance) / 2)
    }
}

#Preview {
    Form {
        QwertyOptionPicture(option: .numberRow, isOn: true, accentHex: "3478F6")
        QwertyOptionPicture(option: .flickDigits, isOn: true, accentHex: "3478F6")
        QwertyOptionPicture(option: .flickUppercase, isOn: false, accentHex: "3478F6")
    }
}
