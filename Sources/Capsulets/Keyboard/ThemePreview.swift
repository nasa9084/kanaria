import SwiftUI
import UIKit

/// The flick keyboard drawn in a theme (nil: the standard colors), with a few candidates above the keys.
/// The app does not contain the keyboard itself, so the picture is drawn here with the same colors (KeyMetrics)
struct ThemePreview: View {
    let theme: KeyboardTheme?
    let isDark: Bool
    let style: KeyboardSettings.KeyStyle
    let accentHex: String
    var photo: UIImage?
    var font = KeyFont.standard
    var candidateFont = KeyFont.standard

    private static let rows = [
        ["閉じる", "あ", "か", "さ", "削除"], ["←", "た", "な", "は", "→"],
        ["ABC", "ま", "や", "ら", "空白"], ["", "小", "わ", "、。", "確定"],
    ]

    var body: some View {
        let colors = theme?.colors(isDark: isDark) ?? standardColors
        let background = Color(hex: drawsBackground ? colors.background : standardColors.background)
        VStack(spacing: 0) {
            HStack(spacing: 22) {
                Text("今日は").padding(.horizontal, 6).background(Color(hex: colors.accent).opacity(0.3), in: RoundedRectangle(cornerRadius: 6))
                Text("京は")
                Text("きょうは")
                Spacer(minLength: 0)
            }
            .font(candidateFont, size: 15)
            .foregroundStyle(Color(hex: backgroundText(colors)))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background { if photo != nil { background.opacity(0.55) } }
            VStack(spacing: 5) {
                ForEach(Self.rows, id: \.self) { row in
                    HStack(spacing: 5) {
                        ForEach(Array(row.enumerated()), id: \.offset) { column, label in
                            key(label, isFunction: column == 0 || column == 4, colors: colors)
                        }
                    }
                }
            }
            .padding(5)
        }
        .background {
            background
                .overlay { if let photo { Image(uiImage: photo).resizable().scaledToFill() } }
                .overlay { if photo != nil { background.opacity(theme?.photoFade ?? 0) } }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        // The gray iOS draws around the keyboard. A theme cannot change it, so show it as it will be
        .padding(EdgeInsets(top: 9, leading: 6, bottom: 20, trailing: 6))
        .background(Color(hex: standardColors.background), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel("キーボードの見本 \(theme?.name ?? "標準")")
        .accessibilityIdentifier("theme-preview")
    }

    /// Without a background, only the keys are colored and lie on iOS's gray
    private var drawsBackground: Bool { theme?.drawsBackground ?? true }

    private func backgroundText(_ colors: KeyboardTheme.Colors) -> String {
        drawsBackground ? colors.text(on: colors.background) : ThemeColor.readableText(on: standardColors.background)
    }

    /// About the colors of the standard keyboard on iOS's own background
    private var standardColors: KeyboardTheme.Colors {
        isDark
            ? .init(background: "2B2B2D", key: "55585E", functionKey: "37393E", accent: accentHex)
            : .init(background: "E5E5EA", key: "FFFFFF", functionKey: "D2D6DD", accent: accentHex)
    }

    private func key(_ label: String, isFunction: Bool, colors: KeyboardTheme.Colors) -> some View {
        let isConfirm = label == "確定"
        let isUnfilled = isFunction && !isConfirm && style == .outline
        let surface = isConfirm ? colors.accent : isUnfilled ? colors.background : isFunction ? colors.functionKey : colors.key
        let text = isUnfilled ? backgroundText(colors)
            : !isConfirm ? colors.text(on: surface) : theme == nil ? "FFFFFF" : ThemeColor.accentText(on: surface)
        let shape = RoundedRectangle(cornerRadius: style == .outline ? 7 : 9, style: .continuous)
        let opacity = isConfirm ? 1 : theme?.keyOpacity ?? 1
        return shape
            .fill(isUnfilled ? Color.clear : Color(hex: surface).opacity(opacity))
            .shadow(color: .black.opacity(style == .standard && opacity == 1 ? 0.15 : 0), radius: 1, y: 1)
            .overlay {
                if style == .outline {
                    shape.strokeBorder(Color(hex: backgroundText(colors)).opacity(0.25), lineWidth: 1)
                }
            }
            .overlay {
                Group {
                    switch label {
                    case "閉じる": Image(systemName: "keyboard.chevron.compact.down")
                    case "削除": Image(systemName: "delete.left")
                    case "": Image(systemName: "globe")
                    default: Text(label).font(font, size: isFunction ? 12 : 17)
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(Color(hex: text))
            }
            .frame(height: 36)
    }
}
