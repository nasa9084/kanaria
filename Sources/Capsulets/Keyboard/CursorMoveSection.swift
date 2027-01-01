import SwiftUI

/// Moving the cursor by dragging the handle near the candidates, or by swiping on the space key (a section of the settings screen)
struct CursorMoveSection: View {
    @State private var handlePlace = KeyboardSettings.cursorHandlePlace
    @State private var usesSpace = KeyboardSettings.spaceSwipeMovesCursor
    @State private var step = KeyboardSettings.cursorSwipeStep

    var body: some View {
        Section {
            Picker("つまみの場所", selection: $handlePlace) {
                ForEach(KeyboardSettings.CursorHandlePlace.allCases) { place in
                    Text(place.title).tag(place)
                }
            }
            .accessibilityIdentifier("cursor-handle-place")
            Toggle("空白キーを左右になぞって動かす", isOn: $usesSpace)
                .accessibilityIdentifier("space-swipe")
            if handlePlace != .none || usesSpace {
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("1文字動かす距離", value: "\(Int(step))pt")
                    Slider(value: $step, in: KeyboardSettings.cursorSwipeStepRange, step: 1) {
                        Text("1文字動かす距離")
                    } minimumValueLabel: {
                        Text("短い").font(.lineSeed(.caption))
                    } maximumValueLabel: {
                        Text("長い").font(.lineSeed(.caption))
                    }
                    .accessibilityIdentifier("cursor-swipe-step")
                    .accessibilityValue("\(Int(step))ポイント")
                }
            }
        } header: {
            DescribedSectionHeader(title: "カーソルの移動")
        }
        .onChange(of: handlePlace) { _, place in
            KeyboardSettings.cursorHandlePlace = place
        }
        .onChange(of: usesSpace) { _, isOn in
            KeyboardSettings.spaceSwipeMovesCursor = isOn
        }
        .onChange(of: step) { _, step in
            KeyboardSettings.cursorSwipeStep = step
        }
    }
}
