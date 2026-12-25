import StoreKit
import SwiftUI

/// The button that buys a paid feature, for a Form section, with what came of it below.
/// Keep it in the section after buying too (it then shows only the message)
struct PurchaseButton: View {
    let feature: PaidFeature
    /// What is bought, in the button
    let name: String
    @Environment(PurchaseStore.self) private var store
    @State private var message: PurchaseMessage?
    @State private var isBuying = false

    var body: some View {
        if !store.isUnlocked(feature) {
            BusyButton(title: title, isBusy: isBuying, action: buy)
                .disabled(store.isPurchasing || isLoading)
                .accessibilityIdentifier("purchase-\(feature.rawValue)")
        }
        if let message { PurchaseMessageText(message: message) }
    }

    private var productID: String? { PurchaseStore.productID(for: feature) }
    private var isLoading: Bool { store.loaded.isEmpty && !store.loadFailed }

    private var title: String {
        if let product = productID.flatMap({ store.loaded[$0] }) { return "\(name)を\(product.displayPrice)で購入" }
        return isLoading ? "商品の情報を取得しています" : "\(name)を購入（商品の情報を取り直す）"
    }

    private func buy() async {
        guard let productID else { return }
        message = nil
        isBuying = true
        defer { isBuying = false }
        do {
            switch try await store.purchase(productID) {
            case .purchased: message = .init(text: "購入しました。次にキーボードを出したときから使えます。")
            case .pending: message = .init(text: "承認を待っています。承認されると使えるようになります。")
            case .cancelled: break
            }
        } catch {
            message = .init(text: error.localizedDescription, isError: true)
        }
    }
}

/// The page about the seller, prices and refunds that Japanese law asks for where something is sold
struct CommerceDisclosureLink: View {
    static let url = URL(string: "https://privacy.web-apps.tech/tokushoho/")!

    var body: some View {
        Link(destination: Self.url) {
            HStack {
                Text("特定商取引法に基づく表示")
                Spacer()
                Image(systemName: "arrow.up.right.square")
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("commerce-disclosure")
    }
}

/// The button that finds earlier purchases and the link about the sale, in a section of its own
struct RestorePurchasesSection: View {
    @Environment(PurchaseStore.self) private var store
    @State private var message: PurchaseMessage?
    @State private var isRestoring = false

    var body: some View {
        Section {
            BusyButton(title: "購入を復元", isBusy: isRestoring, action: restore)
                .disabled(store.isPurchasing || isRestoring)
                .accessibilityIdentifier("purchase-restore")
            if let message { PurchaseMessageText(message: message) }
            CommerceDisclosureLink()
        } footer: {
            Text("どれも買い切りです。同じApple Accountのほかの端末で購入したものも、「購入を復元」で使えます。")
        }
    }

    private func restore() async {
        message = nil
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await store.restore()
            message = store.unlocked.isEmpty
                ? .init(text: "このApple Accountでの購入は見つかりませんでした。", isError: true)
                : .init(text: "購入を復元しました。")
        } catch StoreKitError.userCancelled {
            // Closed the sign-in
        } catch {
            message = .init(text: error.localizedDescription, isError: true)
        }
    }
}

private struct PurchaseMessage {
    let text: String
    var isError = false
}

private struct PurchaseMessageText: View {
    let message: PurchaseMessage

    var body: some View {
        Text(message.text)
            .font(.lineSeed(.footnote))
            .foregroundStyle(message.isError ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
    }
}

private struct BusyButton: View {
    let title: String
    let isBusy: Bool
    let action: () async -> Void

    var body: some View {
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
}
