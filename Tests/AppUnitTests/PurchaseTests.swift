import StoreKitTest
import XCTest
@testable import AppTestHost

/// The purchase, against a local App Store (Kanaria.storekit), and what the keyboard reads of it
@MainActor
final class PurchaseTests: XCTestCase {
    private static let productID = "tech.web_apps.kanaria.themes"
    private var session: SKTestSession!

    override func setUp() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Kanaria", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        PaidFeatures.unlocked = []
    }

    override func tearDown() async throws {
        session.clearTransactions()
        PaidFeatures.unlocked = []
    }

    func testPurchaseUnlocksForTheKeyboard() async throws {
        let store = PurchaseStore()
        await store.refresh()
        XCTAssertFalse(store.isUnlocked(.themes))
        XCTAssertFalse(PaidFeatures.isUnlocked(.themes))

        await store.loadProducts()
        XCTAssertEqual(store.loaded[Self.productID]?.id, Self.productID)
        let outcome = try await store.purchase(Self.productID)
        XCTAssertEqual(outcome, .purchased)
        XCTAssertTrue(store.isUnlocked(.themes))
        XCTAssertTrue(PaidFeatures.isUnlocked(.themes))
    }

    /// Bought before (on another device, or before reinstalling): found at launch without buying again
    func testEarlierPurchaseIsFoundAtLaunch() async throws {
        _ = try await session.buyProduct(identifier: Self.productID)
        let store = PurchaseStore()
        await store.refresh()
        XCTAssertTrue(store.isUnlocked(.themes))
        XCTAssertTrue(PaidFeatures.isUnlocked(.themes))
    }

    func testRefundLocksAgain() async throws {
        let transaction = try await session.buyProduct(identifier: Self.productID)
        let store = PurchaseStore()
        await store.refresh()
        XCTAssertTrue(PaidFeatures.isUnlocked(.themes))

        try session.refundTransaction(identifier: UInt(transaction.id))
        // The refund reaches StoreKit a moment later
        for _ in 0..<50 where PaidFeatures.isUnlocked(.themes) {
            try await Task.sleep(for: .milliseconds(100))
            await store.refresh()
        }
        XCTAssertFalse(store.isUnlocked(.themes))
        XCTAssertFalse(PaidFeatures.isUnlocked(.themes))
    }

    /// Kanaria Dev has nothing to buy
    func testAlwaysUnlocked() async {
        let store = PurchaseStore(alwaysUnlocked: true)
        await store.refresh()
        XCTAssertTrue(store.isUnlocked(.themes))
        XCTAssertTrue(PaidFeatures.isUnlocked(.themes))
    }

    /// A settings file made by someone who bought must not unlock for the one who imports it
    func testExportedSettingsDoNotCarryThePurchase() throws {
        PaidFeatures.unlocked = [.themes]
        let data = try KeyboardBackup.current().fileData()
        PaidFeatures.unlocked = []
        try KeyboardBackup.decode(data).apply()
        XCTAssertFalse(PaidFeatures.isUnlocked(.themes))
    }
}
