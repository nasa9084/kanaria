import Conversion
import SwiftUI
import UIKit
import XCTest
@testable import KeyboardTestHost

/// The base for tests that put the real keyboard screen on a window and press its keys, without a UI test's finger
class HostedKeyboardTestCase: KeyboardStateTestCase {
    private(set) var window: UIWindow?
    /// The conversion engine, unless the test chooses another one
    let mock = EngineDescriptor(id: EngineID(rawValue: "mock"), name: "Mock")
    private(set) var engine: MockEngine!
    private var unlocked: Set<PaidFeature> = []

    override func setUp() async throws {
        try await super.setUp()
        executionTimeAllowance = 600
        unlocked = PaidFeatures.unlocked
        PaidFeatures.unlocked = Set(PaidFeature.allCases)
        let engine = MockEngine()
        self.engine = engine
        ConversionEngines.available = [.syrinx, .azooKey, .mozc, mock]
        EngineFactory.available = [.syrinx, .azooKey, .mozc, EngineFactory(descriptor: mock) { _ in engine }]
    }

    override func tearDown() async throws {
        close()
        KeyboardSettings.all.forEach { $0.reset() }
        PaidFeatures.unlocked = unlocked
        KeyboardSettings.conversionEngine = .azooKey
        ConversionEngines.available = [.syrinx, .azooKey, .mozc]
        EngineFactory.available = [.syrinx, .azooKey, .mozc]
        state.reloadSettings()
        try await super.tearDown()
    }

    /// The cursor handle on the screen
    var cursorHandle: CursorHandleTouchView? {
        func find(_ view: UIView) -> CursorHandleTouchView? {
            (view as? CursorHandleTouchView) ?? view.subviews.lazy.compactMap(find).first
        }
        return window.flatMap(find)
    }

    func open(layout: KeyboardState.Layout) {
        close()
        UserDefaults.standard.set(layout.rawValue, forKey: "keyboard.layout")
        state = KeyboardState()
        proxy = FakeTextProxy()
        state.proxyOverride = proxy
    }

    func close() {
        state.commitAsIs()
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
    }

    /// Put the keyboard on a screen of this width, and wait until its keys are there and stay where they are
    func show(width: CGFloat = 390, isShort: Bool = false, style: UIUserInterfaceStyle = .light) async throws {
        state.setRoom(width: width, isShort: isShort)
        let host = UIHostingController(rootView: KeyboardView(state: state))
        host.safeAreaRegions = []
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = style
        window.backgroundColor = .systemBackground
        window.frame = CGRect(x: 0, y: 0, width: width, height: state.keyboardHeight)
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        try await settle()
    }

    /// Wait until the keys are there and stay where they are. previous: the keys before a change that shows others
    func settle(after previous: String? = nil) async throws {
        var last = ""
        for _ in 0..<100 {
            window?.layoutIfNeeded()
            let frames = describeKeys()
            if keys().count >= 10, frames == last, frames != previous { return }
            last = frames
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("キーの並びが落ち着かない")
    }

    /// What the window shows
    func image(scale: CGFloat) throws -> UIImage {
        let window = try XCTUnwrap(window)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    func keys(in view: UIView? = nil) -> [KeyTouchView] {
        guard let view = view ?? window else { return [] }
        return view.subviews.flatMap { subview in ((subview as? KeyTouchView).map { [$0] } ?? []) + keys(in: subview) }
    }

    func describeKeys() -> String {
        keys().map { key in
            let frame = key.convert(key.bounds, to: nil)
            let numbers = [frame.minX, frame.minY, frame.width, frame.height].map { String(Int($0.rounded())) }
            return "\(key.accessibilityIdentifier ?? "") \(numbers.joined(separator: ","))"
        }.joined(separator: "\n")
    }

    func press(_ identifier: String, dx: CGFloat = 0, dy: CGFloat = 0) throws {
        let key = try XCTUnwrap(keys().first { $0.accessibilityIdentifier == identifier }, "\(identifier)がない:\n\(describeKeys())")
        press(key, dx: dx, dy: dy)
    }

    /// Press a key and let go this far from where the press began. Returns what the key showed it would enter
    @discardableResult
    func press(_ key: KeyTouchView, dx: CGFloat = 0, dy: CGFloat = 0) -> String? {
        let origin = key.convert(CGPoint(x: key.bounds.midX, y: key.bounds.midY), to: nil)
        let end = CGPoint(x: origin.x + dx, y: origin.y + dy)
        let touch = NSObject()
        key.touchBegan(ObjectIdentifier(touch), at: origin, time: 0)
        key.touchMoved(ObjectIdentifier(touch), to: end, time: 0.016)
        let shown = state.flick.preview?.text
        key.touchEnded(ObjectIdentifier(touch), at: end, time: 0.032)
        return shown
    }
}

/// Values for the settings whose declaration cannot make any (KeyboardSetting.fileSamples)
enum SettingSamples {
    static let all: [String: [SettingValue]] = [
        "customThemes": [theme],
        "symbolLayout": [.object(["0-0-0": .array(["★", "", "", "", ""].map { .string($0) })])],
        "flickSymbols": [.object(["kana/や/1": .string("★")])],
        "functionKeyLayout": [mirrored, withLearningKey],
        "flickDistanceOverrides": [.object(["kana/あ": .number(40)]), .object(["delete": .number(64)])],
    ]

    private static let theme = SettingValue(encoding: [KeyboardTheme(
        id: "test", name: "テスト", light: .init(background: "FFD0E0", key: "304050", functionKey: "102030", accent: "FF0000")
    )])!

    private static let mirrored: SettingValue = {
        var layout = FunctionKeyLayout()
        layout.mirror(.flick)
        layout.mirror(.qwerty)
        return SettingValue(encoding: layout.changes)!
    }()

    static let withLearningKey: SettingValue = {
        var layout = FunctionKeyLayout()
        layout.replaceByLearning(.dismiss, on: .flick)
        layout.replaceByLearning(.cursorLeft, on: .qwerty)
        return SettingValue(encoding: layout.changes)!
    }()
}
