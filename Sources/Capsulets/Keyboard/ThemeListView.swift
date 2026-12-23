import SwiftUI
import UIKit

/// The row in the settings that opens the themes
struct ThemeSection: View {
    var body: some View {
        Section {
            NavigationLink("着せ替え") { ThemeListView() }
                .accessibilityIdentifier("themes")
        } footer: {
            Text("キーボード全体の色と、背景の写真を変えられます。見本は購入する前にも試せます。")
        }
    }
}

/// Choosing a theme, with a picture of the keyboard in it. Everything can be tried here before buying;
/// the keyboard itself uses the theme once it is bought (KeyboardSettings.activeTheme)
struct ThemeListView: View {
    @Environment(PurchaseStore.self) private var purchases
    @Environment(\.colorScheme) private var colorScheme
    @State private var themeID = KeyboardSettings.themeID
    @State private var customThemes = KeyboardSettings.customThemes
    /// Light or dark in the picture (nil: as the device is now)
    @State private var previewsDark: Bool?
    @State private var editing: KeyboardTheme?

    private var chosen: KeyboardTheme? { (KeyboardTheme.presets + customThemes).first { $0.id == themeID } }
    /// What the chosen theme needs (with the standard colors: what the basic themes need)
    private var feature: PaidFeature { chosen?.feature ?? .basicThemes }
    private var isUnlocked: Bool { purchases.isUnlocked(feature) }

    var body: some View {
        Form {
            Section {
                ThemePreviewWithModes(theme: chosen, previewsDark: $previewsDark)
            } footer: {
                if chosen == nil {
                    Text("標準の色です。")
                } else if isUnlocked {
                    Text("次にキーボードを出したときから変わります。「キーボードの色」の代わりに、テーマの色を使います。まわりのグレーはiOSが描く部分で、変えられません。")
                } else {
                    Text("見本です。キーボードで使うには購入が必要です。まわりのグレーはiOSが描く部分で、購入しても変えられません。")
                }
            }
            if !isUnlocked, let productID = PurchaseStore.productID(for: feature) {
                PurchaseSection(feature: feature, productID: productID)
                    // The messages of one product must not stay when a theme of another is chosen
                    .id(productID)
            }
            Section("テーマ") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                    swatch(nil)
                    ForEach(KeyboardTheme.presets) { swatch($0) }
                }
                .padding(.vertical, 6)
            }
            Section {
                ForEach(customThemes) { theme in
                    HStack {
                        Button {
                            choose(theme.id)
                        } label: {
                            HStack(spacing: 12) {
                                ThemeSwatch(theme: theme, isDark: isPreviewDark)
                                    .frame(width: 44, height: 30)
                                Text(theme.name).foregroundStyle(Color.primary)
                                Spacer()
                                if theme.id == themeID {
                                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(theme.id == themeID ? .isSelected : [])
                        .accessibilityIdentifier("theme-custom")
                        Button("編集") { editing = theme }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("\(theme.name)を編集")
                            .accessibilityIdentifier("theme-edit")
                    }
                }
                .onDelete { offsets in
                    customThemes.remove(atOffsets: offsets)
                    saveCustomThemes()
                }
                Button("新しいテーマを作る", action: addTheme)
                    .disabled(customThemes.count >= KeyboardTheme.maxCustomThemes)
                    .accessibilityIdentifier("theme-add")
            } header: {
                Text("自分のテーマ")
            } footer: {
                Text("選んでいるテーマの色から作り始めます。")
            }
        }
        .navigationTitle("着せ替え")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $editing) { theme in
            ThemeEditorView(theme: theme) { edited in
                guard let index = customThemes.firstIndex(where: { $0.id == edited.id }) else { return }
                customThemes[index] = edited
                saveCustomThemes()
            }
        }
    }

    private var isPreviewDark: Bool { previewsDark ?? (colorScheme == .dark) }

    private func swatch(_ theme: KeyboardTheme?) -> some View {
        let isSelected = theme?.id == chosen?.id
        return Button {
            choose(theme?.id)
        } label: {
            VStack(spacing: 5) {
                ThemeSwatch(theme: theme, isDark: isPreviewDark)
                    .frame(height: 48)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? Color.accentColor : Color(.systemGray3), lineWidth: isSelected ? 2.5 : 1)
                    }
                Text(theme?.name ?? "標準")
                    .font(.lineSeed(.caption))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        // Several buttons in one Form row: without this, a tap anywhere in the row presses them all
        .buttonStyle(.plain)
        .accessibilityLabel(theme?.name ?? "標準")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("theme-\(theme?.id ?? "standard")")
    }

    private func choose(_ id: String?) {
        themeID = id
        KeyboardSettings.themeID = id
    }

    private func addTheme() {
        var theme = chosen ?? KeyboardTheme.presets[0]
        theme.id = UUID().uuidString
        theme.name = "テーマ\(customThemes.count + 1)"
        customThemes.append(theme)
        saveCustomThemes()
        choose(theme.id)
        editing = theme
    }

    private func saveCustomThemes() {
        KeyboardSettings.customThemes = customThemes
        ThemePhotoStore.removeUnused(by: customThemes)
        if chosen == nil, themeID != nil { choose(nil) }
    }
}

/// The picture of the keyboard with a switch between light and dark mode
struct ThemePreviewWithModes: View {
    let theme: KeyboardTheme?
    @Binding var previewsDark: Bool?
    @Environment(\.colorScheme) private var colorScheme
    @State private var photo: UIImage?

    var body: some View {
        VStack(spacing: 10) {
            ThemePreview(
                theme: theme, isDark: previewsDark ?? (colorScheme == .dark), style: KeyboardSettings.keyStyle,
                accentHex: KeyboardSettings.accentColor, photo: photo
            )
            Picker("見本の表示", selection: Binding(get: { previewsDark ?? (colorScheme == .dark) }, set: { previewsDark = $0 })) {
                Text("ライト").tag(false)
                Text("ダーク").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("theme-preview-mode")
        }
        .padding(.vertical, 4)
        .task(id: theme?.photo) {
            photo = theme?.photo.flatMap { ThemePhotoStore.url($0) }.flatMap { UIImage(contentsOfFile: $0.path) }
        }
    }
}

/// A theme's colors in small: the background with a function key, two character keys and the accent (nil: the standard colors).
/// Without a background of its own, the keys are on gray, as on the keyboard
private struct ThemeSwatch: View {
    let theme: KeyboardTheme?
    let isDark: Bool

    var body: some View {
        let colors = theme?.colors(isDark: isDark)
        let background = theme?.drawsBackground == true ? colors?.background : nil
        let keys: [Color] = colors.map { [Color(hex: $0.functionKey), Color(hex: $0.key), Color(hex: $0.key), Color(hex: $0.accent)] }
            ?? [Color(.systemGray4), Color(.systemBackground), Color(.systemBackground), Color(hex: KeyboardSettings.accentColor)]
        HStack(spacing: 4) {
            ForEach(0..<4, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3).fill(keys[index])
            }
        }
        .padding(8)
        .background(background.map { Color(hex: $0) } ?? Color(.systemGray5), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}
