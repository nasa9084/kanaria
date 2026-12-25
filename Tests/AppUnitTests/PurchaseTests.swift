import StoreKit
import StoreKitTest
import XCTest
@testable import AppTestHost

/// The purchase, against a local App Store (Kanaria.storekit), and what the keyboard reads of it
@MainActor
final class PurchaseTests: XCTestCase {
    private static let productID = "tech.web_apps.kanaria.theme.spring"
    private var session: SKTestSession!

    override func setUp() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Kanaria", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        PaidFeatures.unlocked = []
        try await waitForLocalStore()
    }

    /// The local App Store starts answering a moment after the session is made
    private func waitForLocalStore() async throws {
        let start = Date()
        var last = "空の応答"
        while Date().timeIntervalSince(start) < 20 {
            do {
                if try await !Product.products(for: [Self.productID]).isEmpty { return }
            } catch {
                last = "\(error)"
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        XCTFail("ローカルのApp Storeが20秒たっても商品を返さない（\(last)）")
    }

    /// How long what the test session does (buying, refunding) may take to reach the app's StoreKit. Usually a moment, but
    /// more than 5 seconds on a busy runner, where the local store itself took 12 to start. The waits end once it is there
    private static let deliveryTimeout: TimeInterval = 30

    /// Reads the purchases until the result shows: the first read can still give the state before it
    private func refresh(_ store: PurchaseStore, until isDone: () -> Bool) async {
        let start = Date()
        while Date().timeIntervalSince(start) < Self.deliveryTimeout {
            await store.refresh()
            if isDone() { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    override func tearDown() async throws {
        session.clearTransactions()
        PaidFeatures.unlocked = []
    }

    func testPurchaseUnlocksForTheKeyboard() async throws {
        let store = PurchaseStore()
        await store.refresh()
        XCTAssertFalse(store.isUnlocked(.springThemes))
        XCTAssertFalse(PaidFeatures.isUnlocked(.springThemes))

        await store.loadProducts()
        XCTAssertEqual(Set(store.loaded.keys), Set(PurchaseStore.products.keys).union(PurchaseStore.tipProductIDs))
        // Bought while the store is running, and found through Transaction.updates (as with Ask to Buy or another device).
        // Not store.purchase(): on the iOS 27.2 simulator Product.purchase() never returns, even with disableDialogs
        // (the same as https://developer.apple.com/forums/thread/830493), so the button itself is checked by hand
        _ = try await session.buyProduct(identifier: Self.productID)
        let start = Date()
        while !store.isUnlocked(.springThemes), Date().timeIntervalSince(start) < Self.deliveryTimeout {
            try await Task.sleep(for: .milliseconds(100))
        }
        // Only what was bought
        XCTAssertEqual(PaidFeatures.unlocked, [.springThemes])
        XCTAssertTrue(store.isUnlocked(.springThemes))
        XCTAssertTrue(PaidFeatures.isUnlocked(.springThemes))
    }

    /// Bought before (on another device, or before reinstalling): found at launch without buying again
    func testEarlierPurchaseIsFoundAtLaunch() async throws {
        _ = try await session.buyProduct(identifier: Self.productID)
        let store = PurchaseStore()
        await refresh(store) { store.isUnlocked(.springThemes) }
        XCTAssertTrue(store.isUnlocked(.springThemes))
        XCTAssertTrue(PaidFeatures.isUnlocked(.springThemes))
    }

    func testRefundLocksAgain() async throws {
        let transaction = try await session.buyProduct(identifier: Self.productID)
        let store = PurchaseStore()
        await refresh(store) { store.isUnlocked(.springThemes) }
        XCTAssertTrue(PaidFeatures.isUnlocked(.springThemes))

        try session.refundTransaction(identifier: UInt(transaction.id))
        await refresh(store) { !store.isUnlocked(.springThemes) }
        XCTAssertFalse(store.isUnlocked(.springThemes))
        XCTAssertFalse(PaidFeatures.isUnlocked(.springThemes))
    }

    /// A tip can be sent again and again, and unlocks nothing
    func testTipUnlocksNothing() async throws {
        let store = PurchaseStore()
        await store.loadProducts()
        XCTAssertEqual(store.tips.map(\.id), PurchaseStore.tipProductIDs)
        XCTAssertEqual(store.tips.map(\.price), store.tips.map(\.price).sorted())
        XCTAssertTrue(store.tips.allSatisfy { $0.type == .consumable })

        // The next one can only be bought once the one before is finished, as the app does when it is paid
        let first = try await session.buyProduct(identifier: PurchaseStore.tipProductIDs[0])
        await first.finish()
        let second = try await session.buyProduct(identifier: PurchaseStore.tipProductIDs[0])
        await second.finish()
        XCTAssertNotEqual(first.id, second.id)
        await store.refresh()
        XCTAssertEqual(store.unlocked, [])
        XCTAssertEqual(PaidFeatures.unlocked, [])
    }

    /// Kanaria Dev has nothing to buy
    func testAlwaysUnlocked() async {
        let store = PurchaseStore(alwaysUnlocked: true)
        XCTAssertFalse(store.offersTips)
        await store.refresh()
        XCTAssertTrue(store.isUnlocked(.springThemes))
        XCTAssertTrue(PaidFeatures.isUnlocked(.springThemes))
    }

    /// A settings file made by someone who bought must not unlock for the one who imports it
    func testExportedSettingsDoNotCarryThePurchase() throws {
        PaidFeatures.unlocked = [.springThemes]
        let data = try KeyboardBackup.current().fileData()
        PaidFeatures.unlocked = []
        try KeyboardBackup.decode(data).apply()
        XCTAssertFalse(PaidFeatures.isUnlocked(.springThemes))
    }
}
