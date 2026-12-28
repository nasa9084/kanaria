import SwiftUI
import UIKit

/// The rows in the settings that open the themes and the fonts
struct ThemeSection: View {
    var body: some View {
        Section {
            NavigationLink("着せ替え") { ThemeListView() }
                .accessibilityIdentifier("themes")
            NavigationLink("キーボードのフォント") { KeyFontListView() }
                .accessibilityIdentifier("key-fonts")
        }
    }
}

/// Choosing a theme. The picture of the keyboard is shown right below the chosen one, and each set has its own purchase button.
/// Everything can be tried here before buying, but only a theme that can be used is saved:
/// after leaving the screen, the theme in use is chosen again
struct ThemeListView: View {
    @Environment(PurchaseStore.self) private var purchases
    @Environment(\.colorScheme) private var colorScheme
    @State private var themeID: String?
    @State private var customThemes = KeyboardSettings.customThemes
    /// The accent of the standard colors. Kept while a theme, which has an accent of its own, is used
    @State private var accentColor = KeyboardSettings.accentColor
    /// Light or dark in the picture (nil: as the device is now)
    @State private var previewsDark: Bool?
    @State private var editing: KeyboardTheme?
    @State private var isLoaded = false

    private var chosen: KeyboardTheme? { (KeyboardTheme.presets + customThemes).first { $0.id == themeID } }
    /// The chosen theme can be used on the keyboard (the standard colors always can)
    private var isUnlocked: Bool { chosen.map { purchases.isUnlocked($0.feature) } ?? true }

    var body: some View {
        ScrollViewReader { proxy in
            form
                .onChange(of: themeID) {
                    // The picture above goes away and moves the rest up: keep the chosen theme on the screen
                    let row = rowID(of: chosen)
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        withAnimation { proxy.scrollTo(row) }
                    }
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
        .onAppear {
            // Coming back from the editor: keep what is chosen, which may have been bought there
            guard !isLoaded else { return saveChoice() }
            isLoaded = true
            customThemes = KeyboardSettings.customThemes
            accentColor = KeyboardSettings.accentColor
            themeID = KeyboardSettings.activeTheme?.id
        }
        .onChange(of: purchases.unlocked) { saveChoice() }
        .task {
            if purchases.loaded.isEmpty { await purchases.loadProducts() }
        }
    }

    private var form: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    row(nil)
                        .accessibilityIdentifier("theme-standard")
                    if chosen == nil { preview }
                }
                .id(rowID(of: nil))
                if chosen == nil { accentPicker }
            } footer: {
                if chosen == nil {
                    Text("アクセントカラーは、フリックしたときの表示、変換候補の選択、定型文の選択、確定キーの色です。")
                }
            }
            .onChange(of: accentColor) { _, color in
                KeyboardSettings.accentColor = color
            }
            ForEach(KeyboardTheme.sets) { themeSet in
                let isChosen = themeSet.themes.contains { $0.id == themeID }
                Section {
                    VStack(spacing: 10) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
                            ForEach(themeSet.themes) { swatch($0) }
                        }
                        .padding(.vertical, 6)
                        if isChosen { preview }
                    }
                    .id(themeSet.feature.rawValue)
                    PurchaseButton(feature: themeSet.feature, name: themeSet.name)
                } header: {
                    DescribedSectionHeader {
                        header(themeSet.name, themeSet.feature)
                    } description: {
                        if isChosen { chosenNote }
                    }
                }
            }
            Section {
                ForEach(customThemes) { theme in
                    VStack(spacing: 10) {
                        HStack {
                            row(theme)
                                .accessibilityIdentifier("theme-custom")
                            Button("編集") { editing = theme }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("\(theme.name)を編集")
                                .accessibilityIdentifier("theme-edit")
                        }
                        if theme.id == themeID { preview }
                    }
                    .id(rowID(of: theme))
                }
                .onDelete { offsets in
                    customThemes.remove(atOffsets: offsets)
                    saveCustomThemes()
                }
                Button("新しい着せ替えを作る", action: addTheme)
                    .disabled(customThemes.count >= KeyboardTheme.maxCustomThemes)
                    .accessibilityIdentifier("theme-add")
                PurchaseButton(feature: .customThemes, name: "自分の着せ替え")
            } header: {
                DescribedSectionHeader {
                    header("自分の着せ替え", .customThemes)
                } description: {
                    if chosen?.feature == .customThemes { chosenNote }
                }
            }
            if purchases.unlocked != Set(PaidFeature.allCases) {
                RestorePurchasesSection()
            }
        }
    }

    private var accentPicker: some View {
        Picker("アクセントカラー", selection: $accentColor) {
            ForEach(KeyboardSettings.accentColorChoices, id: \.hex) { choice in
                Label {
                    Text(choice.title)
                } icon: {
                    Image(systemName: "circle.fill")
                        .foregroundStyle(Color(hex: choice.hex))
                }
                .tag(choice.hex)
            }
        }
        .pickerStyle(.navigationLink)
        .accessibilityIdentifier("accent-color")
    }

    private var isPreviewDark: Bool { previewsDark ?? (colorScheme == .dark) }

    private var preview: some View {
        ThemePreviewWithModes(theme: chosen, accentHex: accentColor, previewsDark: $previewsDark)
    }

    /// What the picture does not show: that the theme has to be bought, and that iOS's part keeps its color
    private var chosenNote: Text {
        isUnlocked
            ? Text("まわりのグレーはiOSが描く部分で、変えられません。")
            : Text("キーボードで使うには購入が必要です。まわりのグレーはiOSが描く部分で、購入しても変えられません。")
    }

    /// The row that has the theme and, when chosen, its picture. The themes of a set share a row
    private func rowID(of theme: KeyboardTheme?) -> String {
        guard let theme else { return "standard" }
        return theme.feature == .customThemes ? theme.id : theme.feature.rawValue
    }

    /// The name of what is sold together, and that it is bought
    private func header(_ name: String, _ feature: PaidFeature) -> some View {
        HStack {
            Text(name)
            Spacer()
            if purchases.isUnlocked(feature) { Text("購入済み") }
        }
    }

    /// A theme in a row of its own (nil: the standard colors)
    private func row(_ theme: KeyboardTheme?) -> some View {
        let isSelected = theme?.id == chosen?.id
        return Button {
            choose(theme?.id)
        } label: {
            HStack(spacing: 12) {
                ThemeSwatch(theme: theme, isDark: isPreviewDark, accentHex: accentColor)
                    .frame(width: 44, height: 30)
                Text(theme?.name ?? "標準").foregroundStyle(Color.primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatch(_ theme: KeyboardTheme) -> some View {
        let isSelected = theme.id == chosen?.id
        return Button {
            choose(theme.id)
        } label: {
            VStack(spacing: 5) {
                ThemeSwatch(theme: theme, isDark: isPreviewDark, accentHex: accentColor)
                    .frame(height: 48)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? Color.accentColor : Color(.systemGray3), lineWidth: isSelected ? 2.5 : 1)
                    }
                Text(theme.name)
                    .font(.lineSeed(.caption))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        // Several buttons in one Form row: without this, a tap anywhere in the row presses them all
        .buttonStyle(.plain)
        .accessibilityLabel(theme.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("theme-\(theme.id)")
    }

    private func choose(_ id: String?) {
        withAnimation { themeID = id }
        saveChoice()
    }

    /// Saves the choice if it can be used. If not, the keyboard keeps the theme it has (and gets this one once it is bought)
    private func saveChoice() {
        if isUnlocked { KeyboardSettings.themeID = chosen?.id }
    }

    private func addTheme() {
        // Not from a theme that is not bought: its colors would then come with the user's own themes
        var theme = KeyboardTheme.starter
        if let chosen, isUnlocked || chosen.feature == .customThemes { theme = chosen }
        theme.id = UUID().uuidString
        theme.name = "着せ替え\(customThemes.count + 1)"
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
    /// Used with the standard colors (theme: nil)
    var accentHex = KeyboardSettings.accentColor
    @Binding var previewsDark: Bool?
    var font = KeyboardSettings.activeKeyFont
    var usesFontOnCandidates = KeyboardSettings.keyFontOnCandidates
    @Environment(\.colorScheme) private var colorScheme
    @State private var photo: UIImage?

    var body: some View {
        VStack(spacing: 10) {
            ThemePreview(
                theme: theme, isDark: previewsDark ?? (colorScheme == .dark), style: KeyboardSettings.keyStyle,
                accentHex: accentHex, photo: photo,
                font: font, candidateFont: usesFontOnCandidates ? font : .standard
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

/// A theme's colors in small: the background with a function key, a character key and the accent (nil: the standard colors).
/// Without a background of its own, the keys are on gray, as on the keyboard
private struct ThemeSwatch: View {
    let theme: KeyboardTheme?
    let isDark: Bool
    /// Used with the standard colors (theme: nil)
    let accentHex: String

    var body: some View {
        let colors = theme?.colors(isDark: isDark)
        let background = theme?.drawsBackground == true ? colors?.background : nil
        let keys: [Color] = colors.map { [Color(hex: $0.functionKey), Color(hex: $0.key), Color(hex: $0.accent)] }
            ?? [Color(.systemGray4), Color(.systemBackground), Color(hex: accentHex)]
        HStack(spacing: 4) {
            ForEach(keys.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3).fill(keys[index])
            }
        }
        .padding(8)
        .background(background.map { Color(hex: $0) } ?? Color(.systemGray5), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}
