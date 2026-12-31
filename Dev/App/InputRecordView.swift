import SwiftUI
import UniformTypeIdentifiers

/// The record of what was typed: pause it, look at it, export it and delete it
struct InputRecordView: View {
    let store: InputRecordStore

    @Environment(\.scenePhase) private var scenePhase
    @State private var isRecording = !InputRecordStore.isPaused
    @State private var size = 0
    @State private var recent: [InputRecord] = []
    @State private var problems: [InputRecord] = []

    @State private var period = Period.all
    @State private var from = Calendar.current.startOfDay(for: Date())
    @State private var to = Date()
    /// Reading the files for an export or a deletion
    @State private var isBusy = false
    @State private var exported: RecordDocument?
    /// What a deletion was confirmed for (fixed when asking, so that "the last hour" does not move)
    @State private var deletion: Deletion?
    @State private var message: String?

    private struct Deletion {
        var range: ClosedRange<Date>
        var commits: Int
    }

    enum Period: String, CaseIterable {
        case all = "すべて"
        case lastHour = "直近1時間"
        case today = "今日"
        case custom = "期間を選ぶ"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("入力を記録する", isOn: $isRecording)
                        .accessibilityIdentifier("record-toggle")
                    LabeledContent("たまっている量", value: Int64(size).formatted(.byteCount(style: .file)))
                } footer: {
                    Text("変換を開発するために、Kanaria Devのキーボードで打った読み・前後の文字・候補・選んだものを残します。この端末の中だけに置き、書き出したときだけ外に出ます。パスワードなどの欄では残しません。キーボードのフルアクセスが要ります。")
                }
                periodSection
                problemSection
                recentSection
            }
            .navigationTitle("入力の記録")
            .onChange(of: isRecording) { _, isRecording in InputRecordStore.isPaused = !isRecording }
            .onAppear(perform: reload)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { reload() }
            }
            .fileExporter(
                isPresented: Binding(get: { exported != nil }, set: { if !$0 { exported = nil } }),
                document: exported, contentType: RecordDocument.type,
                defaultFilename: "kanaria-dev-\(Date().formatted(.iso8601.year().month().day()))"
            ) { result in
                switch result {
                case .success: message = "書き出しました。"
                case .failure(let error): message = "書き出せませんでした: \(error.localizedDescription)"
                }
            }
            .confirmationDialog(
                "\(deletion?.commits ?? 0)件の記録を削除しますか？",
                isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
                titleVisibility: .visible, presenting: deletion
            ) { deletion in
                Button("削除", role: .destructive) { delete(deletion.range) }
                Button("キャンセル", role: .cancel) {}
            } message: { _ in
                Text("元には戻せません。")
            }
        }
    }

    private var periodSection: some View {
        Section {
            Picker("期間", selection: $period) {
                ForEach(Period.allCases, id: \.self) { Text($0.rawValue) }
            }
            .accessibilityIdentifier("record-period")
            if period == .custom {
                DatePicker("から", selection: $from)
                DatePicker("まで", selection: $to, in: from...)
            }
            Button("書き出す", action: export)
                .disabled(isBusy)
                .accessibilityIdentifier("record-export")
            Button("削除", role: .destructive, action: askToDelete)
                .disabled(isBusy)
                .accessibilityIdentifier("record-delete")
            if let message {
                Text(message)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("record-message")
            }
        } header: {
            Text("書き出しと削除")
        }
    }

    @ViewBuilder
    private var problemSection: some View {
        if !problems.isEmpty {
            Section {
                ForEach(problems) { record in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.problem ?? "")
                        Text(record.at.formatted(date: .numeric, time: .standard))
                            .font(.lineSeed(.footnote))
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("record-problem")
                }
            } header: {
                Text("キーボードの自己点検で見つけたもの")
            }
        }
    }

    private var recentSection: some View {
        Section {
            if recent.isEmpty {
                Text("まだ記録がありません")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("record-empty")
            }
            ForEach(recent) { record in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(record.target ?? "") → \(record.text ?? "")")
                    Text(detail(record))
                        .font(.lineSeed(.footnote))
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("最近の記録")
        }
    }

    private func detail(_ record: InputRecord) -> String {
        let rank = record.rank.map { "\($0)番目" } ?? "変換しない"
        return "\(record.at.formatted(date: .numeric, time: .standard))・\(rank)・\(record.engine ?? "候補なし")"
    }

    // MARK: - Actions

    static func range(_ period: Period, from: Date, to: Date, now: Date = Date()) -> ClosedRange<Date> {
        let calendar = Calendar.current
        switch period {
        case .all: return .distantPast ... .distantFuture
        case .lastHour: return now.addingTimeInterval(-60 * 60) ... .distantFuture
        case .today: return calendar.startOfDay(for: now) ... .distantFuture
        case .custom:
            // The picker shows minutes: from the start of the first to the end of the last
            let start = calendar.dateInterval(of: .minute, for: from)?.start ?? from
            let end = calendar.dateInterval(of: .minute, for: to)?.end.addingTimeInterval(-0.001) ?? to
            return start...max(start, end)
        }
    }

    private func reload() {
        let store = store
        Task {
            (size, recent, problems) = await Task.detached {
                (store.size, store.recent(60).filter { $0.event == .commit }, store.problems(10))
            }.value
        }
    }

    /// Read the records of a period away from the main thread
    private func read(_ range: ClosedRange<Date>, then: @escaping ((data: Data, commits: Int)) -> Void) {
        message = nil
        isBusy = true
        let store = store
        Task {
            let result = await Task.detached { Result { try store.export(range) } }.value
            isBusy = false
            switch result {
            case .success(let records) where records.data.isEmpty: message = "この期間の記録はありません。"
            case .success(let records): then(records)
            case .failure(let error): message = "記録を読めませんでした: \(error.localizedDescription)"
            }
        }
    }

    private func export() {
        read(Self.range(period, from: from, to: to)) { exported = RecordDocument(data: $0.data) }
    }

    private func askToDelete() {
        let range = Self.range(period, from: from, to: to)
        read(range) { deletion = Deletion(range: range, commits: $0.commits) }
    }

    private func delete(_ range: ClosedRange<Date>) {
        do {
            try store.delete(range)
            message = "削除しました。"
        } catch {
            message = "削除できませんでした: \(error.localizedDescription)"
        }
        reload()
    }
}

/// The exported file (JSON Lines)
struct RecordDocument: FileDocument {
    static let type = UTType(filenameExtension: "jsonl") ?? .json
    static var readableContentTypes: [UTType] { [type] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
