import SwiftUI

/// The row of syntax keys (Markdown and others), between the candidates and the keys.
/// Shown only when the text field asks for a syntax profile (SyntaxProfile.swift). Each key is a flick key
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
