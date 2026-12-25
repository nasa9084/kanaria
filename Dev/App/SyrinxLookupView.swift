import Combine
import Conversion
import SwiftUI

/// Look up what Syrinx gives for a reading, with the registered words and the learning on or off
struct SyrinxLookupView: View {
    let learning: SyrinxLearningCopy?

    @Environment(\.scenePhase) private var scenePhase
    @State private var query: SyrinxLookup.Query
    @State private var lookup: SyrinxLookup?
    /// Why there is no lookup
    @State private var failure: String?
    @State private var words: [UserDictionaryEntry] = []
    @State private var learningDate: Date?
    @State private var result = SyrinxLookup.Result()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(learning: SyrinxLearningCopy?, reading: String = "") {
        self.learning = learning
        _query = State(initialValue: SyrinxLookup.Query(reading: reading))
    }

    /// Everything the result depends on
    private struct Request: Equatable {
        var query: SyrinxLookup.Query
        var words: [UserDictionaryEntry]
        var learningDate: Date?
        var isReady: Bool
    }

    var body: some View {
        NavigationStack {
            Form {
                inputSection
                settingsSection
                if let failure {
                    Section { Text(failure) }
                } else if !result.rows.isEmpty {
                    resultSection
                    if !result.hidden.isEmpty { hiddenSection }
                }
            }
            .navigationTitle("Syrinxの候補")
            .onAppear(perform: reload)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { reload() }
            }
            // The keyboard brings its learning when it appears, which is after a field was tapped
            .onReceive(timer) { _ in
                if learning?.date != learningDate { reload() }
            }
            .task(id: Request(query: query, words: words, learningDate: learningDate, isReady: lookup != nil)) {
                guard let lookup else { return }
                var query = query
                query.reading = query.reading.trimmingCharacters(in: .whitespacesAndNewlines)
                let result = await lookup.look(up: query, words: words)
                if !Task.isCancelled { self.result = result }
            }
        }
    }

    // MARK: - Sections

    private var inputSection: some View {
        Section {
            // Kanaria does not learn or record what is typed in a field for a one-time code
            TextField("よみ（ひらがな）", text: $query.reading)
                .textContentType(.oneTimeCode)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("lookup-reading")
            TextField("前の文（なくてもよい）", text: $query.context, axis: .vertical)
                .textContentType(.oneTimeCode)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("lookup-context")
        } header: {
            DescribedSectionHeader(title: "調べる読み", description: "変換せずに、読みを打つだけで候補が出ます。ここで打ったものは、学習にも入力の記録にも残りません。")
        }
    }

    private var settingsSection: some View {
        Section {
            Toggle("単語登録を使う（\(words.count)語）", isOn: $query.usesUserDictionary)
                .accessibilityIdentifier("lookup-dictionary")
            Toggle("学習を使う", isOn: $query.usesLearning)
                .accessibilityIdentifier("lookup-learning")
        } footer: {
            Text(learningNote)
                .accessibilityIdentifier("lookup-learning-note")
        }
    }

    private var learningNote: String {
        if result.learningIsBroken { return "学習を読めなかったので、学習なしで変換しています。" }
        guard let learningDate else {
            return "学習がまだ届いていません。Kanaria Devのキーボードを開くと届きます（フルアクセスが要ります）。"
        }
        return "学習は\(learningDate.formatted(date: .numeric, time: .standard))の写しです。Kanaria Devのキーボードを開くたびに新しくなります。"
    }

    private var resultSection: some View {
        Section {
            ForEach(result.rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(row.rank)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.text)
                        Text(detail(row))
                            .font(.lineSeed(.footnote))
                            .foregroundStyle(.secondary)
                        ForEach(row.effects, id: \.factor) { effect in
                            Text(effect.label)
                                .font(.lineSeed(.footnote))
                                .foregroundStyle(.tint)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("lookup-row-\(row.rank)")
            }
        } header: {
            HStack {
                Text("候補（\(result.rows.count)件）")
                Spacer()
                Button("コピー", systemImage: "doc.on.doc") { UIPasteboard.general.string = report }
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("lookup-copy")
            }
            .textCase(nil)
        }
    }

    private var hiddenSection: some View {
        Section {
            ForEach(result.hidden, id: \.self) { hidden in
                VStack(alignment: .leading, spacing: 2) {
                    Text(hidden.text)
                    Text(hidden.label)
                        .font(.lineSeed(.footnote))
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("今は出ない候補")
                .textCase(nil)
        }
    }

    // MARK: - Text

    private func detail(_ row: SyrinxLookup.Row) -> String {
        let typed = query.reading.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts = [row.kind.label]
        if row.covered < typed.count { parts.append("先頭の\(row.covered)文字") }
        if row.reading != String(typed.prefix(row.covered)) { parts.append("読みは\(row.reading)") }
        return parts.joined(separator: "・")
    }

    /// The result as text, to paste into a report
    private var report: String {
        var lines = [
            "読み: \(query.reading)", "前の文: \(query.context.isEmpty ? "なし" : query.context)",
            "単語登録: \(query.usesUserDictionary ? "オン" : "オフ")、学習: \(query.usesLearning ? "オン" : "オフ")",
        ]
        lines += result.rows.map { row in
            "\(row.rank). \(row.text)（\(([detail(row)] + row.effects.map(\.label)).joined(separator: "、"))）"
        }
        if !result.hidden.isEmpty { lines.append("今は出ない候補:") }
        lines += result.hidden.map { "- \($0.text)（\($0.label)）" }
        return lines.joined(separator: "\n")
    }

    // MARK: - Loading

    private func reload() {
        // As the keyboard puts them together (KeyboardState.combinedUserDictionary)
        let own = UserDictionaryStore.load()
        words = own + UserDictionary.systemEntries((SystemUserDictionaryStore.load() ?? []).map { ($0.reading, $0.word) }, excluding: own)
        learningDate = learning?.date
        guard lookup == nil, failure == nil else { return }
        guard let dictionary = SyrinxLookup.bundledDictionary else {
            failure = "Syrinxの辞書が見つかりませんでした。"
            return
        }
        do {
            lookup = try SyrinxLookup(dictionary: dictionary, learning: learning)
        } catch {
            failure = "Syrinxの辞書を読めませんでした（\(error)）。"
        }
    }
}

private extension SyrinxLookup.Factor {
    var label: String {
        switch self {
        case .userDictionary: "単語登録"
        case .learning: "学習"
        case .context: "前の文"
        }
    }
}

private extension SyrinxLookup.Effect {
    var label: String {
        if let rankWithout { "\(factor.label)で上がった（なければ\(rankWithout)番目）" } else { "\(factor.label)があるので出ている" }
    }
}

private extension SyrinxLookup.Hidden {
    var label: String { "\(factor.label)がなければ\(rankWithout)番目に出る" }
}

private extension SyrinxLookup.Kind {
    var label: String {
        switch self {
        case .conversion: "変換"
        case .reading: "読みのまま"
        case .prediction: "予測"
        case .correction: "補正"
        case .symbol: "記号"
        case .number: "数字"
        case .date: "日付"
        }
    }
}
