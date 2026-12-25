import Conversion
import SwiftUI

/// A wrong conversion to report. Only what the user typed on the report screen, never what was typed with the keyboard
struct ConversionReport: Equatable {
    static let formURL = URL(string: "https://tally.so/r/LD0VJz")!
    /// The text travels in the form's address, which must not get too long
    static let maxLength = 100
    static let maxNoteLength = 500

    var reading = ""
    var actual = ""
    var expected = ""
    var note = ""

    var isTooLong: Bool {
        [reading, actual, expected].contains { Self.trimmed($0).count > Self.maxLength }
            || Self.trimmed(note).count > Self.maxNoteLength
    }

    /// Everything but the note is needed to look into it
    var canSend: Bool {
        ![reading, actual, expected].contains { Self.trimmed($0).isEmpty } && !isTooLong
    }

    /// The form with the report filled in. The names match the form's hidden fields
    @MainActor
    func url(engine: EngineID, zenzai: Bool) -> URL {
        var items = [
            URLQueryItem(name: "engine", value: engine.rawValue),
            URLQueryItem(name: "zenzai", value: zenzai ? "on" : "off"),
            URLQueryItem(name: "reading", value: Self.trimmed(reading)),
            URLQueryItem(name: "actual", value: Self.trimmed(actual)),
            URLQueryItem(name: "expected", value: Self.trimmed(expected)),
        ]
        if !Self.trimmed(note).isEmpty {
            items.append(URLQueryItem(name: "note", value: Self.trimmed(note)))
        }
        return FeedbackLink.url(form: Self.formURL, appName: AppName.current, items: items)
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Write down a wrong conversion, then open the form in the browser with it filled in.
/// The screen closes once the form is open, so that the user comes back to the settings
struct ConversionReportView: View {
    /// The report the form was last opened with, kept until the app quits: the form cannot be edited,
    /// so correcting it means opening it again from here
    @Binding var lastOpened: ConversionReport?
    @State private var report = ConversionReport()
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    private let engine = ConversionEngines.descriptor(KeyboardSettings.conversionEngine)
    /// Off for an engine that does not use Zenzai, whatever the setting says
    private var zenzai: Bool { KeyboardSettings.zenzaiEnabled && engine.zenzaiDescription != nil }

    var body: some View {
        Form {
            if let lastOpened, report == ConversionReport() {
                Section {
                    Button("前に書いた内容を入れる") { report = lastOpened }
                        .accessibilityIdentifier("report-restore")
                } footer: {
                    Text("フォームを開いたあとで直したいときに使います。")
                }
            }
            Section("読み") {
                TextField("例: きかいをのがす", text: $report.reading)
                    .accessibilityIdentifier("report-reading")
            }
            Section("出た変換") {
                TextField("例: 機械を逃す", text: $report.actual)
                    .accessibilityIdentifier("report-actual")
            }
            Section("出てほしかった変換") {
                TextField("例: 機会を逃す", text: $report.expected)
                    .accessibilityIdentifier("report-expected")
            }
            Section {
                TextField("例: 「逃す」が続くときは「機会」のほうが自然", text: $report.note, axis: .vertical)
                    .lineLimit(3...8)
                    .accessibilityIdentifier("report-note")
            } header: {
                DescribedSectionHeader(title: "ひとこと（任意）", description: "その変換にしたい理由や、前後の文があれば書いてください。")
            }
            Section {
                Button {
                    openURL(report.url(engine: engine.id, zenzai: zenzai)) { isOpen in
                        // Otherwise stay, with what was written
                        guard isOpen else { return }
                        lastOpened = report
                        dismiss()
                    }
                } label: {
                    Label("フォームを開いて送る", systemImage: "paperplane")
                }
                .disabled(!report.canSend)
                .accessibilityIdentifier("report-send")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if report.isTooLong {
                        Text("長すぎます。読みと変換は\(ConversionReport.maxLength)文字まで、ひとことは\(ConversionReport.maxNoteLength)文字までにしてください。")
                            .foregroundStyle(Color.red)
                            .accessibilityIdentifier("report-too-long")
                    }
                    Text("ここに書いた内容が入ったフォーム（Tally）が、ブラウザで開きます。名前や連絡先などが入っていないか確かめてから、フォームの「送信」を押してください。")
                    Text("変換エンジン（\(engine.name)、Zenzaiは\(zenzai ? "オン" : "オフ")）、アプリとiOSのバージョン、機種名も一緒に入ります。キーボードで打った文字や学習の記録は入りません。")
                }
            }
        }
        .navigationTitle("誤変換の報告")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
    }
}

#Preview {
    NavigationStack {
        ConversionReportView(lastOpened: .constant(nil))
    }
}
