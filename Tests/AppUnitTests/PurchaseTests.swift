import StoreKitTest
import XCTest
@testable import AppTestHost

/// The purchase, against a local App Store (Kanaria.storekit), and what the keyboard reads of it
@MainActor
final class PurchaseTests: XCTestCase {
    private var session: SKTestSession!

    override func setUp() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Kanaria", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        PaidFeatures.isUnlocked = false
    }

    override func tearDown() async throws {
        session.clearTransactions()
        PaidFeatures.isUnlocked = false
    }

    func testPurchaseUnlocksForTheKeyboard() async throws {
        let store = PurchaseStore()
        await store.refresh()
        XCTAssertFalse(store.isUnlocked)
        XCTAssertFalse(PaidFeatures.isUnlocked)

        await store.loadProduct()
        XCTAssertEqual(store.product?.id, PurchaseStore.productID)
        let outcome = try await store.purchase()
        XCTAssertEqual(outcome, .purchased)
        XCTAssertTrue(store.isUnlocked)
        XCTAssertTrue(PaidFeatures.isUnlocked)
    }

    /// Bought before (on another device, or before reinstalling): found at launch without buying again
    func testEarlierPurchaseIsFoundAtLaunch() async throws {
        _ = try await session.buyProduct(identifier: PurchaseStore.productID)
        let store = PurchaseStore()
        await store.refresh()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertTrue(PaidFeatures.isUnlocked)
    }

    func testRefundLocksAgain() async throws {
        let transaction = try await session.buyProduct(identifier: PurchaseStore.productID)
        let store = PurchaseStore()
        await store.refresh()
        XCTAssertTrue(PaidFeatures.isUnlocked)

        try session.refundTransaction(identifier: UInt(transaction.id))
        // The refund reaches StoreKit a moment later
        for _ in 0..<50 where PaidFeatures.isUnlocked {
            try await Task.sleep(for: .milliseconds(100))
            await store.refresh()
        }
        XCTAssertFalse(store.isUnlocked)
        XCTAssertFalse(PaidFeatures.isUnlocked)
    }

    /// Kanaria Dev has nothing to buy
    func testAlwaysUnlocked() async {
        let store = PurchaseStore(alwaysUnlocked: true)
        await store.refresh()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertTrue(PaidFeatures.isUnlocked)
    }

    /// A settings file made by someone who bought must not unlock for the one who imports it
    func testExportedSettingsDoNotCarryThePurchase() throws {
        PaidFeatures.isUnlocked = true
        let data = try KeyboardBackup.current().fileData()
        PaidFeatures.isUnlocked = false
        try KeyboardBackup.decode(data).apply()
        XCTAssertFalse(PaidFeatures.isUnlocked)
    }
}
