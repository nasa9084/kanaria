import StoreKit
import SwiftUI

/// Tips for the developer, at the bottom of the About screen. They say thanks and unlock nothing.
/// Only here: the app does not ask for them anywhere else, and the keyboard may not (App Review Guidelines 4.4)
struct TipSection: View {
    /// Set when a tip has been paid. The screen shows the alert (`tipThanks`)
    @Binding var isThanking: Bool
    @Environment(PurchaseStore.self) private var store
    @State private var message: PurchaseMessage?
    @State private var isLoading = false

    var body: some View {
        if store.offersTips {
            Section {
                if store.tips.isEmpty {
                    if isLoading {
                        Text("商品の情報を取得しています")
                            .foregroundStyle(.secondary)
                    } else {
                        Button("商品の情報を取り直す") {
                            Task { await load() }
                        }
                        .accessibilityIdentifier("tip-reload")
                    }
                }
                ForEach(store.tips, id: \.id) { product in
                    Button {
                        Task { await send(product) }
                    } label: {
                        LabeledContent(product.displayName, value: product.displayPrice)
                    }
                    .disabled(store.isPurchasing)
                    .accessibilityIdentifier(product.id)
                }
                if let message { PurchaseMessageText(message: message) }
            } header: {
                DescribedSectionHeader {
                    Text("開発を応援する")
                } description: {
                    Text("Kanariaの開発を応援できます。機能は変わりません。何度でも送れます。")
                        .accessibilityIdentifier("about-tips")
                }
                // On the header, not the section: a section hands it to its rows, and they change when loading fails,
                // which would start loading again
                .task { if store.tips.isEmpty { await load() } }
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        await store.loadProducts()
    }

    private func send(_ product: Product) async {
        message = nil
        do {
            switch try await store.purchase(product.id) {
            case .purchased: isThanking = true
            case .pending: message = .init(text: "承認を待っています。")
            case .cancelled: break
            }
        } catch {
            message = .init(text: error.localizedDescription, isError: true)
        }
    }
}

extension View {
    /// The thanks for a tip. An alert, because a line at the bottom of the list is easy to miss. For the whole list, not the
    /// section, whose rows and header may be off the screen
    func tipThanks(isPresented: Binding<Bool>) -> some View {
        alert("ありがとうございます！", isPresented: isPresented) {
            Button("閉じる", role: .cancel) {}
        } message: {
            Text("応援を受け取りました。これからの開発の励みにします。")
        }
    }
}
