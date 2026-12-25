import SwiftUI
import UIKit

/// How to add the keyboard, and what Full Access is used for
struct KeyboardSetupView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Label("設定を開く", systemImage: "gear")
                }
                .accessibilityIdentifier("setup-open-settings")
            } header: {
                DescribedSectionHeader {
                    Text("キーボードを追加する")
                } description: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("1. 下のボタンで、設定の \(AppName.current) のページを開きます。")
                        Text("2. 「キーボード」をタップします。")
                        Text("3. 「\(AppName.current)」をオンにします。")
                        Text("4. 文字を打つ画面で、キーボードの地球儀のキーを長く押して「\(AppName.current)」を選びます。")
                        Text("設定アプリの「一般」→「キーボード」→「キーボード」→「新しいキーボードを追加」からも追加できます。")
                            .padding(.top, 4)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("setup-steps")
                }
            }

            Section {
                FullAccessRow(title: "クリップボードを入力", detail: "コピーした文字を、候補の欄から入力します。")
                FullAccessRow(title: "キーを押したときの音", detail: "")
                FullAccessRow(title: "キーボードのログ", detail: "困ったときに見るための記録を、アプリと共有する場所に書きます。")
                FullAccessRow(title: "「変換の学習を消す」が済んだかの表示", detail: "")
                FullAccessRow(title: "iOSのユーザ辞書の表示", detail: "単語の登録の画面に並べて出します。変換の候補には、オフのままでも出ます。")
            } header: {
                DescribedSectionHeader(
                    title: "フルアクセスで使えるようになるもの",
                    description: "フルアクセスは、設定の \(AppName.current) のページ →「キーボード」→「フルアクセスを許可」でオンにできます。オフのままでも、文字の入力・変換・定型文・登録した単語・学習は使えます。"
                )
            }
            .accessibilityIdentifier("setup-full-access")

            Section {
                Text("\(AppName.current) は通信をしません。打った文字や変換の学習は、この iPhone の中だけに置かれ、外へ送られることはありません。フルアクセスをオンにしても同じです。")
                    .font(.lineSeed(.callout))
                    .accessibilityIdentifier("setup-no-network")
            } header: {
                Text("打った文字について")
            }
        }
        .navigationTitle("キーボードの追加")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The first row of the settings screen: a link to the setup steps, which asks for attention while the keyboard is not added
struct KeyboardSetupSection: View {
    let isKeyboardAdded: Bool

    var body: some View {
        Section {
            NavigationLink {
                KeyboardSetupView()
            } label: {
                if isKeyboardAdded {
                    Text("キーボードの追加とフルアクセス")
                } else {
                    Label("キーボードを追加してください", systemImage: "exclamationmark.circle")
                }
            }
            .accessibilityIdentifier("keyboard-setup")
        } footer: {
            if !isKeyboardAdded {
                Text("\(AppName.current) のキーボードは、まだ追加されていません。")
            }
        }
    }
}

private struct FullAccessRow: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if !detail.isEmpty {
                Text(detail)
                    .font(.lineSeed(.footnote))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Whether the Kanaria keyboard is in the user's keyboard list
enum KeyboardInstallation {
    /// The keyboard extension's bundle ID, derived from the app's
    static var extensionBundleID: String {
        (Bundle.main.bundleIdentifier ?? "tech.web-apps.kanaria") + ".keyboard"
    }

    /// iOS lists the added keyboards' identifiers under this key in the app's defaults
    static var isAdded: Bool {
        isAdded(keyboards: UserDefaults.standard.array(forKey: "AppleKeyboards") as? [String], extensionID: extensionBundleID)
    }

    /// nil when the list cannot be read: treat it as added so the prompt does not nag
    static func isAdded(keyboards: [String]?, extensionID: String) -> Bool {
        guard let keyboards else { return true }
        return keyboards.contains(extensionID)
    }
}
