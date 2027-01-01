import SwiftUI

/// One button that measures the zenz models on this iPhone
struct ZenzBenchmarkView: View {
    @State private var results: [ZenzBenchmark.Measurement] = []
    /// What is being done now, nil when nothing is
    @State private var progress: String?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("計測する") { Task { await measure() } }
                        .disabled(progress != nil)
                        .accessibilityIdentifier("zenz-measure")
                    if let progress {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(progress)
                        }
                    }
                    if let failure {
                        Text(failure)
                            .accessibilityIdentifier("zenz-failure")
                    }
                } header: {
                    DescribedSectionHeader(
                        title: "Zenzaiのモデルを比べる",
                        description: "設定で選べる2つ（v3.2のsmall・xsmall）と、新しいモデル（v3.5 xsmall）で、候補を並べ替える速さと、使うメモリを測ります。はじめの1回は、新しいモデル（約58MB）を取ってきます。終わるまで、この画面を開いたままにしてください。"
                    )
                }
                if !results.isEmpty { resultSection }
            }
            .navigationTitle("Zenzaiの計測")
        }
    }

    private var resultSection: some View {
        Section {
            ForEach(results, id: \.model) { result in
                VStack(alignment: .leading, spacing: 4) {
                    Text(result.model)
                        .font(.lineSeed(.body, bold: true))
                    LabeledContent("速さ（中央値）", value: milliseconds(result.time(at: 0.5)))
                    LabeledContent("速さ（95%）", value: milliseconds(result.time(at: 0.95)))
                    LabeledContent("増えたメモリ", value: String(format: "%.0fMB", result.memoryAtMost))
                    LabeledContent("読み込み", value: milliseconds(result.loading))
                }
            }
        } header: {
            HStack {
                Text("結果")
                Spacer()
                Button("コピー", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = ZenzBenchmark.report(
                        results, device: DeviceModel.identifier, system: UIDevice.current.systemVersion
                    )
                }
                .labelStyle(.iconOnly)
                .disabled(progress != nil)
                .accessibilityIdentifier("zenz-copy")
            }
            .textCase(nil)
        }
    }

    private func milliseconds(_ time: TimeInterval) -> String {
        String(format: "%.1fms", time * 1000)
    }

    private func measure() async {
        results = []
        failure = nil
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            progress = nil
            UIApplication.shared.isIdleTimerDisabled = false
        }
        do {
            // All files first, so that a download does not run beside a measurement
            var files: [(ZenzBenchmark.Model, URL)] = []
            for model in ZenzBenchmark.Model.all {
                progress = "\(model.name)を用意しています"
                files.append((model, try await ZenzBenchmark.file(of: model)))
            }
            for (model, file) in files {
                progress = "\(model.name)を測っています"
                results.append(try await Task.detached(priority: .userInitiated) {
                    try ZenzBenchmark.measure(model, file: file)
                }.value)
            }
        } catch {
            failure = error.localizedDescription
        }
    }
}
