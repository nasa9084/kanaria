import SwiftUI

/// The keyboard's position and width on the outer screen of the iPhone Duo, for each layout
struct OuterScreenSection: View {
    @Binding var alignment: KeyboardSettings.WideAlignment
    @Binding var width: Double
    @Binding var qwertyAlignment: KeyboardSettings.WideAlignment
    @Binding var qwertyWidth: Double
    let accentHex: String

    /// The width is only explained while there is a slider for it
    private var showsWidth: Bool { alignment.isNarrowed || qwertyAlignment.isNarrowed }

    var body: some View {
        Section {
            WideAlignmentPicker(
                title: "フリック", layout: .flick, screen: .outer(keyboardWidth: width),
                selection: $alignment, accentHex: accentHex, identifier: "outer-alignment-flick"
            )
            // The width has no effect while the keyboard uses the full width, so it is not shown then
            if alignment.isNarrowed {
                KeyboardLengthSlider(
                    title: "フリックの幅", value: $width, range: KeyboardSettings.outerWidthRange,
                    step: KeyboardSettings.outerWidthStep, identifier: "outer-width-flick"
                )
            }
            WideAlignmentPicker(
                title: "QWERTY", layout: .qwerty, screen: .outer(keyboardWidth: qwertyWidth),
                selection: $qwertyAlignment, accentHex: accentHex, identifier: "outer-alignment-qwerty"
            )
            if qwertyAlignment.isNarrowed {
                KeyboardLengthSlider(
                    title: "QWERTYの幅", value: $qwertyWidth, range: KeyboardSettings.outerWidthRange,
                    step: KeyboardSettings.outerWidthStep, identifier: "outer-width-qwerty"
                )
            }
        } header: {
            DescribedSectionHeader {
                Text("外側の画面での位置と幅")
            } description: {
                if showsWidth { Text("400ptで、iPhone 18 Proとほぼ同じ幅になります。") }
            }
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
