import SwiftUI

/// Moving the cursor by swiping sideways on the space key (a section of the settings screen)
struct SpaceSwipeSection: View {
    @State private var isOn = KeyboardSettings.spaceSwipeMovesCursor
    @State private var step = KeyboardSettings.spaceSwipeStep

    var body: some View {
        Section {
            Toggle("空白キーを左右になぞってカーソルを動かす", isOn: $isOn)
                .accessibilityIdentifier("space-swipe")
            if isOn {
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("1文字動かす距離", value: "\(Int(step))pt")
                    Slider(value: $step, in: KeyboardSettings.spaceSwipeStepRange, step: 1) {
                        Text("1文字動かす距離")
                    } minimumValueLabel: {
                        Text("短い").font(.lineSeed(.caption))
                    } maximumValueLabel: {
                        Text("長い").font(.lineSeed(.caption))
                    }
                    .accessibilityIdentifier("space-swipe-step")
                    .accessibilityValue("\(Int(step))ポイント")
                }
            }
        }
        .onChange(of: isOn) { _, isOn in
            KeyboardSettings.spaceSwipeMovesCursor = isOn
        }
        .onChange(of: step) { _, step in
            KeyboardSettings.spaceSwipeStep = step
        }
    }
}
