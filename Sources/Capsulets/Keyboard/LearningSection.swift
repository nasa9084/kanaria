import SwiftUI

/// Whether the candidates chosen are learned
struct LearningSection: View {
    @State private var mode = KeyboardSettings.learningMode

    var body: some View {
        Section {
            Picker("変換の学習", selection: $mode) {
                ForEach(KeyboardSettings.LearningMode.allCases) { Text($0.title).tag($0) }
            }
            .accessibilityIdentifier("learning-mode")
        } footer: {
            Text("一時的に止めるキーは、「機能キーの場所」で置けます。")
        }
        .onChange(of: mode) { _, mode in
            KeyboardSettings.learningMode = mode
        }
    }
}
