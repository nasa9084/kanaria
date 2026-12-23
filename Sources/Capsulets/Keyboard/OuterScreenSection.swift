import SwiftUI

/// The keyboard's position and width on the outer screen of the iPhone Duo, for each layout
struct OuterScreenSection: View {
    @Binding var alignment: KeyboardSettings.WideAlignment
    @Binding var width: Double
    @Binding var qwertyAlignment: KeyboardSettings.WideAlignment
    @Binding var qwertyWidth: Double
    let accentHex: String

    /// The width is only explained while there is a slider for it
    private var footer: String {
        let width = alignment.isNarrowed || qwertyAlignment.isNarrowed ? "400ptで、iPhone 18 Proとほぼ同じ幅になります。" : ""
        return "iPhone Duoの外側の画面のとき。\(width)次にキーボードを出したときから変わります。"
    }

    var body: some View {
        Section {
            WideAlignmentPicker(
                title: "フリック", layout: .flick, screen: .outer(keyboardWidth: width),
                selection: $alignment, accentHex: accentHex, identifier: "outer-alignment-flick"
            )
            // The width has no effect while the keyboard uses the full width, so it is not shown then
            if alignment.isNarrowed {
                OuterWidthSlider(title: "フリックの幅", width: $width, identifier: "outer-width-flick")
            }
            WideAlignmentPicker(
                title: "QWERTY", layout: .qwerty, screen: .outer(keyboardWidth: qwertyWidth),
                selection: $qwertyAlignment, accentHex: accentHex, identifier: "outer-alignment-qwerty"
            )
            if qwertyAlignment.isNarrowed {
                OuterWidthSlider(title: "QWERTYの幅", width: $qwertyWidth, identifier: "outer-width-qwerty")
            }
        } header: {
            Text("外側の画面での位置と幅")
        } footer: {
            Text(footer)
        }
        // QWERTY follows the flick keyboard until it is chosen on its own (the position and the width separately)
        .onChange(of: alignment) { _, alignment in
            KeyboardSettings.outerAlignment = alignment
            qwertyAlignment = KeyboardSettings.qwertyOuterAlignment
        }
        .onChange(of: qwertyAlignment) { _, alignment in
            if alignment != KeyboardSettings.qwertyOuterAlignment {
                KeyboardSettings.qwertyOuterAlignment = alignment
            }
        }
        .onChange(of: width) { _, width in
            KeyboardSettings.outerWidth = width
            qwertyWidth = KeyboardSettings.qwertyOuterWidth
        }
        .onChange(of: qwertyWidth) { _, width in
            if width != KeyboardSettings.qwertyOuterWidth {
                KeyboardSettings.qwertyOuterWidth = width
            }
        }
    }
}

private struct OuterWidthSlider: View {
    let title: String
    @Binding var width: Double
    let identifier: String

    private var widthText: String { "\(Int(width))pt" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title, value: widthText)
            Slider(value: $width, in: KeyboardSettings.outerWidthRange, step: KeyboardSettings.outerWidthStep) {
                Text(title)
            } minimumValueLabel: {
                Text("狭い").font(.lineSeed(.caption))
            } maximumValueLabel: {
                Text("広い").font(.lineSeed(.caption))
            }
            .accessibilityIdentifier(identifier)
            .accessibilityValue(widthText)
        }
    }
}
