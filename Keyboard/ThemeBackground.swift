import SwiftUI
import UIKit

/// What a theme draws behind the whole keyboard: its background color, or a photo with that color laid thinly over it.
///
/// iOS leaves a gray margin around the keyboard, which the keyboard cannot draw in (docs/keyboard-notes.md). The corners are
/// rounded so that this looks like a board lying on the gray, not like a color that stops short of the edges
struct ThemeBackground: View {
    let theme: KeyboardTheme
    let colors: KeyboardTheme.Colors
    let photo: UIImage?
    let cornerRadius: CGFloat

    var body: some View {
        let color = Color(hex: colors.background)
        color
            .overlay {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                }
            }
            .overlay {
                if photo != nil { color.opacity(theme.photoFade) }
            }
            .overlay(alignment: .top) {
                // Keep the candidates readable over a photo
                if photo != nil { color.opacity(0.55).frame(height: KeyboardView.candidateBarHeight) }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
