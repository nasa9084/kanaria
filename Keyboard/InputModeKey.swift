import SwiftUI
import UIKit

/// The key that moves to the next keyboard (iOS's own globe). Shown only when iOS asks for it
/// (`needsInputModeSwitchKey`): on devices where iOS does not put its globe below the keyboard.
/// The touches go to `handleInputModeList(from:with:)`, as Apple recommends: a tap moves to the next keyboard,
/// and a long press shows the list of keyboards
struct InputModeKey: View {
    let controller: UIInputViewController?
    let onUse: () -> Void

    var body: some View {
        KeyFace(color: KeyColor.function) {
            Image(systemName: "globe").font(.system(size: 18))
        }
        .foregroundStyle(Color.primary)
        .accessibilityHidden(true)
        .overlay {
            InputModeButton(controller: controller, onUse: onUse)
                .accessibilityLabel("次のキーボード")
                .accessibilityIdentifier("next-keyboard")
        }
    }
}

private struct InputModeButton: UIViewRepresentable {
    let controller: UIInputViewController?
    let onUse: () -> Void

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .custom)
        if let controller {
            button.addTarget(controller, action: #selector(UIInputViewController.handleInputModeList(from:with:)), for: .allTouchEvents)
        }
        button.addTarget(context.coordinator, action: #selector(Coordinator.touchDown), for: .touchDown)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.onUse = onUse
    }

    func makeCoordinator() -> Coordinator { Coordinator(onUse: onUse) }

    final class Coordinator: NSObject {
        var onUse: () -> Void
        init(onUse: @escaping () -> Void) { self.onUse = onUse }
        @objc func touchDown() { onUse() }
    }
}
