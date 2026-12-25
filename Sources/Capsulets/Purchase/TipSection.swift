import StoreKit
import SwiftUI

/// Tips for the developer, at the bottom of the About screen. They say thanks and unlock nothing.
/// Only here: the app does not ask for them anywhere else, and the keyboard may not (App Review Guidelines 4.4)
struct TipSection: View {
    /// How many tips were sent while the screen is open. The thanks show from the first, and the heart bounces for each.
    /// The screen keeps it, to scroll to the thanks (`scrollsToTipThanks`)
    @Binding var sentCount: Int
    @Environment(PurchaseStore.self) private var store
    @State private var message: PurchaseMessage?
    @State private var isLoading = false

    var body: some View {
        if store.offersTips {
            Section {
                if sentCount > 0 { TipThanks(sentCount: sentCount).id(TipThanks.scrollID) }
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
            case .purchased:
                withAnimation(.spring) { sentCount += 1 }
                AccessibilityNotification.Announcement(TipThanks.title + TipThanks.text).post()
            case .pending: message = .init(text: "承認を待っています。")
            case .cancelled: break
            }
        } catch {
            message = .init(text: error.localizedDescription, isError: true)
        }
    }

    /// Buying never finishes on the simulator, so the screenshots ask for the thanks (Debug builds only)
    static var initialSentCount: Int {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-KanariaTipThanks") { return 1 }
        #endif
        return 0
    }
}

extension View {
    /// For the list with the TipSection in it: brings the thanks onto the screen. They go in above the row that was tapped,
    /// which can be at the bottom edge with no room left for them
    func scrollsToTipThanks(sentCount: Int) -> some View {
        ScrollViewReader { scroll in
            onChange(of: sentCount, initial: true) {
                guard sentCount > 0 else { return }
                Task {
                    // The list has the new row a moment later
                    try? await Task.sleep(for: .milliseconds(100))
                    withAnimation { scroll.scrollTo(TipThanks.scrollID, anchor: .center) }
                }
            }
        }
    }
}

/// The thanks for a tip, at the top of the section, right above what was tapped. Not an alert: the App Store has just shown
/// its own, and there is nothing to choose in this one
private struct TipThanks: View {
    static let scrollID = "tip-thanks"
    static let title = "ありがとうございます！"
    static let text = "応援を受け取りました！これからの開発の励みにします！"

    let sentCount: Int

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "heart.fill")
                .font(.system(size: 44))
                .foregroundStyle(.pink)
                .symbolEffect(.bounce, value: sentCount)
                .accessibilityHidden(true)
            Text(Self.title)
                .font(.lineSeed(.title2, bold: true))
            Text(Self.text)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tip-thanks")
    }
}
