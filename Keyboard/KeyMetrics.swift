import SwiftUI
import UIKit

/// The sizes that make up the keys' look: the gap between keys, the margin around them, rounded corners, shadow and lines.
/// Every key and row reads these instead of fixed numbers, so the look can be chosen in the settings (KeyboardSettings.KeyStyle).
/// The keyboard's height does not depend on them (KeyboardView.totalHeight): with smaller gaps the keys get taller
struct KeyMetrics: Equatable {
    /// The gap between keys (horizontal and vertical)
    var spacing: CGFloat
    /// The margin between the keys and the keyboard's edges
    var padding: CGFloat
    var cornerRadius: CGFloat
    /// The flat shadow under each key (standard iOS look)
    var showsShadow: Bool
    /// The width of the line each key draws along its edges (0: none). Adjacent keys' lines meet and read as one line
    var lineWidth: CGFloat
    /// Whether function keys use the lighter gray (KeyColor.lightFunction). In the tile look the keys meet edge to edge,
    /// and the standard gray reads heavy next to the white character keys
    var lightFunctionKeys: Bool

    static let standard = KeyMetrics(spacing: 6, padding: 4, cornerRadius: 6, showsShadow: true, lineWidth: 0)
    /// Keys packed edge to edge. Each key draws a half line, so the line between two keys is 1pt
    static let tile = KeyMetrics(
        spacing: 0, padding: 0, cornerRadius: 0, showsShadow: false, lineWidth: 0.5, lightFunctionKeys: true
    )

    init(
        spacing: CGFloat, padding: CGFloat, cornerRadius: CGFloat, showsShadow: Bool, lineWidth: CGFloat,
        lightFunctionKeys: Bool = false
    ) {
        self.spacing = spacing
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.showsShadow = showsShadow
        self.lineWidth = lineWidth
        self.lightFunctionKeys = lightFunctionKeys
    }

    init(style: KeyboardSettings.KeyStyle) {
        switch style {
        case .standard: self = .standard
        case .tile: self = .tile
        }
    }

    /// The color of function keys in this look
    var functionColor: Color { lightFunctionKeys ? KeyColor.lightFunction : KeyColor.function }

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
    /// The keys' sizes for the chosen look (set by KeyboardView)
    var keyMetrics: KeyMetrics {
        get { self[KeyMetricsKey.self] }
        set { self[KeyMetricsKey.self] = newValue }
    }
}
