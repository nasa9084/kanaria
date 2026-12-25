import SwiftUI

/// A keyboard-only app (split out of Capsulets). It shows the same screen as Capsulets' "Keyboard" tab
@main
struct KeyboardApp: App {
    @State private var purchases = PurchaseStore()

    init() {
        DefaultEngine.decideInApp(isKeyboardAdded: KeyboardInstallation.isAdded)
        #if DEBUG
        if DemoData.isRequested { DemoData.install() }
        #endif
        AppFont.setUp()
    }

    var body: some Scene {
        WindowGroup {
            KeyboardGuideView()
                .font(.lineSeed(.body))
                .environment(purchases)
        }
    }
}
