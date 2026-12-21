import SwiftUI
import UIKit

/// The look of the keys: the gap between keys, the margin around them, rounded corners, shadow, lines and colors.
/// Every key and row reads these instead of fixed numbers, so the look can be chosen in the settings (KeyboardSettings.KeyStyle).
/// The keyboard's height does not depend on them (KeyboardView.totalHeight): the keys grow or shrink to fill it
struct KeyMetrics: Equatable {
    enum Shadow: Equatable {
        case none
        /// A short shadow right under the key and a wider, fainter one around it, so the key floats a little
        case soft
    }

    /// The gap between keys (horizontal and vertical)
    var spacing: CGFloat
    /// The margin between the keys and the keyboard's edges
    var padding: CGFloat
    var cornerRadius: CGFloat
    var shadow: Shadow
    /// The width of the line along each key's edges (0: none)
    var borderWidth: CGFloat = 0
    var borderColor: Color = .clear
    /// While pressed, tint the key and its line with the keyboard's color (KeyboardSettings.accentColor)
    var tintsPressedKey = false

    var normalColor: Color
    var pressedColor: Color
    var functionColor: Color
    var functionPressedColor: Color
    /// The size of a key while pressed (1: unchanged)
    var pressedScale: CGFloat = 1

    /// Rounded keys floating a little on a soft shadow. They shrink a little while pressed
    static let standard = KeyMetrics(
        spacing: 7, padding: 6, cornerRadius: 11, shadow: .soft,
        normalColor: KeyColor.softNormal, pressedColor: KeyColor.softPressed,
        functionColor: KeyColor.softFunction, functionPressedColor: KeyColor.softFunctionPressed,
        pressedScale: 0.94
    )
    /// No shadow; the function keys are close to the background so the character keys stand out
    static let flat = KeyMetrics(
        spacing: 6, padding: 5, cornerRadius: 12, shadow: .none,
        normalColor: KeyColor.flatNormal, pressedColor: KeyColor.flatPressed,
        functionColor: KeyColor.flatFunction, functionPressedColor: KeyColor.flatFunctionPressed
    )
    /// Keys drawn by a thin line. The function keys have no fill; a pressed key is tinted with the keyboard's color
    static let outline = KeyMetrics(
        spacing: 6, padding: 5, cornerRadius: 9, shadow: .none,
        borderWidth: 1, borderColor: KeyColor.outlineLine, tintsPressedKey: true,
        normalColor: KeyColor.outlineNormal, pressedColor: KeyColor.outlineNormal,
        functionColor: KeyColor.outlineFunction, functionPressedColor: KeyColor.outlineNormal
    )

    init(
        spacing: CGFloat, padding: CGFloat, cornerRadius: CGFloat, shadow: Shadow,
        borderWidth: CGFloat = 0, borderColor: Color = .clear, tintsPressedKey: Bool = false,
        normalColor: Color, pressedColor: Color, functionColor: Color, functionPressedColor: Color,
        pressedScale: CGFloat = 1
    ) {
        self.spacing = spacing
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.shadow = shadow
        self.borderWidth = borderWidth
        self.borderColor = borderColor
        self.tintsPressedKey = tintsPressedKey
        self.normalColor = normalColor
        self.pressedColor = pressedColor
        self.functionColor = functionColor
        self.functionPressedColor = functionPressedColor
        self.pressedScale = pressedScale
    }

    init(style: KeyboardSettings.KeyStyle) {
        switch style {
        case .standard: self = .standard
        case .flat: self = .flat
        case .outline: self = .outline
        }
    }

    /// The gap between the two arrow keys of QWERTY, which are drawn close together as one unit
    var arrowSpacing: CGFloat { min(spacing, 1) }

    /// The width of one of `count` keys laid out in `width` with the gaps between them
    func keyWidth(in width: CGFloat, count: Int) -> CGFloat {
        (width - spacing * CGFloat(count - 1)) / CGFloat(count)
    }
}

private struct KeyMetricsKey: EnvironmentKey {
    static let defaultValue = KeyMetrics.standard
}

extension EnvironmentValues {
    /// The keys' look chosen in the settings (set by KeyboardView)
    var keyMetrics: KeyMetrics {
        get { self[KeyMetricsKey.self] }
        set { self[KeyMetricsKey.self] = newValue }
    }
}
