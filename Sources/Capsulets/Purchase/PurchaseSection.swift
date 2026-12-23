import StoreKit
import SwiftUI

/// The buttons to buy the paid features and to restore the purchase, for a Form.
/// What the purchase contains is explained by the screen that shows them
struct PurchaseSection: View {
    @Environment(PurchaseStore.self) private var store
    @State private var message: String?
    @State private var isError = false
    @State private var isRestoring = false

    var body: some View {
        Section {
            if store.isUnlocked {
                Label("購入済み", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityIdentifier("purchase-done")
            } else {
                button(buyTitle, isBusy: store.isPurchasing, action: buy)
                    .disabled(isBusy || (store.product == nil && !store.loadFailed))
                    .accessibilityIdentifier("purchase-buy")
                button("購入を復元", isBusy: isRestoring, action: restore)
                    .disabled(isBusy)
                    .accessibilityIdentifier("purchase-restore")
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let message {
                    Text(message)
                        .foregroundStyle(isError ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
                if !store.isUnlocked {
                    Text("買い切りです。同じApple Accountのほかの端末でも、「購入を復元」で使えます。")
                }
            }
        }
        .task {
            if store.product == nil { await store.loadProduct() }
        }
    }

    private var isBusy: Bool { store.isPurchasing || isRestoring }

    private var buyTitle: String {
        if let product = store.product { return "\(product.displayPrice)で購入" }
        return store.loadFailed ? "購入（商品の情報を取り直す）" : "商品の情報を取得しています"
    }

    private func button(_ title: String, isBusy: Bool, action: @escaping () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            HStack {
                Text(title)
                if isBusy {
                    Spacer()
                    ProgressView()
                }
            }
        }
    }

    private func buy() async {
        show(nil)
        do {
            switch try await store.purchase() {
            case .purchased: show("購入しました。次にキーボードを出したときから使えます。")
            case .pending: show("承認を待っています。承認されると使えるようになります。")
            case .cancelled: break
            }
        } catch {
            show(error.localizedDescription, isError: true)
        }
    }

    private func restore() async {
        show(nil)
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await store.restore()
            if store.isUnlocked {
                show("購入を復元しました。次にキーボードを出したときから使えます。")
            } else {
                show("このApple Accountでの購入は見つかりませんでした。", isError: true)
            }
        } catch StoreKitError.userCancelled {
            // Closed the sign-in
        } catch {
            show(error.localizedDescription, isError: true)
        }
    }

    private func show(_ text: String?, isError: Bool = false) {
        message = text
        self.isError = isError
    }
}
