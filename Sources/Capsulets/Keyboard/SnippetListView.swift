import SwiftUI

/// Register, reorder, and delete snippets, and put them in categories
struct SnippetListView: View {
    @State private var snippets = SnippetStore.load()
    /// The snippet being edited (an empty snippet when new)
    @State private var editing: Snippet?
    /// The category being renamed
    @State private var renaming: String?
    @State private var newName = ""

    var body: some View {
        // Without categories, this is one plain list
        let hasCategories = !snippets.categories.isEmpty
        List {
            ForEach(snippets.groups) { group in
                Section {
                    rows(group)
                } header: {
                    if hasCategories {
                        header(group.category)
                    }
                }
            }
            Section {
            } footer: {
                Text(hasCategories ? Self.categoryGuide : Self.guide)
            }
        }
        .overlay {
            if snippets.isEmpty {
                ContentUnavailableView("定型文がありません", systemImage: "text.badge.plus", description: Text("右上の＋で追加します"))
            }
        }
        .navigationTitle("定型文")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("追加", systemImage: "plus") {
                    editing = Snippet(text: "")
                }
            }
        }
        .sheet(item: $editing) { snippet in
            SnippetEditor(snippet: snippet, categories: snippets.categories) { edited in
                snippets.put(edited)
            }
        }
        .alert("カテゴリの名前を変更", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { category in
            TextField("カテゴリ名", text: $newName)
            Button("キャンセル", role: .cancel) {}
            Button("変更") {
                if let name = Snippet.categoryName(newName) {
                    snippets.renameCategory(category, to: name)
                }
            }
        }
        .onChange(of: snippets) { _, snippets in
            SnippetStore.save(snippets)
        }
    }

    private static let guide = "キーボードの地球儀キーを長押しするとリストが出ます。そのまま指をすべらせて、入れたい定型文の上で離すと入力されます。リストに出るのは上から\(snippetMenuRows)件です。"
    private static let categoryGuide = "キーボードの地球儀キーを長押しするとリストが出ます。カテゴリに指を乗せると、中の定型文が横に開きます。そのまま指をすべらせて、入れたい定型文の上で離すと入力されます。最初のリストに出るのは、カテゴリとカテゴリなしの定型文を合わせて上から\(snippetMenuRows)行、カテゴリの中はそれぞれ上から\(snippetMenuRows)件です。"

    private func rows(_ group: SnippetGroup) -> some View {
        ForEach(group.snippets) { snippet in
            Button {
                editing = snippet
            } label: {
                Text(snippet.text)
                    .lineLimit(3)
                    .foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onDelete { offsets in
            edit(group) { $0.remove(atOffsets: offsets) }
        }
        .onMove { source, destination in
            edit(group) { $0.move(fromOffsets: source, toOffset: destination) }
        }
    }

    private func edit(_ group: SnippetGroup, _ change: (inout [Snippet]) -> Void) {
        var groups = snippets.groups
        guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
        change(&groups[index].snippets)
        snippets = [Snippet](groups: groups)
    }

    @ViewBuilder private func header(_ category: String?) -> some View {
        if let category {
            HStack {
                Text(category)
                Spacer()
                Menu {
                    Button("名前を変更", systemImage: "pencil") {
                        newName = category
                        renaming = category
                    }
                    Button("上へ移動", systemImage: "arrow.up") {
                        withAnimation { snippets.moveCategory(category, by: -1) }
                    }
                    .disabled(category == snippets.categories.first)
                    Button("下へ移動", systemImage: "arrow.down") {
                        withAnimation { snippets.moveCategory(category, by: 1) }
                    }
                    .disabled(category == snippets.categories.last)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body)
                }
                .accessibilityLabel("カテゴリ「\(category)」の操作")
            }
            .textCase(nil)
        } else {
            Text("カテゴリなし")
        }
    }
}

/// The number that fits in the keyboard's list (same value as SnippetMenuLayout.maxRows on the keyboard side)
private let snippetMenuRows = 6

struct SnippetEditor: View {
    /// The choices of the category picker
    private enum CategoryChoice: Hashable {
        case none, existing(String), new
    }

    private enum Field {
        case text, category
    }

    @State private var snippet: Snippet
    @State private var choice: CategoryChoice
    @State private var newCategory = ""
    private let categories: [String]
    private let onSave: (Snippet) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?

    init(snippet: Snippet, categories: [String], onSave: @escaping (Snippet) -> Void) {
        _snippet = State(initialValue: snippet)
        _choice = State(initialValue: snippet.category.map { .existing($0) } ?? .none)
        self.categories = categories
        self.onSave = onSave
    }

    /// The chosen category's name. nil: in no category (or the new name is still empty)
    private var category: String? {
        switch choice {
        case .none: nil
        case .existing(let name): name
        case .new: Snippet.categoryName(newCategory)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextEditor(text: $snippet.text)
                    .frame(minHeight: 160)
                    .focused($focus, equals: .text)
                Section {
                    Picker("カテゴリ", selection: $choice) {
                        Text("なし").tag(CategoryChoice.none)
                        ForEach(categories, id: \.self) { name in
                            Text(name).tag(CategoryChoice.existing(name))
                        }
                        Text("新しいカテゴリ…").tag(CategoryChoice.new)
                    }
                    .accessibilityIdentifier("snippet-category")
                    if choice == .new {
                        TextField("カテゴリ名", text: $newCategory)
                            .focused($focus, equals: .category)
                            .accessibilityIdentifier("snippet-new-category")
                    }
                }
            }
            .navigationTitle("定型文")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var edited = snippet
                        edited.category = category
                        onSave(edited)
                        dismiss()
                    }
                    .disabled(snippet.text.isEmpty || choice == .new && category == nil)
                }
            }
            .onAppear { focus = .text }
            .onChange(of: choice) { _, choice in
                if choice == .new {
                    focus = .category
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        SnippetListView()
    }
}
