import SwiftUI

/// The slider for the flick sensitivity of all character keys, and the way to the per-key settings (a section of the settings screen)
struct FlickSensitivitySection: View {
    @Binding var distance: Double
    /// The number of keys with their own setting (reloaded when coming back from the per-key screen)
    @Binding var overrideCount: Int

    var body: some View {
        Section {
            FlickDistanceSlider(title: "すべてのキー", distance: $distance, identifier: "flick-distance")
            if distance != FlickSensitivity.defaultDistance {
                Button("ふつうに戻す") { distance = FlickSensitivity.defaultDistance }
                    .accessibilityIdentifier("flick-distance-reset")
            }
            NavigationLink {
                FlickSensitivityKeysView()
                    .onDisappear { overrideCount = KeyboardSettings.flickDistanceOverrides.count }
            } label: {
                LabeledContent("キーごとの感度", value: overrideCount == 0 ? "なし" : "\(overrideCount)個")
            }
            .accessibilityIdentifier("flick-distance-keys")
        } header: {
            DescribedSectionHeader(
                title: "フリックの感度",
                description: "文字のキーで、どれだけ指を動かしたらフリックになるか。敏感にするほど、少し動いただけでフリックになります。タップのつもりが別の文字になるときは鈍めに、フリックがタップになるときは敏感にします。削除キーで行頭・行末まで消すフリックの感度は「キーごとの感度」の削除キーで変えます。"
            )
        }
        .onChange(of: distance) { _, value in
            KeyboardSettings.flickDistance = value
        }
    }
}

/// A slider for a flick distance, with its value in words
struct FlickDistanceSlider: View {
    let title: String
    @Binding var distance: Double
    let identifier: String
    /// The key whose setting this is (its range differs for the delete key); nil for all keys
    var keyID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title, value: FlickSensitivity.description(distance, for: keyID))
            Slider(value: $distance, in: FlickSensitivity.range(for: keyID), step: FlickSensitivity.step(for: keyID)) {
                Text(title)
            } minimumValueLabel: {
                Text("敏感").font(.lineSeed(.caption))
            } maximumValueLabel: {
                Text("鈍い").font(.lineSeed(.caption))
            }
            .accessibilityIdentifier(identifier)
            .accessibilityValue(FlickSensitivity.description(distance, for: keyID))
        }
    }
}

/// Per-key flick sensitivity: tap a key in the picture of the keyboard, then move its slider
struct FlickSensitivityKeysView: View {
    @State private var page: FlickSensitivity.Page = .kana
    @State private var selectedID: String?
    @State private var overrides = KeyboardSettings.flickDistanceOverrides
    @State private var text = ""
    @State private var isConfirmingResetAll = false
    @Environment(\.colorScheme) private var colorScheme

    private var allKeysDistance: Double { KeyboardSettings.flickDistance }

    var body: some View {
        Form {
            Section("試し打ち") {
                TextField("ここで打って試せます", text: $text, axis: .vertical)
                    .accessibilityIdentifier("flick-keys-try")
            }
            Section {
                Picker("ページ", selection: $page) {
                    ForEach(FlickSensitivity.Page.allCases, id: \.self) { page in
                        Text(page.title).tag(page)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("flick-keys-page")
                keyPicture
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            } footer: {
                Text(pageFooter)
            }
            if let selectedID, let key = selectedKey {
                Section {
                    FlickDistanceSlider(
                        title: isDelete ? "削除キー（行頭・行末まで消す）" : "「\(key.title)」のキー",
                        distance: Binding(
                            get: { overrides[selectedID] ?? KeyboardSettings.flickDistance(for: selectedID) },
                            set: { setOverride($0, for: selectedID) }
                        ),
                        identifier: "flick-key-distance",
                        keyID: selectedID
                    )
                    if overrides[selectedID] != nil {
                        Button(isDelete ? "ふつうに戻す" : "すべてのキーの設定に戻す") { setOverride(nil, for: selectedID) }
                            .accessibilityIdentifier("flick-key-reset")
                    }
                } footer: {
                    if isDelete {
                        Text("削除キーを左・上にフリックして行頭・行末まで消すとき、どれだけ指を動かしたら反応するか。間違えて消すと困るので、「すべてのキー」の設定には合わせず、ふつうは \(FlickSensitivity.description(FlickSensitivity.deleteDefaultDistance, for: FlickSensitivity.deleteKeyID)) です。")
                    } else {
                        Text("すべてのキーの設定は \(FlickSensitivity.description(allKeysDistance))。")
                    }
                }
            }
            if !overrides.isEmpty {
                Section {
                    Button("キーごとの感度をすべて消す", role: .destructive) { isConfirmingResetAll = true }
                        .accessibilityIdentifier("flick-keys-reset-all")
                }
            }
        }
        .navigationTitle("キーごとの感度")
        .navigationBarTitleDisplayMode(.inline)
        // The delete key is on every page, so it stays chosen
        .onChange(of: page) { _, _ in if !isDelete { selectedID = nil } }
        .confirmationDialog("キーごとの感度をすべて消しますか？", isPresented: $isConfirmingResetAll, titleVisibility: .visible) {
            Button("すべて消す", role: .destructive) {
                KeyboardSettings.flickDistanceOverrides = [:]
                overrides = [:]
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("どのキーも「すべてのキー」の感度になります。")
        }
    }

    private var pageFooter: String {
        let base = "キーをタップして選びます。印の付いたキーは、そのキーだけの感度になっています。"
        if page == .qwerty {
            return base + "QWERTYの英字は、設定で「上にフリックで大文字」か「上の段を下にフリックで数字」をオンにしたときと、「フリックの記号」で文字を入れたときだけフリックします。"
        }
        return base
    }

    private var selectedKey: FlickSensitivity.Key? {
        FlickSensitivity.pictureRows(of: page).joined().first { $0.id != nil && $0.id == selectedID }
    }

    private var isDelete: Bool { selectedID == FlickSensitivity.deleteKeyID }

    private var keyPicture: some View {
        VStack(spacing: 6) {
            ForEach(Array(FlickSensitivity.pictureRows(of: page).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { key in
                        keyButton(key)
                    }
                }
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray5)))
    }

    private func keyButton(_ key: FlickSensitivity.Key) -> some View {
        let isSelected = key.id != nil && key.id == selectedID
        let hasOverride = key.id.map { overrides[$0] != nil } ?? false
        return Button {
            selectedID = key.id
        } label: {
            Text(key.title)
                .font(.system(size: page == .qwerty ? 15 : 17))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, minHeight: 40)
                .foregroundStyle(key.id == nil ? Color.secondary : (isSelected ? Color.white : Color.primary))
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(isSelected ? Color.accentColor : (key.id == nil ? Color(.systemGray4) : keyColor))
                )
                .overlay(alignment: .topTrailing) {
                    if hasOverride {
                        Circle()
                            .fill(isSelected ? Color.white : Color.orange)
                            .frame(width: 7, height: 7)
                            .padding(4)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(key.id == nil)
        .accessibilityIdentifier(key.id.map { "flick-key-\($0)" } ?? "")
        .accessibilityValue(hasOverride ? "変更あり" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var keyColor: Color {
        colorScheme == .dark ? Color(.systemGray2) : Color.white
    }

    private func setOverride(_ distance: Double?, for id: String) {
        var values = KeyboardSettings.flickDistanceOverrides
        values[id] = distance
        KeyboardSettings.flickDistanceOverrides = values
        overrides = KeyboardSettings.flickDistanceOverrides
    }
}

/// The time within which letting go of a character key counts as a tap even if the finger slipped a little (a section of the settings screen)
struct QuickTapSection: View {
    @Binding var time: Double

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("タップとみなす時間", value: QuickTap.description(time))
                Slider(value: $time, in: QuickTap.range, step: QuickTap.step) {
                    Text("タップとみなす時間")
                } minimumValueLabel: {
                    Text("使わない").font(.lineSeed(.caption))
                } maximumValueLabel: {
                    Text("長め").font(.lineSeed(.caption))
                }
                .accessibilityIdentifier("quick-tap-time")
                .accessibilityValue(QuickTap.description(time))
            }
        } header: {
            DescribedSectionHeader(
                title: "すばやく離したときはタップ",
                description: "この時間より早く指を離したときは、指が少しずれてフリックの感度の距離を\(Int(QuickTap.extraDistance))ptまで超えても、タップとみなします。速く打つためにフリックを敏感にすると、タップのつもりが別の文字になるときに使います。0.08秒くらいから試してください。長くするほど、短く速いフリックがタップになりやすくなります。"
            )
        }
        .onChange(of: time) { _, value in
            KeyboardSettings.quickTapTime = value
        }
    }
}
