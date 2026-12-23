import SwiftUI
import UIKit

/// What a theme draws behind the whole keyboard: its background color, or a photo with that color laid thinly over it
struct ThemeBackground: View {
    let theme: KeyboardTheme
    let colors: KeyboardTheme.Colors
    let photo: UIImage?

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
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
