import Conversion
import UIKit
import XCTest
@testable import KeyboardTestHost

/// The keyboard works with settings combined: the keys do not overlap or stick out, are big enough to press, the ones it
/// cannot be used without are there, and each key enters what it shows.
///
/// On every run, combinations in which every two values of the settings appear together (SettingCombinations). At night, also
/// random ones: RANDOM_COMBINATIONS is how many, and RANDOM_SEED (for xcodebuild, TEST_RUNNER_RANDOM_SEED) repeats those of an earlier run (the seed is in the log).
/// A new setting takes part by itself
final class SettingCombinationTests: HostedKeyboardTestCase {
    /// They change what is offered while converting, or what a field does, not the keys
    private static let ignored: Set<String> = [
        "conversionEngine", "zenzaiEnabled", "zenzaiModel", "mozcToggleTable", "learningMode", "pausedLearningMode",
        "halfWidthKatakana", "leavesOneTimeCodeFields", "restoresSearchText", "customThemes",
    ]

    private struct Screen {
        let name: String
        let width: CGFloat
        var isShort = false
    }

    private static let screens = [
        Screen(name: "ふつうの画面", width: 390), Screen(name: "狭い画面", width: 375), Screen(name: "外側の画面", width: 466),
        Screen(name: "広い画面", width: 790), Screen(name: "横向き", width: 844, isShort: true),
    ]

    /// Smaller than this, a key is hard to press. The narrowest now are the arrows of QWERTY on a keyboard narrowed to 340pt
    private static let minimumSize = CGSize(width: 22, height: 34)

    private struct Combination {
        var settings: [(setting: any AnyKeyboardSetting, value: SettingValue)] = []
        var layout = KeyboardState.Layout.flick
        var screen: Screen
        var syntax: String?

        var description: String {
            let values = settings.map { "\($0.setting.key)=\($0.value)" }
            return ([screen.name, layout.rawValue, syntax ?? "記法キーなし"] + values).joined(separator: "、")
        }
    }

    private struct Factor {
        let count: Int
        let choose: (Int, inout Combination) -> Void
    }

    /// The first choice of a setting is its standard value. Settings with many values are tried with a few of them
    private func factors() -> [Factor] {
        var factors = KeyboardSettings.all.filter { !Self.ignored.contains($0.key) }.map { setting in
            let samples = Array((SettingSamples.all[setting.key] ?? setting.fileSamples).prefix(4))
            XCTAssertFalse(samples.isEmpty, "\(setting.key): 試す値がない（SettingSamplesに足す）")
            return Factor(count: samples.count + 1) { index, combination in
                if index > 0 { combination.settings.append((setting, samples[index - 1])) }
            }
        }
        factors.append(Factor(count: 2) { $1.layout = $0 == 0 ? .flick : .qwerty })
        factors.append(Factor(count: Self.screens.count) { $1.screen = Self.screens[$0] })
        factors.append(Factor(count: 2) { $1.syntax = $0 == 0 ? nil : "markdown" })
        return factors
    }

    func testEveryTwoSettingsTogether() async throws {
        let factors = factors()
        var combinations = SettingCombinations(counts: factors.map(\.count), seed: 1)
        try await check(combinations.pairwise(), factors)
    }

    func testRandomCombinations() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let count = environment["RANDOM_COMBINATIONS"].flatMap(Int.init), count > 0 else {
            throw XCTSkip("夜間だけ動かす（RANDOM_COMBINATIONS）")
        }
        let seed = environment["RANDOM_SEED"].flatMap(UInt64.init) ?? UInt64.random(in: 0...UInt64(UInt32.max))
        print("RANDOM_SEED=\(seed)")
        let factors = factors()
        var combinations = SettingCombinations(counts: factors.map(\.count), seed: seed)
        try await check((0..<count).map { _ in combinations.randomRow() }, factors)
    }

    // MARK: - The checks

    private func check(_ rows: [[Int]], _ factors: [Factor]) async throws {
        let start = Date()
        var pressed = 0
        for (index, row) in rows.enumerated() {
            var combination = Combination(screen: Self.screens[0])
            for (factor, choice) in zip(factors, row) { factor.choose(choice, &combination) }
            pressed += try await check(combination, turn: index)
        }
        print("設定の組み合わせ: \(rows.count)通り、キーを\(pressed)回、\(Int(Date().timeIntervalSince(start)))秒")
    }

    /// Returns how many times a key was pressed. turn: which direction to flick, so that all of them have theirs
    private func check(_ combination: Combination, turn: Int) async throws -> Int {
        KeyboardSettings.all.forEach { $0.reset() }
        KeyboardSettings.conversionEngine = mock.id
        for (setting, value) in combination.settings { setting.apply(value) }
        open(layout: combination.layout)
        state.reloadSettings()
        state.prepareSyntax(for: combination.syntax)
        try await show(width: combination.screen.width, isShort: combination.screen.isShort)
        defer { close() }

        var pressed = 0
        for page in 0..<3 {
            if page > 0 {
                let previous = describeKeys()
                // Flick: kana, English, numbers. QWERTY: letters, numbers, symbols
                if state.layout == .qwerty, page == 2 { state.toggleSymbolPage() } else { state.switchTab() }
                try await settle(after: previous)
            }
            var problems = placementProblems() + missingKeyProblems()
            let (count, inputProblems) = pressEveryKey(turn: turn)
            pressed += count
            problems += inputProblems
            if !problems.isEmpty {
                XCTFail("\(problems.prefix(5).joined(separator: "、"))\n\(page + 1)ページ目（\(state.layout.rawValue)、\(state.tab)）\n\(combination.description)")
            }
        }
        return pressed
    }

    private func name(_ key: KeyTouchView) -> String { key.accessibilityIdentifier ?? key.accessibilityLabel ?? "名前のないキー" }

    private func placementProblems() -> [String] {
        guard let window else { return ["画面がない"] }
        let keys = keys().map { (name: name($0), frame: $0.convert($0.bounds, to: nil)) }
        let screen = window.bounds.insetBy(dx: -0.5, dy: -0.5)
        var problems: [String] = []
        for (index, key) in keys.enumerated() {
            if !screen.contains(key.frame) { problems.append("\(key.name)が画面からはみ出す（\(key.frame)）") }
            if key.frame.width < Self.minimumSize.width || key.frame.height < Self.minimumSize.height {
                problems.append("\(key.name)が小さい（\(key.frame.size)）")
            }
            for other in keys[(index + 1)...] where key.frame.insetBy(dx: 0.5, dy: 0.5).intersects(other.frame.insetBy(dx: 0.5, dy: 0.5)) {
                problems.append("\(key.name)と\(other.name)が重なる")
            }
        }
        return problems
    }

    /// The keys there is no doing without, and what they do
    private func missingKeyProblems() -> [String] {
        var problems: [String] = []
        for (names, before, expected) in [
            (["delete"], "ab", "a"), (["return", "改行"], "ab", "ab\n"), (["空白", "space"], "ab", "ab "),
        ] {
            guard let key = keys().first(where: { names.contains(name($0)) }) else {
                problems.append("\(names[0])のキーがない")
                continue
            }
            state.commitAsIs()
            proxy.reset(before: before)
            press(key)
            if proxy.before != expected { problems.append("\(names[0])のキーで「\(before)」が「\(proxy.before)」になる") }
        }
        if !keys().contains(where: { name($0) == "globe" }) { problems.append("地球儀のキーがない") }
        return problems
    }

    /// Tap every character key, and flick it in one direction: it must enter what it showed while pressed
    private func pressEveryKey(turn: Int) -> (count: Int, problems: [String]) {
        // Beyond the longest flick distance (40pt, and 8pt more for a quick tap)
        let flicks: [(CGFloat, CGFloat)] = [(-60, 0), (0, -60), (60, 0), (0, 60)]
        var problems: [String] = []
        var count = 0
        for (index, key) in keys().enumerated() {
            let name = name(key)
            // It changes the character before it instead of entering one
            guard name.hasPrefix("flick-") || name.hasPrefix("key-"), name != "flick-\(KanaTable.modifier[0])" else { continue }
            for (dx, dy) in [(0, 0), flicks[(index + turn) % flicks.count]] {
                state.commitAsIs()
                proxy.reset()
                let shown = press(key, dx: dx, dy: dy)
                let entered = proxy.before + proxy.marked
                count += 1
                if entered.isEmpty || entered != shown {
                    problems.append("\(name)を(\(Int(dx)), \(Int(dy)))動かすと、「\(shown ?? "")」と出て「\(entered)」が入る")
                }
                if dx == 0, dy == 0, !name.hasSuffix("-\(entered)") {
                    problems.append("\(name)のタップで「\(entered)」が入る")
                }
            }
        }
        state.commitAsIs()
        proxy.reset()
        return (count, problems)
    }
}
