import SwiftUI

/// The switch for romaji on QWERTY, among the keyboard's settings
struct RomajiSection: View {
    @State private var isOn = RomajiSetting.isOn

    var body: some View {
        Section {
            Toggle("QWERTYで日本語をローマ字入力", isOn: $isOn)
                .accessibilityIdentifier("romaji")
        }
        .onChange(of: isOn) { _, isOn in
            RomajiSetting.isOn = isOn
        }
    }
}
