import SwiftUI

/// The keyboard's height, and its width and place on wide screens
extension KeyboardView {
    static let candidateBarHeight: CGFloat = 34
    static let keyHeight: CGFloat = 50
    /// The gap and margin the height is measured with. The keyboard is the same height in every look;
    /// the keys themselves use the chosen look's sizes (KeyMetrics), and grow or shrink to fill it
    static let spacing: CGFloat = 6
    static let padding: CGFloat = 4
    /// The height without the syntax row, with the keys at their standard height
    static let totalHeight: CGFloat = candidateBarHeight + keyHeight * 4 + spacing * 3 + padding * 2
    /// The syntax keys' row (Markdown and others), between the candidates and the keys. The keyboard grows by this much
    static let syntaxRowHeight: CGFloat = 42

    /// The thin row with the cursor handle (when chosen in the settings), between the candidates and the keys. The keyboard grows by this much
    static let cursorRowHeight: CGFloat = 18

    /// The QWERTY number row (when turned on in the settings). The keyboard grows by one row of keys
    static let numberRowHeight: CGFloat = keyHeight + spacing

    /// keyScale: the height of the keys chosen in the settings (1: standard). Only the rows of keys grow with it
    static func height(showsSyntaxRow: Bool, showsNumberRow: Bool = false, showsCursorRow: Bool = false, keyScale: CGFloat = 1) -> CGFloat {
        let keys = totalHeight - candidateBarHeight + (showsNumberRow ? numberRowHeight : 0)
        return candidateBarHeight + (showsCursorRow ? cursorRowHeight : 0) + (showsSyntaxRow ? syntaxRowHeight : 0)
            + (keys * keyScale).rounded()
    }
    /// On screens wider than this (such as the inner screen of the iPhone Duo), narrow the keyboard and move it to the left, right, or center
    static let wideThreshold: CGFloat = 600
    /// The outer screen of the iPhone Duo (466pt) is wider than this and not wider than wideThreshold.
    /// Every other iPhone held upright is this wide or narrower, and always uses its full width
    static let outerThreshold: CGFloat = 440
    /// When the keys are on both sides ("both"), the space chosen for the middle shrinks before a side gets narrower than this.
    /// (The inner screen of the iPhone Duo gives a keyboard about 790pt, enough for every space that can be chosen)
    static let minSideWidth: CGFloat = 240

    /// The width of each side. Screens wider than wideThreshold always have room for two sides of minSideWidth
    static func sideWidth(in width: CGFloat, gap: CGFloat) -> CGFloat {
        max((width - gap) / 2, minSideWidth)
    }

    /// The keyboard's width and place within the width iOS gives it
    struct Placement: Equatable {
        var width: CGFloat
        var alignment: Alignment = .center
        /// The width of each side when the keys are on both sides
        var sideWidth: CGFloat?
        /// When the candidates are beside the keys
        var beside: Beside?
    }

    /// The keys at one edge of the screen, and the candidates at the other
    struct Beside: Equatable {
        var isCandidatesOnRight: Bool
        var keysWidth: CGFloat
        var candidatesWidth: CGFloat
    }

    /// Decided by the width alone, not by the device, so it follows when the device is opened, closed or turned
    static func placement(
        in width: CGFloat, wide: KeyboardSettings.WideAlignment, wideWidth: CGFloat, sideGap: CGFloat, matchesKeyWidth: Bool,
        outer: KeyboardSettings.WideAlignment, outerWidth: CGFloat
    ) -> Placement {
        if width > wideThreshold {
            if wide.hasCandidatesBeside {
                let widths = KeyboardSettings.widthsBeside(in: width, keys: wideWidth, matching: matchesKeyWidth)
                return Placement(width: width, beside: Beside(
                    isCandidatesOnRight: wide == .candidatesRight, keysWidth: widths.keys, candidatesWidth: widths.candidates
                ))
            }
            // "Full width" and "both sides" use the whole width of a wide screen
            return Placement(
                width: wide.isNarrowed ? min(wideWidth, width) : width, alignment: wide.alignment,
                sideWidth: wide == .both ? sideWidth(in: width, gap: sideGap) : nil
            )
        }
        if width > outerThreshold, outer.isNarrowed {
            return Placement(width: min(outerWidth, width), alignment: outer.alignment)
        }
        return Placement(width: width)
    }
}
