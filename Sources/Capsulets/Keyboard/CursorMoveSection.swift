import SwiftUI

/// Moving the cursor by dragging the handle near the candidates, or by swiping on the space key (a section of the settings screen)
struct CursorMoveSection: View {
    @State private var handlePlace = KeyboardSettings.cursorHandlePlace
    @State private var rowLook = KeyboardSettings.cursorRowLook
    @State private var rowHeight = KeyboardSettings.cursorRowHeight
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
            if handlePlace == .row {
                Picker("つまみの見た目", selection: $rowLook) {
                    ForEach(KeyboardSettings.CursorRowLook.allCases) { look in
                        Text(look.title).tag(look)
                    }
                }
                .accessibilityIdentifier("cursor-row-look")
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("つまみの段の高さ", value: "\(Int(rowHeight))pt")
                    Slider(value: $rowHeight, in: KeyboardSettings.cursorRowHeightRange, step: 1) {
                        Text("つまみの段の高さ")
                    } minimumValueLabel: {
                        Text("低い").font(.lineSeed(.caption))
                    } maximumValueLabel: {
                        Text("高い").font(.lineSeed(.caption))
                    }
                    .accessibilityIdentifier("cursor-row-height")
                    .accessibilityValue("\(Int(rowHeight))ポイント")
                }
            }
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
        .onChange(of: rowLook) { _, look in
            KeyboardSettings.cursorRowLook = look
        }
        .onChange(of: rowHeight) { _, height in
            KeyboardSettings.cursorRowHeight = height
        }
        .onChange(of: usesSpace) { _, isOn in
            KeyboardSettings.spaceSwipeMovesCursor = isOn
        }
        .onChange(of: step) { _, step in
            KeyboardSettings.cursorSwipeStep = step
        }
    }
}
