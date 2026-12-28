import SwiftUI

/// Choosing the font of the keys. As with the themes, everything can be tried in the picture before buying,
/// but only a font that can be used is saved
struct KeyFontListView: View {
    @Environment(PurchaseStore.self) private var purchases
    @State private var font = KeyboardSettings.activeKeyFont
    @State private var usesFontOnCandidates = KeyboardSettings.keyFontOnCandidates
    /// Light or dark in the picture (nil: as the device is now)
    @State private var previewsDark: Bool?

    private var isUnlocked: Bool { font.feature.map { purchases.isUnlocked($0) } ?? true }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        Form {
            Section {
                ThemePreviewWithModes(
                    theme: KeyboardSettings.activeTheme, previewsDark: $previewsDark, font: font, usesFontOnCandidates: usesFontOnCandidates
                )
                Toggle("変換候補と定型文にも使う", isOn: $usesFontOnCandidates)
                    .accessibilityIdentifier("key-font-candidates")
            } footer: {
                if !isUnlocked { Text("キーボードで使うには購入が必要です。") }
            }
            Section {
                grid(KeyFont.free)
            }
            Section {
                grid(KeyFont.display)
                PurchaseButton(feature: .displayFonts, name: "デザインフォント")
            } header: {
                DescribedSectionHeader {
                    HStack {
                        Text("デザインフォント")
                        Spacer()
                        if purchases.isUnlocked(.displayFonts) { Text("購入済み") }
                    }
                } description: {
                    EmptyView()
                }
            }
            if !purchases.isUnlocked(.displayFonts) {
                RestorePurchasesSection()
            }
        }
        .navigationTitle("キーボードのフォント")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: usesFontOnCandidates) { _, isOn in KeyboardSettings.keyFontOnCandidates = isOn }
        .onChange(of: purchases.unlocked) { saveChoice() }
        .task {
            if purchases.loaded.isEmpty { await purchases.loadProducts() }
        }
    }

    private func grid(_ fonts: [KeyFont]) -> some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(fonts) { option($0) }
        }
        .padding(.vertical, 6)
    }

    private func option(_ option: KeyFont) -> some View {
        let isSelected = option == font
        return Button {
            font = option
            saveChoice()
        } label: {
            VStack(spacing: 5) {
                Text("あア亜A")
                    .font(option, size: 20)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Color(.systemGray6), in: RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? Color.accentColor : Color(.systemGray3), lineWidth: isSelected ? 2.5 : 1)
                    }
                Text(option.title)
                    .font(.lineSeed(.caption))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        // Several buttons in one Form row: without this, a tap anywhere in the row presses them all
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("key-font-\(option.id)")
    }

    /// Saves the choice if it can be used. If not, the keyboard keeps the font it has (and gets this one once it is bought)
    private func saveChoice() {
        if isUnlocked { KeyboardSettings.chosenKeyFont = font }
    }
}
