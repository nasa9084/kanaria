import SwiftUI

/// The row of syntax keys (Markdown and others), between the candidates and the keys.
/// The first key switches the profile (SyntaxProfile.swift); the others come from the profile, each a flick key
struct SyntaxRow: View {
    @ObservedObject var state: KeyboardState

    var body: some View {
        HStack(spacing: KeyboardView.spacing) {
            FunctionKey(label: .text(state.syntaxProfile.shortTitle), id: "syntax-profile") {
                state.nextSyntaxProfile()
            }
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
