import SwiftUI

/// The row of syntax keys (Markdown and others), between the candidates and the keys.
/// Its keys come from the syntax profile chosen in the app (SyntaxProfile.swift); each is a flick key
struct SyntaxRow: View {
    @ObservedObject var state: KeyboardState

    var body: some View {
        HStack(spacing: KeyboardView.spacing) {
            ForEach(state.syntaxKeys) { key in
                FlickKey(
                    labels: key.labels,
                    title: key.title ?? key.center.label,
                    identifier: "syntax-\(key.id)",
                    flick: state.flick
                ) { label in
                    if let action = key.action(for: label) {
                        state.inputSyntax(action)
                    }
                }
            }
        }
        .padding(.horizontal, KeyboardView.padding)
        .padding(.top, KeyboardView.padding)
    }
}
