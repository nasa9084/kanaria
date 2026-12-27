import SwiftUI

/// Whether the candidates chosen are learned, and the switch in the keyboard that stops it for a while
struct LearningSection: View {
    @State private var mode = KeyboardSettings.learningMode
    @State private var offersPause = KeyboardSettings.offersLearningPause
    @State private var pausedMode = KeyboardSettings.pausedLearningMode

    var body: some View {
        Section {
            Picker("変換の学習", selection: $mode) {
                ForEach(KeyboardSettings.LearningMode.allCases) { Text($0.title).tag($0) }
            }
            .accessibilityIdentifier("learning-mode")
            Toggle("学習を一時的に止める切り替えを出す", isOn: $offersPause)
                .accessibilityIdentifier("learning-pause")
            if offersPause {
                Picker("止めている間", selection: $pausedMode) {
                    ForEach(KeyboardSettings.pausedLearningModeChoices) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("learning-pause-mode")
            }
        } footer: {
            if offersPause {
                Text("地球儀キーを長押しして、いちばん上の行で切り替えます。")
            }
        }
        .onChange(of: mode) { _, mode in
            KeyboardSettings.learningMode = mode
        }
        .onChange(of: offersPause) { _, isOn in
            KeyboardSettings.offersLearningPause = isOn
        }
        .onChange(of: pausedMode) { _, mode in
            KeyboardSettings.pausedLearningMode = mode
        }
    }
}
