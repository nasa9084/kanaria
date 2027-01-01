import SwiftUI

/// The keyboard's position on a wide screen (the inner screen of the iPhone Duo), for each layout.
/// With it, the width when narrowed, or the space between the two sides
struct WideScreenSection: View {
    @Binding var alignment: KeyboardSettings.WideAlignment
    @Binding var width: Double
    @Binding var gap: Double
    @Binding var qwertyAlignment: KeyboardSettings.WideAlignment
    @Binding var qwertyWidth: Double
    @Binding var qwertyGap: Double
    @Binding var matchesKeyWidth: Bool
    let accentHex: String

    var body: some View {
        Section {
            WideAlignmentPicker(
                title: "フリック", layout: .flick, screen: .wide(keyboardWidth: width, gap: gap, matchesKeyWidth: matchesKeyWidth),
                selection: $alignment, accentHex: accentHex, identifier: "wide-alignment-flick"
            )
            sliders(for: alignment, name: "フリック", width: $width, gap: $gap, identifier: "flick")
            WideAlignmentPicker(
                title: "QWERTY", layout: .qwerty, screen: .wide(keyboardWidth: qwertyWidth, gap: qwertyGap, matchesKeyWidth: matchesKeyWidth),
                selection: $qwertyAlignment, accentHex: accentHex, identifier: "wide-alignment-qwerty"
            )
            sliders(for: qwertyAlignment, name: "QWERTY", width: $qwertyWidth, gap: $qwertyGap, identifier: "qwerty")
            if alignment.hasCandidatesBeside || qwertyAlignment.hasCandidatesBeside {
                Toggle("候補の幅をキーと同じにする", isOn: $matchesKeyWidth)
                    .accessibilityIdentifier("candidates-match-key-width")
            }
        } header: {
            DescribedSectionHeader(title: "広い画面での位置と幅")
        }
        // QWERTY follows the flick keyboard until it is chosen on its own (the position, the width and the space separately)
        .onChange(of: alignment) { _, alignment in
            KeyboardSettings.wideAlignment = alignment
            qwertyAlignment = KeyboardSettings.qwertyWideAlignment
        }
        .onChange(of: qwertyAlignment) { _, alignment in
            if alignment != KeyboardSettings.qwertyWideAlignment {
                KeyboardSettings.qwertyWideAlignment = alignment
            }
        }
        .onChange(of: width) { _, width in
            KeyboardSettings.wideWidth = width
            qwertyWidth = KeyboardSettings.qwertyWideWidth
        }
        .onChange(of: qwertyWidth) { _, width in
            if width != KeyboardSettings.qwertyWideWidth {
                KeyboardSettings.qwertyWideWidth = width
            }
        }
        .onChange(of: gap) { _, gap in
            KeyboardSettings.sideGap = gap
            qwertyGap = KeyboardSettings.qwertySideGap
        }
        .onChange(of: matchesKeyWidth) { _, matches in
            KeyboardSettings.candidatesMatchKeyWidth = matches
        }
        .onChange(of: qwertyGap) { _, gap in
            if gap != KeyboardSettings.qwertySideGap {
                KeyboardSettings.qwertySideGap = gap
            }
        }
    }

    /// Only the slider that has an effect in the chosen position (none at the full width)
    @ViewBuilder
    private func sliders(
        for alignment: KeyboardSettings.WideAlignment, name: String, width: Binding<Double>, gap: Binding<Double>, identifier: String
    ) -> some View {
        if alignment.usesWidth {
            KeyboardLengthSlider(
                title: "\(name)の幅", value: width, range: KeyboardSettings.wideWidthRange,
                step: KeyboardSettings.wideWidthStep, identifier: "wide-width-\(identifier)"
            )
        } else if alignment == .both {
            KeyboardLengthSlider(
                title: "\(name)の左右の間隔", value: gap, range: KeyboardSettings.sideGapRange,
                step: KeyboardSettings.sideGapStep, identifier: "side-gap-\(identifier)"
            )
        }
    }
}
