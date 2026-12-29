import Foundation
import Observation
import StoreKit

/// The one-time (non-consumable) purchases that unlock the paid features, and the tips (consumables), which unlock nothing.
/// What was bought is asked of StoreKit at every launch; the result is saved in PaidFeatures for the keyboard
@Observable
@MainActor
final class PurchaseStore {
    /// The products in App Store Connect and what each unlocks. A product can unlock several features, and a feature can be
    /// in several products (on its own and in a set)
    /// The IDs are registered in App Store Connect and cannot be changed
    static let products: [String: Set<PaidFeature>] = [
        "tech.web_apps.kanaria.theme.spring": [.springThemes],
        "tech.web_apps.kanaria.theme.winter": [.winterThemes],
        "tech.web_apps.kanaria.theme.custom": [.customThemes],
        "tech.web_apps.kanaria.font.dot": [.dotFont],
        "tech.web_apps.kanaria.font.dela": [.delaFont],
        "tech.web_apps.kanaria.font.marker": [.markerFont],
        "tech.web_apps.kanaria.font.hachimaru": [.hachimaruFont],
        "tech.web_apps.kanaria.font.reggae": [.reggaeFont],
        "tech.web_apps.kanaria.font.stick": [.stickFont],
        "tech.web_apps.kanaria.font.zero": [.zeroFont],
    ]

    /// The product that sells only this feature
    static func productID(for feature: PaidFeature) -> String? {
        products.first { $0.value == [feature] }?.key
    }

    /// The tips, smallest first: おやつ ¥300, コーヒー ¥800, ランチ ¥1,500 (names and prices are set in App Store Connect). They can be bought any number of times
    static let tipProductIDs = [
        "tech.web_apps.kanaria.tip.small",
        "tech.web_apps.kanaria.tip.medium",
        "tech.web_apps.kanaria.tip.large",
    ]

    /// The products loaded from the App Store, by ID
    private(set) var loaded: [String: Product] = [:]
    private(set) var unlocked = PaidFeatures.unlocked
    private(set) var isPurchasing = false
    /// The products could not be loaded (offline, or not set up in App Store Connect yet)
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

    /// The tips that could be loaded, smallest first
    var tips: [Product] { Self.tipProductIDs.compactMap { loaded[$0] } }
    /// Kanaria Dev has nothing to buy, so no tips either
    var offersTips: Bool { !alwaysUnlocked }

    func isUnlocked(_ feature: PaidFeature) -> Bool { unlocked.contains(feature) }

    func loadProducts() async {
        do {
            let products = try await Product.products(for: Array(Self.products.keys) + Self.tipProductIDs)
            loaded = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            loadFailed = loaded.isEmpty
        } catch {
            loadFailed = true
        }
    }

    /// Reads what this Apple Account has bought. StoreKit keeps a copy on the device, so it works offline too
    func refresh() async {
        var features: Set<PaidFeature> = alwaysUnlocked ? Set(PaidFeature.allCases) : []
        for await result in Transaction.currentEntitlements {
            if case let .verified(transaction) = result, transaction.revocationDate == nil {
                features.formUnion(Self.products[transaction.productID] ?? [])
            }
        }
        unlocked = features
        PaidFeatures.unlocked = features
    }

    func purchase(_ productID: String) async throws -> Outcome {
        guard !isPurchasing else { return .cancelled }
        isPurchasing = true
        defer { isPurchasing = false }
        if loaded[productID] == nil { await loadProducts() }
        guard let product = loaded[productID] else { throw PurchaseError.unavailable }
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
