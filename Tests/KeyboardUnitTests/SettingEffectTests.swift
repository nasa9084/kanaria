import Conversion
import SwiftUI
import UIKit
import XCTest
@testable import KeyboardTestHost

/// Every setting does something: with another value, the keyboard looks different or its keys do something else.
///
/// The keyboard is made with the standard settings, the setting is changed, and the keyboard reads the settings again as it
/// does each time it appears. A setting that is saved but never used, or that the keyboard forgets to read again, fails here.
/// A new setting needs an entry in `checks`
final class SettingEffectTests: HostedKeyboardTestCase {
    /// What was seen of the keyboard with one value of a setting
    private enum Outcome {
        case text(String)
        case picture(Picture)

        func differs(from other: Outcome) -> Bool {
            switch (self, other) {
            case (.text(let first), .text(let second)): first != second
            case (.picture(let first), .picture(let second)): first.differs(from: second)
            default: true
            }
        }
    }

    private struct Check {
        /// The settings it needs besides its own
        var given: [String: SettingValue] = [:]
        var layout = KeyboardState.Layout.flick
        /// The values to try, each different from the standard one and from the others. nil: those from the declaration
        var samples: [SettingValue]?
        /// Whether this build has what it takes (the models and the data of the engines are fetched, not in the repository)
        var isPossible = true
        let look: @MainActor (SettingEffectTests) async throws -> Outcome
    }

    // MARK: - The settings

    /// The width the inner and the outer screen of the iPhone Duo give the keyboard
    private static let wide: CGFloat = 790, outer: CGFloat = 466

    private static let checks: [String: Check] = [
        // While composing, the confirm key has the color
        "accentColor": Check { test in
            test.type("か")
            return try await test.picture()
        },
        "keyStyle": Check { try await $0.picture() },
        "keyFont": Check { try await $0.picture() },
        "keyFontOnCandidates": Check(given: ["keyFont": .string("dela")]) { test in
            test.engine.words = ["漢字", "感じ"]
            test.type("かんじ")
            return try await test.picture()
        },
        "themeID": Check { try await $0.picture() },
        "customThemes": Check(samples: SettingSamples.all["customThemes"]) { test in
            KeyboardSettings.themeID = "test"
            test.state.reloadSettings()
            return try await test.picture()
        },
        "keyHeightPercent": Check { try await $0.keyFrames() },

        // The candidates beside the keys leave the keys where they are at that edge: only the picture tells
        "wideAlignment": Check { test in
            test.type("か")
            return try await test.picture(width: wide)
        },
        "wideWidth": Check { try await $0.keyFrames(width: wide) },
        "sideGap": Check(given: ["wideAlignment": .string("both")]) { try await $0.keyFrames(width: wide) },
        // The settings of QWERTY follow the flick keyboard's until chosen
        "qwertyWideAlignment": Check(layout: .qwerty, samples: strings("leading", "trailing", "stretch", "both", "candidatesRight", "candidatesLeft")) { test in
            test.type("か")
            return try await test.picture(width: wide)
        },
        "qwertyWideWidth": Check(layout: .qwerty) { try await $0.keyFrames(width: wide) },
        "qwertySideGap": Check(given: ["wideAlignment": .string("both")], layout: .qwerty) { try await $0.keyFrames(width: wide) },

        "candidatesMatchKeyWidth": Check(given: ["wideAlignment": .string("candidatesRight")]) { try await $0.keyFrames(width: wide) },

        "outerAlignment": Check { try await $0.keyFrames(width: outer) },
        "outerWidth": Check(given: ["outerAlignment": .string("leading")]) { try await $0.keyFrames(width: outer) },
        "qwertyOuterAlignment": Check(layout: .qwerty, samples: strings("leading", "center", "trailing")) {
            try await $0.keyFrames(width: outer)
        },
        "qwertyOuterWidth": Check(given: ["outerAlignment": .string("leading")], layout: .qwerty) {
            try await $0.keyFrames(width: outer)
        },

        "layouts": Check { test in
            var seen: [String] = []
            for layout in [KeyboardState.Layout.flick, .qwerty] {
                test.open(layout: layout)
                test.state.reloadSettings()
                seen.append(test.state.layout.rawValue)
                test.state.advanceToNextInputModeOverride = { seen.append("next") }
                test.state.toggleLayout()
                seen.append(test.state.layout.rawValue)
            }
            return .text(seen.joined(separator: " "))
        },
        "qwertyNumberRow": Check(layout: .qwerty) { try await $0.keyFrames() },
        "qwertyNumberRowWideOnly": Check(given: ["qwertyNumberRow": .bool(true)], layout: .qwerty) { try await $0.keyFrames() },
        "qwertyFlickDigits": Check(layout: .qwerty) { try await $0.flick("key-q", dy: 30) },
        "qwertyFlickUppercase": Check(layout: .qwerty) { try await $0.flick("key-a", dy: -30) },
        "symbolLayout": Check(layout: .qwerty, samples: SettingSamples.all["symbolLayout"]) { test in
            test.state.switchTab()
            return try await test.keyFrames()
        },
        "flickSymbols": Check(samples: SettingSamples.all["flickSymbols"]) { try await $0.flick("flick-や", dx: -30) },
        "flickSymbolHints": Check { try await $0.picture() },
        "functionKeyLayout": Check(samples: SettingSamples.all["functionKeyLayout"]) { try await $0.keyFrames() },

        // 12pt is a flick only when sensitive, 30pt is not one only when dull
        "flickDistance": Check { test in
            try await test.show()
            try test.press("flick-あ", dx: -12)
            try test.press("flick-あ", dx: -30)
            return test.typed
        },
        "flickDistanceOverrides": Check(samples: SettingSamples.all["flickDistanceOverrides"]) { test in
            try await test.show()
            try test.press("flick-あ", dx: -30)
            test.state.commitAsIs()
            try test.press("flick-か", dx: -30)
            test.state.commitAsIs()
            let kana = test.proxy.committed
            test.proxy.reset(before: "ab cd")
            try test.press("delete", dx: -40)
            return .text(kana + "|" + test.proxy.committed)
        },
        "spaceSwipeMovesCursor": Check { try await $0.swipeSpace() },
        "cursorHandlePlace": Check { try await $0.picture() },
        "cursorRowHeight": Check(given: ["cursorHandlePlace": .string("row")]) { try await $0.keyFrames() },
        "cursorRowLook": Check(given: ["cursorHandlePlace": .string("row")]) { try await $0.picture() },
        "cursorSwipeStep": Check(given: ["spaceSwipeMovesCursor": .bool(true)]) { try await $0.swipeSpace() },
        "quickTapTime": Check { try await $0.flick("flick-あ", dx: -20) },

        "conversionEngine": Check(samples: strings(EngineDescriptor.syrinx.id.rawValue, EngineDescriptor.mozc.id.rawValue)) { test in
            var made = "azooKey"
            func recording(_ descriptor: EngineDescriptor) -> EngineFactory {
                EngineFactory(descriptor: descriptor) { _ in
                    made = descriptor.id.rawValue
                    return MockEngine()
                }
            }
            let available = EngineFactory.available
            EngineFactory.available = [recording(.syrinx), .azooKey, recording(.mozc)]
            defer { EngineFactory.available = available }
            test.type("か")
            test.state.commitAsIs()
            // The recorded one must not stay as the real one's stand-in
            test.state.releaseMemory(reason: "テスト", includingConverter: true)
            return .text(made)
        },
        "zenzaiEnabled": Check(isPossible: hasZenzai) { $0.zenzaiModel() },
        "zenzaiModel": Check(given: ["zenzaiEnabled": .bool(true)], isPossible: hasZenzai) { $0.zenzaiModel() },
        "mozcToggleTable": Check(given: ["conversionEngine": .string(EngineDescriptor.mozc.id.rawValue)], isPossible: MozcEngine.dataURL != nil) { test in
            test.type("、、")
            return .text("\(test.state.candidates.contains { $0.text == "。" })")
        },
        "learningMode": Check { $0.learning() },
        "pausedLearningMode": Check(given: ["functionKeyLayout": SettingSamples.withLearningKey]) { test in
            test.state.toggleLearningPause()
            defer { test.state.toggleLearningPause() }
            return test.learning()
        },
        "halfWidthKatakana": Check { test in
            test.type("かんじ")
            return .text(test.state.candidates.map(\.text).joined(separator: " "))
        },
        // The switch itself needs the keyboard extension (KeyboardViewController)
        "leavesOneTimeCodeFields": Check { _ in
            var decision = OneTimeCodeSwitch()
            return .text("\(decision.shouldSwitch(contentType: "one-time-code", isOn: KeyboardSettings.leavesOneTimeCodeFields))")
        },
        "restoresSearchText": Check { test in
            test.proxy.keyboardType = .webSearch
            test.type("か")
            test.proxy.clearByHostApp()
            test.state.handleExternalTextChange()
            return .text("\(test.state.isComposing)")
        },
    ]

    private static func strings(_ texts: String...) -> [SettingValue] { texts.map { .string($0) } }

    private static let hasZenzai = ZenzaiModel.allCases.allSatisfy { $0.url != nil }

    // MARK: - The tests

    func testEverySettingIsChecked() {
        let settings = Set(KeyboardSettings.all.map(\.key)), checked = Set(Self.checks.keys)
        XCTAssertEqual(settings.subtracting(checked), [], "効き目を確かめていない設定がある（checksに足す）")
        XCTAssertEqual(checked.subtracting(settings), [], "もうない設定を確かめようとしている")
    }

    func testEverySettingHasAnEffect() async throws {
        var impossible: [String] = []
        for setting in KeyboardSettings.all {
            guard let check = Self.checks[setting.key] else { continue }
            guard check.isPossible else {
                impossible.append(setting.key)
                continue
            }
            let start = Date()
            let standard = try await result(of: check, setting, value: nil)
            // Otherwise a difference would mean nothing
            let again = try await result(of: check, setting, value: nil)
            XCTAssertFalse(again.differs(from: standard), "\(setting.key): 同じ設定なのに結果が変わる（\(standard)、\(again)）")

            let samples = check.samples ?? setting.fileSamples
            XCTAssertFalse(samples.isEmpty, "\(setting.key): 試す値がない")
            var seen: [(name: String, outcome: Outcome)] = [("標準", standard)]
            for sample in samples {
                XCTAssertNotNil(setting.sanitized(sample), "\(setting.key): 使えない値を試している（\(sample)）")
                let outcome = try await result(of: check, setting, value: sample)
                for (name, other) in seen where !outcome.differs(from: other) {
                    XCTFail("\(setting.key): \(sample)にしても\(name)と変わらない（\(outcome)）")
                }
                seen.append(("\(sample)", outcome))
            }
            print("\(setting.key): \(samples.count)通り、\(Int(Date().timeIntervalSince(start) * 1000))ms")
        }
        if !impossible.isEmpty {
            throw XCTSkip("このビルドにデータがないので確かめていない: \(impossible.joined(separator: "、"))")
        }
    }

    /// The keyboard open with the standard settings, then the setting changed in the app and the keyboard opened again.
    /// value: nil for the standard one
    private func result(of check: Check, _ setting: any AnyKeyboardSetting, value: SettingValue?) async throws -> Outcome {
        let settings = KeyboardSettings.all
        settings.forEach { $0.reset() }
        if setting.key != "conversionEngine" {
            KeyboardSettings.conversionEngine = mock.id
        }
        for (key, value) in check.given {
            let other = try XCTUnwrap(settings.first { $0.key == key }, key)
            other.apply(value)
            XCTAssertEqual(other.fileValue, value, "\(setting.key)に要る\(key)を設定できない")
        }
        open(layout: check.layout)
        state.reloadSettings()
        if let value { setting.apply(value) }
        state.reloadSettings()
        defer { close() }
        return try await check.look(self)
    }

    // MARK: - What to look at

    /// Which keys there are, and where
    private func keyFrames(width: CGFloat = 390) async throws -> Outcome {
        try await show(width: width)
        return .text("\(state.keyboardHeight)\n" + describeKeys())
    }

    private func picture(width: CGFloat = 390) async throws -> Outcome {
        try await show(width: width)
        return .picture(Picture(of: try image(scale: 1)))
    }

    /// Everything entered so far
    private var typed: Outcome { .text(proxy.committed + "|" + proxy.marked) }

    private func flick(_ identifier: String, dx: CGFloat = 0, dy: CGFloat = 0) async throws -> Outcome {
        try await show()
        try press(identifier, dx: dx, dy: dy)
        return typed
    }

    /// Where the cursor goes
    private func swipeSpace() async throws -> Outcome {
        try await show()
        proxy.reset(before: "abcdefghijklmnopqrstuvwxyz")
        try press("space", dx: -60)
        return .text(proxy.before + "|" + proxy.after)
    }

    // MARK: - The conversion

    /// What the engine is told about learning
    private func learning() -> Outcome {
        type("か")
        state.tapCandidate(0)
        return .text("使う: \(engine.requests.last?.usesLearning ?? false)、覚える: \(engine.commits.last?.learns ?? false)")
    }

    private func zenzaiModel() -> Outcome {
        type("か")
        return .text(engine.requests.last?.zenzaiModel?.lastPathComponent ?? "なし")
    }
}

/// An image, one pixel for each point
private struct Picture: CustomStringConvertible {
    private let width: Int
    private let height: Int
    /// Red, green, blue and alpha of each pixel
    private let bytes: [UInt8]

    init(of image: UIImage) {
        let (width, height) = (Int(image.size.width), Int(image.size.height))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            if let image = image.cgImage {
                context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        (self.width, self.height, self.bytes) = (width, height, bytes)
    }

    /// Whether more than a few pixels differ by more than what drawing the same thing twice may
    func differs(from other: Picture) -> Bool {
        guard (width, height) == (other.width, other.height) else { return true }
        var count = 0
        for index in bytes.indices where abs(Int(bytes[index]) - Int(other.bytes[index])) > 8 {
            count += 1
            if count > 20 { return true }
        }
        return false
    }

    /// For the message of a failure
    var description: String { "\(width)×\(height)の画像" }
}
