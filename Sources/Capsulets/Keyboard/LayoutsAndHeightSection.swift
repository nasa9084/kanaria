import SwiftUI

/// The layouts to use, and the height of the keys
struct LayoutsAndHeightSection: View {
    @State private var layouts = KeyboardSettings.layouts
    @State private var height = KeyboardSettings.keyHeightPercent

    var body: some View {
        Section {
            Picker("使う配列", selection: $layouts) {
                ForEach(KeyboardSettings.Layouts.allCases) { Text($0.title).tag($0) }
            }
            .accessibilityIdentifier("layouts")
            KeyboardLengthSlider(
                title: "キーの高さ", value: $height, range: KeyboardSettings.keyHeightPercentRange,
                step: KeyboardSettings.keyHeightPercentStep, identifier: "key-height", unit: "%", ends: ("低い", "高い")
            )
        } footer: {
            if layouts != .both {
                Text("地球儀キーをタップすると、ほかのキーボードに切り替わります。")
            }
        }
        .onChange(of: layouts) { _, layouts in
            KeyboardSettings.layouts = layouts
        }
        .onChange(of: height) { _, height in
            KeyboardSettings.keyHeightPercent = height
        }
    }
}
