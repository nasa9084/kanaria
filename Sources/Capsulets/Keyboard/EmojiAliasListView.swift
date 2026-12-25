import SwiftUI

/// List, add, edit, and delete the user's own names for emoji
struct EmojiAliasListView: View {
    @State private var aliases = EmojiAliasStore.load()
    @State private var editing: EditTarget?

    private struct EditTarget: Identifiable {
        let id = UUID()
        /// The alias to edit. nil when adding a new one
        let alias: EmojiAlias?
    }

    var body: some View {
        List {
            Section {
                if aliases.isEmpty {
                    Text("登録した別名はありません。右上の＋で追加します。")
                        .foregroundStyle(Color.secondary)
                }
                ForEach(Array(aliases.enumerated()), id: \.element.id) { index, alias in
                    Button {
                        editing = EditTarget(alias: alias)
                    } label: {
                        HStack(spacing: 12) {
                            Text(alias.emoji)
                                .font(.title2)
                            Text(":\(alias.name)")
                                .foregroundStyle(Color.primary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("emoji-alias-row-\(index)")
                }
                .onDelete { offsets in
                    aliases.remove(atOffsets: offsets)
                }
            } footer: {
                Text("「:」に続けて別名を打つと、絵文字が候補の最初に出ます。途中まで打ったときにも出ます。「:thinking」のような、もとからある名前もそのまま使えます。")
            }
        }
        .navigationTitle("絵文字の別名")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("追加", systemImage: "plus") {
                    editing = EditTarget(alias: nil)
                }
                .accessibilityIdentifier("emoji-alias-add")
            }
        }
        .sheet(item: $editing) { target in
            EmojiAliasEditor(alias: target.alias, existing: aliases) { saved in
                if let index = aliases.firstIndex(where: { $0.id == saved.id }) {
                    aliases[index] = saved
                } else {
                    aliases.append(saved)
                }
            }
        }
        .onChange(of: aliases) { _, aliases in
            EmojiAliasStore.save(aliases)
        }
    }
}

/// The screen to enter an emoji and its alias
private struct EmojiAliasEditor: View {
    /// The alias to edit. nil when adding a new one
    let alias: EmojiAlias?
    let existing: [EmojiAlias]
    let onSave: (EmojiAlias) -> Void

    @State private var emoji: String
    @State private var name: String
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Field?

    private enum Field {
        case emoji
        case name
    }

    init(alias: EmojiAlias?, existing: [EmojiAlias], onSave: @escaping (EmojiAlias) -> Void) {
        self.alias = alias
        self.existing = existing
        self.onSave = onSave
        _emoji = State(initialValue: alias?.emoji ?? "")
        _name = State(initialValue: alias?.name ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("絵文字") {
                    TextField("例: 👌", text: $emoji)
                        .focused($focused, equals: .emoji)
                        .submitLabel(.next)
                        .onSubmit { focused = .name }
                        .accessibilityIdentifier("emoji-alias-emoji")
                }
                Section {
                    TextField("例: ok", text: $name)
                        .focused($focused, equals: .name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("emoji-alias-name")
                } header: {
                    DescribedSectionHeader(
                        title: "別名",
                        description: "英字・数字と「_」「-」「+」で、\(EmojiAliases.minNameLength)文字以上。大文字は小文字に直します。"
                    )
                }
                if let error {
                    Section {
                        Text(error)
                            .foregroundStyle(Color.red)
                            .accessibilityIdentifier("emoji-alias-error")
                    }
                }
            }
            .navigationTitle(alias == nil ? "別名を追加" : "別名を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(EmojiAliases.normalizedEmoji(emoji).isEmpty || EmojiAliases.normalizedName(name).isEmpty)
                        .accessibilityIdentifier("emoji-alias-save")
                }
            }
            .onAppear { focused = alias == nil ? .emoji : nil }
            .onChange(of: emoji) { error = nil }
            .onChange(of: name) { error = nil }
        }
    }

    private func save() {
        switch EmojiAliases.validate(name: name, emoji: emoji, existing: existing, editingID: alias?.id) {
        case .success(let saved):
            onSave(saved)
            dismiss()
        case .failure(let failure):
            error = failure.errorDescription
        }
    }
}

#Preview {
    NavigationStack {
        EmojiAliasListView()
    }
}
