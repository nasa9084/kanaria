import UIKit
import XCTest
@testable import KeyboardTestHost

/// Creating and tearing down the keyboard view controller must not leave KeyboardState objects behind (issue #12)
@MainActor
final class KeyboardLifecycleTests: XCTestCase {
    /// One keyboard that is shown and never hidden for the whole test process.
    /// When a keyboard is hidden and the process memory is above ~90 MB, KeyboardViewController schedules exit(0)
    /// unless another keyboard is still visible. The test host easily passes that size once the conversion engine is
    /// loaded, so this keeps the test process alive. It is created once, before any baseline is taken
    private static let keepAlive: KeyboardViewController = {
        let controller = KeyboardViewController()
        controller.loadViewIfNeeded()
        controller.viewWillAppear(false)
        return controller
    }()

    override func setUp() async throws {
        // Otherwise the keyboard decides on one here, and later tests would run with it (DefaultEngine)
        KeyboardSettings.conversionEngine = .azooKey
        _ = Self.keepAlive
    }

    /// Runs the same lifecycle iOS drives: load, show, hide, release
    private func showAndDiscardKeyboard() {
        autoreleasepool {
            let controller = KeyboardViewController()
            controller.loadViewIfNeeded()
            controller.viewWillAppear(false)
            controller.viewDidAppear(false)
            // The SwiftUI content is built in viewWillAppear; lay it out so the view tree really exists
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            controller.viewWillDisappear(false)
            controller.viewDidDisappear(false)
        }
    }

    /// Lets deferred releases (SwiftUI, autorelease pools, queued main-thread blocks) run
    private func drainMainQueue() async {
        for _ in 0..<5 {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    func testRepeatedShowAndDiscardDoesNotLeakKeyboardState() async {
        let baseline = KeyboardState.liveCount
        let cycles = 10
        for _ in 0..<cycles {
            showAndDiscardKeyboard()
        }
        await drainMainQueue()
        let remaining = KeyboardState.liveCount - baseline
        // Strictly 0 is expected; allow a little slack for a release that is still in flight.
        // A real leak grows with the number of cycles (10 here).
        XCTAssertLessThanOrEqual(remaining, 2, "KeyboardState objects left after \(cycles) cycles: \(remaining)")
    }

    func testKeyboardStateIsReleasedWhenControllerIsDiscarded() async {
        let baseline = KeyboardState.liveCount
        showAndDiscardKeyboard()
        await drainMainQueue()
        XCTAssertEqual(KeyboardState.liveCount, baseline)
    }

    func testControllerCreatedButNeverShownDoesNotLeak() async {
        let baseline = KeyboardState.liveCount
        for _ in 0..<10 {
            autoreleasepool {
                let controller = KeyboardViewController()
                controller.loadViewIfNeeded()
            }
        }
        await drainMainQueue()
        XCTAssertLessThanOrEqual(KeyboardState.liveCount - baseline, 2)
    }

    /// iOS loads keyboard controllers it never shows, and keeps some of them alive for the life of the process
    /// (on a device the log showed 「状態を作成 → 読み込み」 with no 「表示」 and no 「状態を破棄」, and 生きている数 grew to 22).
    /// testControllerCreatedButNeverShownDoesNotLeak releases its controllers, so it cannot see this: here they stay alive
    func testLoadedButNeverShownControllersHoldNoKeyboardState() {
        let baseline = KeyboardState.liveCount
        var keptByIOS: [KeyboardViewController] = []
        for _ in 0..<5 {
            let controller = KeyboardViewController()
            controller.loadViewIfNeeded()
            keptByIOS.append(controller)
        }
        XCTAssertEqual(KeyboardState.liveCount, baseline, "a controller that was never shown must not hold a KeyboardState")
        keptByIOS.removeAll()
    }

    /// The displayed count is worked out from the live controllers, so a shown controller that iOS releases
    /// without viewWillDisappear / viewDidDisappear cannot leave it stuck above zero
    func testVisibleCountDropsWhenAShownControllerIsReleasedWithoutDisappearing() async {
        let baseline = KeyboardViewController.visibleCount
        let stateBaseline = KeyboardState.liveCount
        autoreleasepool {
            let controller = KeyboardViewController()
            controller.loadViewIfNeeded()
            controller.viewWillAppear(false)
            XCTAssertEqual(KeyboardViewController.visibleCount, baseline + 1)
        }
        await drainMainQueue()
        XCTAssertEqual(KeyboardViewController.visibleCount, baseline)
        XCTAssertEqual(KeyboardState.liveCount, stateBaseline)
    }

    /// A controller iOS keeps after hiding it is not counted as displayed (and so does not block the memory restart forever)
    func testHiddenControllerKeptAliveIsNotCountedAsVisible() {
        let baseline = KeyboardViewController.visibleCount
        let controller = KeyboardViewController()
        controller.loadViewIfNeeded()
        controller.viewWillAppear(false)
        XCTAssertEqual(KeyboardViewController.visibleCount, baseline + 1)
        controller.viewWillDisappear(false)
        controller.viewDidDisappear(false)
        XCTAssertEqual(KeyboardViewController.visibleCount, baseline)
        // Shown again: the same controller counts once, not twice
        controller.viewWillAppear(false)
        controller.viewWillAppear(false)
        XCTAssertEqual(KeyboardViewController.visibleCount, baseline + 1)
        controller.viewWillDisappear(false)
        controller.viewDidDisappear(false)
        XCTAssertEqual(KeyboardViewController.visibleCount, baseline)
    }

    /// What Kanaria Dev's check sees (KeyboardSelfCheck): a keyboard on screen is fine, and one whose contents are gone is not
    func testTheSnapshotTellsAnEmptyKeyboard() async throws {
        let baseline = KeyboardViewController.liveControllerCount
        try await checkTheSnapshotOfAnEmptyKeyboard()
        // The window lets go of the keyboard a little later: not during the next test, which counts the keyboards
        for _ in 0..<50 where KeyboardViewController.liveControllerCount > baseline {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertLessThanOrEqual(KeyboardViewController.liveControllerCount, baseline)
    }

    private func checkTheSnapshotOfAnEmptyKeyboard() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let controller = KeyboardViewController()
        // As iOS does, a container the keyboard's own height decides about
        let container = UIViewController()
        window.rootViewController = container
        window.isHidden = false
        container.addChild(controller)
        container.view.addSubview(controller.view)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: container.view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: container.view.trailingAnchor),
            controller.view.bottomAnchor.constraint(equalTo: container.view.bottomAnchor),
        ])
        controller.didMove(toParent: container)
        await drainMainQueue()
        window.layoutIfNeeded()
        await drainMainQueue()
        let snapshot = try XCTUnwrap(controller.snapshot)
        XCTAssertEqual(KeyboardSelfCheck.problems(snapshot), [], "\(snapshot)")

        let host = try XCTUnwrap(controller.children.first)
        host.view.removeFromSuperview()
        XCTAssertEqual(KeyboardSelfCheck.problems(try XCTUnwrap(controller.snapshot)), [.empty])
        window.isHidden = true
        window.rootViewController = nil
    }
}
