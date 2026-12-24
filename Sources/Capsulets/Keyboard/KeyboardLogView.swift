import SwiftUI

/// View the keyboard's activity log (for investigating when it does not start properly)
struct KeyboardLogView: View {
    /// Which lines to show (and share)
    enum Scope: Hashable {
        case all
        case warnings
        case category(KeyboardLog.Category)

        var title: String {
            switch self {
            case .all: "すべて"
            case .warnings: "⚠️ だけ"
            case .category(let category): category.title
            }
        }

        func includes(_ entry: KeyboardLog.Entry) -> Bool {
            switch self {
            case .all: true
            case .warnings: entry.isWarning
            case .category(let category): entry.category == category
            }
        }

        static let choices: [Scope] = [.all, .warnings] + KeyboardLog.Category.allCases.map { .category($0) }
    }

    /// How far back to show (and share)
    enum Period: Int, CaseIterable, Identifiable {
        case tenMinutes = 10
        case oneHour = 60
        case oneDay = 1440
        case all = 0

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .tenMinutes: "直近10分"
            case .oneHour: "直近1時間"
            case .oneDay: "直近24時間"
            case .all: "すべて"
            }
        }

        func since(_ now: Date) -> Date? {
            self == .all ? nil : now.addingTimeInterval(-Double(rawValue) * 60)
        }
    }

    @State private var entries: [KeyboardLog.Entry] = []
    @State private var totalCount = 0
    @State private var scope: Scope = .all
    @State private var period: Period = .oneHour
    @State private var recording: [KeyboardLog.Category: Bool] = [:]
    @State private var isConfirmingClear = false

    private var shareText: String { KeyboardLog.text(of: entries) }

    var body: some View {
        List {
            Section {
                Picker("種類", selection: $scope) {
                    ForEach(Scope.choices, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("期間", selection: $period) {
                    ForEach(Period.allCases) { Text($0.title).tag($0) }
                }
            } header: {
                DescribedSectionHeader(
                    title: "表示する記録",
                    description: "\(entries.count)行・\(shareText.count)文字（全部で\(totalCount)行）。共有ボタンでは、ここで絞り込んだ分だけを送ります。"
                )
            }
            Section {
                if entries.isEmpty {
                    Text(totalCount == 0
                        ? "記録はまだありません。キーボードの「フルアクセスを許可」がオンでないと記録されません。"
                        : "この絞り込みに当てはまる記録はありません。")
                        .foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    Text(entry.line)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(entry.isWarning ? Color.red : Color.primary)
                        .textSelection(.enabled)
                }
            } footer: {
                Text("新しい順。[ ] の中はその時点のキーボードのメモリ使用量です。キーボードは使うメモリが多すぎると iOS に止められます。")
            }
            Section {
                ForEach(KeyboardLog.Category.allCases.filter(\.isOptional)) { category in
                    Toggle(category.title, isOn: Binding(
                        get: { recording[category] ?? category.isRecordedByDefault },
                        set: { isOn in
                            recording[category] = isOn
                            KeyboardLog.setRecording(category, isOn)
                        }
                    ))
                }
            } header: {
                DescribedSectionHeader(
                    title: "詳しい記録",
                    description: "不具合を調べるときだけオンにしてください。オンにするとキーを押すたびに記録が増え、ログが長くなります。起動・表示・メモリなどの動作の記録はいつも残ります。"
                )
            }
        }
        .navigationTitle("キーボードのログ")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up")
                }
                .disabled(entries.isEmpty)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("消去", systemImage: "trash", role: .destructive) {
                    isConfirmingClear = true
                }
                .disabled(totalCount == 0)
            }
        }
        .refreshable { reload() }
        .onAppear(perform: reload)
        .onChange(of: scope) { reload() }
        .onChange(of: period) { reload() }
        .confirmationDialog("ログを消去しますか？", isPresented: $isConfirmingClear, titleVisibility: .visible) {
            Button("消去", role: .destructive) {
                KeyboardLog.clear()
                reload()
            }
        }
    }

    private func reload() {
        let now = Date()
        let all = KeyboardLog.load()
        totalCount = all.count
        entries = all.filter { entry in
            if let since = period.since(now), let date = entry.date(now: now), date < since { return false }
            return scope.includes(entry)
        }
        for category in KeyboardLog.Category.allCases where category.isOptional {
            recording[category] = KeyboardLog.isRecording(category)
        }
    }
}
