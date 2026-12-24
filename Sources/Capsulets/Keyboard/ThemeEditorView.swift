import ImageIO
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Changing the colors and the photo of the user's own theme. Every change is saved at once
struct ThemeEditorView: View {
    @State var theme: KeyboardTheme
    let onChange: (KeyboardTheme) -> Void

    @Environment(PurchaseStore.self) private var purchases
    /// Not bought when the screen was opened. It stays after buying here, for the message of the purchase
    @State private var showsPurchase = false
    @State private var editsDark = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoError: String?

    /// The colors being edited: those of dark mode only when they are separate
    private var colors: Binding<KeyboardTheme.Colors> {
        Binding(
            get: { theme.colors(isDark: editsDark) },
            set: { if editsDark, theme.dark != nil { theme.dark = $0 } else { theme.light = $0 } }
        )
    }

    var body: some View {
        Form {
            if showsPurchase {
                Section {
                    if !purchases.isUnlocked(.customThemes) {
                        Label("自分の着せ替えをキーボードで使うには、購入が必要です。購入する前でも、作って保存しておけます。", systemImage: "lock")
                            .accessibilityIdentifier("theme-editor-locked")
                    }
                    PurchaseButton(feature: .customThemes, name: "自分の着せ替え")
                }
            }
            Section {
                ThemePreviewWithModes(theme: theme, previewsDark: Binding(get: { editsDark }, set: { editsDark = $0 ?? false }))
            } footer: {
                if isHardToRead {
                    Label("文字が読みにくい組み合わせです。文字の色を自動にすると読みやすくなります。", systemImage: "exclamationmark.triangle")
                        .accessibilityIdentifier("theme-contrast-warning")
                }
            }
            Section {
                TextField("名前", text: $theme.name)
                    .accessibilityIdentifier("theme-name")
            }
            Section {
                Toggle("ダークモードを別の色にする", isOn: Binding(
                    get: { theme.dark != nil }, set: { theme.dark = $0 ? theme.dark ?? theme.light : nil }
                ))
                .accessibilityIdentifier("theme-separate-dark")
                if theme.photo == nil {
                    Toggle("キーの後ろにも色を付ける", isOn: $theme.hasBackground)
                        .accessibilityIdentifier("theme-background")
                }
                if theme.drawsBackground { picker("背景", \.background) }
                picker("文字のキー", \.key)
                picker("機能キー", \.functionKey)
                picker("アクセントカラー", \.accent)
                Toggle("文字の色を自動で決める", isOn: Binding(
                    get: { colors.wrappedValue.text == nil },
                    set: { colors.wrappedValue.text = $0 ? nil : ThemeColor.readableText(on: colors.wrappedValue.key) }
                ))
                .accessibilityIdentifier("theme-auto-text")
                if colors.wrappedValue.text != nil {
                    ColorPicker("文字", selection: Binding(
                        get: { Color(hex: colors.wrappedValue.text ?? "000000") }, set: { colors.wrappedValue.text = Self.hex($0) }
                    ), supportsOpacity: false)
                }
            } header: {
                DescribedSectionHeader {
                    Text(theme.dark == nil ? "色" : editsDark ? "ダークモードの色" : "ライトモードの色")
                } description: {
                    Text("アクセントカラーは、フリックしたときの表示、変換候補の選択、確定キーの色です。")
                }
            }
            Section {
                PhotosPicker(theme.photo == nil ? "写真を選ぶ" : "写真を選び直す", selection: $photoItem, matching: .images)
                    .accessibilityIdentifier("theme-photo")
                if theme.photo != nil {
                    slider("写真に背景の色を重ねる", $theme.photoFade, KeyboardTheme.photoFadeRange)
                    slider("キーの濃さ", $theme.keyOpacity, KeyboardTheme.keyOpacityRange)
                    Button("写真を外す", role: .destructive) {
                        theme.photo = nil
                        theme.keyOpacity = 1
                    }
                }
                if let photoError {
                    Text(photoError).foregroundStyle(.red)
                }
            } header: {
                DescribedSectionHeader(
                    title: "背景の写真",
                    description: "写真は端末の中だけに保存します。「データを書き出す」のファイルには入りません。"
                )
            }
        }
        .navigationTitle("着せ替えの編集")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if !purchases.isUnlocked(.customThemes) { showsPurchase = true } }
        .onChange(of: theme) { _, theme in
            var saved = theme
            saved.name = String(theme.name.prefix(KeyboardTheme.maxNameLength))
            if saved.name.trimmingCharacters(in: .whitespaces).isEmpty { saved.name = "名前なし" }
            onChange(saved)
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await setPhoto(item) }
        }
    }

    /// Text chosen by hand that stands out too little from what it is on (WCAG asks for 3:1 for large text)
    private var isHardToRead: Bool {
        let colors = colors.wrappedValue
        guard let text = colors.text else { return false }
        let surfaces = [colors.key, colors.functionKey] + (theme.drawsBackground ? [colors.background] : [])
        return surfaces.contains { ThemeColor.contrast(text, $0) < 3 }
    }

    private func picker(_ title: String, _ path: WritableKeyPath<KeyboardTheme.Colors, String>) -> some View {
        ColorPicker(title, selection: Binding(
            get: { Color(hex: colors.wrappedValue[keyPath: path]) },
            set: { colors.wrappedValue[keyPath: path] = Self.hex($0) }
        ), supportsOpacity: false)
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title, value: "\(Int((value.wrappedValue * 100).rounded()))%")
            Slider(value: value, in: range)
                .accessibilityLabel(title)
        }
    }

    private static func hex(_ color: Color) -> String {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil)
        return ThemeColor(red: red, green: green, blue: blue).hex
    }

    private func setPhoto(_ item: PhotosPickerItem) async {
        photoError = nil
        defer { photoItem = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let small = ThemePhoto.shrink(data) else {
                photoError = "この写真は読み込めませんでした。"
                return
            }
            theme.photo = try ThemePhotoStore.save(small)
            // Let the photo be seen; it can be put back with the slider
            if theme.keyOpacity == 1 { theme.keyOpacity = 0.75 }
        } catch {
            photoError = "写真を保存できませんでした: \(error.localizedDescription)"
        }
    }
}

enum ThemePhoto {
    /// Enough for the widest keyboard, and small enough for the keyboard's memory limit (about 7 MB decoded)
    static let maxPixels = 1500

    /// A JPEG at most maxPixels long, upright. The original's other information (such as the place) is left out
    static func shrink(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.85)
    }
}
