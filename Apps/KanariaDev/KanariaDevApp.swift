import Combine
import SwiftUI

/// Kanaria Dev: Kanaria with what is needed to develop it (Dev/). A separate app, given out on TestFlight only
@main
struct KanariaDevApp: App {
    @StateObject private var model = Model()
    // The paid features are open here: this app has its own Bundle ID, and nothing to buy
    @State private var purchases = PurchaseStore(alwaysUnlocked: true)

    init() {
        AppFont.setUp()
        DefaultEngine.decideInApp(isKeyboardAdded: KeyboardInstallation.isAdded)
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                KeyboardGuideView(addedSection: AnyView(RomajiSection()))
                    // The screen reads the settings when it is made, so make it again after a copy has changed them
                    .id(model.settingsVersion)
                    .tabItem { Label("キーボード", systemImage: "keyboard") }
                Group {
                    if let store = InputRecordStore.own {
                        InputRecordView(store: store)
                    } else {
                        Text("記録を置く場所を開けませんでした。")
                    }
                }
                .tabItem { Label("入力の記録", systemImage: "text.badge.checkmark") }
                SyrinxLookupView(learning: .own)
                    .tabItem { Label("Syrinx", systemImage: "text.magnifyingglass") }
                ZenzBenchmarkView()
                    .tabItem { Label("Zenzai", systemImage: "stopwatch") }
                Group {
                    if let copy = model.copy {
                        DataCopyView(copy: copy)
                    } else {
                        Text("Kanariaと共有する場所を開けませんでした。")
                    }
                }
                .tabItem { Label("データのコピー", systemImage: "arrow.left.arrow.right") }
            }
            .font(.lineSeed(.body))
            .environment(purchases)
        }
    }

    @MainActor
    private final class Model: ObservableObject {
        let copy = DataCopy()
        @Published private(set) var settingsVersion = 0

        init() {
            // The undo list changes exactly when settings are copied or put back
            copy?.$undos.dropFirst().map { _ in () }
                .receive(on: DispatchQueue.main)
                .scan(0) { count, _ in count + 1 }
                .assign(to: &$settingsVersion)
        }
    }
}
