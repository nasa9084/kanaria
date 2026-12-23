import Foundation
import Observation
import StoreKit

/// The one-time (non-consumable) purchase that unlocks the paid features.
/// What was bought is asked of StoreKit at every launch; the result is saved in PaidFeatures for the keyboard
@Observable
@MainActor
final class PurchaseStore {
    /// The product in App Store Connect
    static let productID = "tech.web_apps.kanaria.plus"

    private(set) var product: Product?
    private(set) var isUnlocked = PaidFeatures.isUnlocked
    private(set) var isPurchasing = false
    /// The product could not be loaded (offline, or not set up in App Store Connect yet)
    private(set) var loadFailed = false

    enum Outcome {
        case purchased
        /// Waiting for approval (Ask to Buy) or for the payment to go through; unlocks by itself later
        case pending
        case cancelled
    }

    private let alwaysUnlocked: Bool
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// - Parameter alwaysUnlocked: for Kanaria Dev, which has its own Bundle ID and so nothing to buy
    init(alwaysUnlocked: Bool = false) {
        self.alwaysUnlocked = alwaysUnlocked
        // Purchases approved later, made on another device, or refunded
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case let .verified(transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    deinit {
        updates?.cancel()
    }

    func loadProduct() async {
        do {
            product = try await Product.products(for: [Self.productID]).first
            loadFailed = product == nil
        } catch {
            loadFailed = true
        }
    }

    /// Reads what this Apple Account has bought. StoreKit keeps a copy on the device, so it works offline too
    func refresh() async {
        var unlocked = alwaysUnlocked
        for await result in Transaction.currentEntitlements {
            if case let .verified(transaction) = result, transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                unlocked = true
            }
        }
        isUnlocked = unlocked
        PaidFeatures.isUnlocked = unlocked
    }

    func purchase() async throws -> Outcome {
        guard !isPurchasing else { return .cancelled }
        isPurchasing = true
        defer { isPurchasing = false }
        if product == nil { await loadProduct() }
        guard let product else { throw PurchaseError.unavailable }
        switch try await product.purchase() {
        case let .success(.verified(transaction)):
            await transaction.finish()
            await refresh()
            return .purchased
        case .success(.unverified):
            throw PurchaseError.unverified
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    /// Asks the App Store for this Apple Account's purchases again (it may ask to sign in, so only from the button)
    func restore() async throws {
        try await AppStore.sync()
        await refresh()
    }

    enum PurchaseError: LocalizedError {
        case unavailable
        case unverified

        var errorDescription: String? {
            switch self {
            case .unavailable: "App Storeから商品の情報を取れませんでした。通信できる状態でもう一度試してください。"
            case .unverified: "購入を確かめられませんでした。"
            }
        }
    }
}
