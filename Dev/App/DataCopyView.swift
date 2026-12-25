import Combine
import SwiftUI

/// Copy the user's data between Kanaria and Kanaria Dev
struct DataCopyView: View {
    @ObservedObject var copy: DataCopy
    @State private var confirmedCopy: DataCopy.Direction?
    @State private var confirmedUndo: DataCopy.Direction?
    @State private var text = ""
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Form {
                if let step = copy.step {
                    progress(step)
                }
                if let message = copy.message {
                    Section {
                        Text(message.text)
                            .accessibilityIdentifier("copy-message")
                    }
                }
                section(.fromKanaria)
                section(.toKanaria)
            }
            .navigationTitle("データのコピー")
            .onReceive(timer) { _ in copy.proceed() }
            .confirmationDialog(
                confirmedCopy.map { "\($0.destinationName)のデータを置き換えますか？" } ?? "",
                isPresented: isPresented($confirmedCopy), titleVisibility: .visible, presenting: confirmedCopy
            ) { direction in
                Button("\(direction.destinationName)へコピー") { copy.start(direction) }
                Button("キャンセル", role: .cancel) {}
            } message: { direction in
                Text("\(direction.destinationName)の変換の学習・設定・定型文・登録した単語を、\(direction.sourceName)と同じにします。今の\(direction.destinationName)の分は控えておくので、あとで戻せます。\(copy.undos[direction] == nil ? "" : "前回の控えは、今の分に置き換わります。")")
            }
            .confirmationDialog(
                confirmedUndo.map { "\($0.destinationName)をコピーする前に戻しますか？" } ?? "",
                isPresented: isPresented($confirmedUndo), titleVisibility: .visible, presenting: confirmedUndo
            ) { direction in
                Button("戻す", role: .destructive) { copy.undo(direction) }
                Button("キャンセル", role: .cancel) {}
            } message: { direction in
                Text("コピーしたあとに\(direction.destinationName)で覚えた学習や、変えた設定は消えます。")
            }
        }
    }

    private func isPresented(_ direction: Binding<DataCopy.Direction?>) -> Binding<Bool> {
        Binding(get: { direction.wrappedValue != nil }, set: { if !$0 { direction.wrappedValue = nil } })
    }

    private func section(_ direction: DataCopy.Direction) -> some View {
        Section {
            Button("\(direction.sourceName)から\(direction.destinationName)へコピー") { confirmedCopy = direction }
                .disabled(copy.step != nil)
                .accessibilityIdentifier("copy-\(direction.rawValue)")
            if let undo = copy.undos[direction] {
                Button("\(direction.destinationName)をコピーする前に戻す", role: .destructive) { confirmedUndo = direction }
                    .disabled(isWaitingForSource)
                    .accessibilityIdentifier("undo-\(direction.rawValue)")
                Text("コピーした日時: \(undo.copiedAt.formatted(date: .numeric, time: .shortened))")
                    .font(.lineSeed(.footnote))
                    .foregroundStyle(.secondary)
            }
        } header: {
            DescribedSectionHeader {
                Text(direction == .fromKanaria ? "取り込む" : "Kanariaに戻る")
            } description: {
                switch direction {
                case .fromKanaria:
                    Text("Kanariaで育てたデータを、Kanaria Devで使います。")
                case .toKanaria:
                    Text("Kanaria Devで育てたデータを、Kanariaへ持って帰ります。")
                }
            }
        }
    }

    private var isWaitingForSource: Bool {
        if case .waitingForSource = copy.step { return true }
        return false
    }

    /// What to do now: open the keyboard being waited for, right here
    private func progress(_ step: DataCopy.Step) -> some View {
        let keyboard = isWaitingForSource ? step.direction.sourceName : step.direction.destinationName
        return Section {
            HStack(spacing: 12) {
                ProgressView()
                Text("\(keyboard)のキーボードを開いてください")
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("copy-waiting")
            TextField("ここをタップして、キーボードを切り替える", text: $text)
            Button(isWaitingForSource ? "やめる" : "待つのをやめる") { copy.stopWaiting() }
                .accessibilityIdentifier("copy-stop")
        } header: {
            DescribedSectionHeader {
                Text(title(step))
            } description: {
                if isWaitingForSource {
                    Text("学習データはキーボードの中にあるので、キーボードを1回開いたときに写します。すでに\(keyboard)が出ているときは、別のキーボードに切り替えてから戻してください。進まないときは、\(keyboard)が1.3以降で、フルアクセスがオンか確かめてください。")
                } else {
                    Text("設定・定型文・単語は済みました。学習データは、\(keyboard)のキーボードを次に開いたときに入れ替わります。ここで待たなくてもかまいません。\(keyboard)のフルアクセスがオフのときは、入れ替わってもここには出ません。")
                }
            }
        }
    }

    private func title(_ step: DataCopy.Step) -> String {
        switch step {
        case .waitingForSource(let direction, _): "\(direction.destinationName)へコピー（1/2）"
        case .waitingForDestination(let direction, _): "\(direction.destinationName)へコピー（2/2）"
        case .waitingForUndo(let direction, _): "\(direction.destinationName)をコピーする前に戻す"
        }
    }
}
