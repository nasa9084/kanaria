import Conversion
import XCTest
@testable import AppTestHost

/// What has to hold for every setting (KeyboardSettings.all). A new setting is checked as soon as it is declared
final class KeyboardSettingTests: XCTestCase {
    /// Changed values of the settings whose declaration does not tell what they can be
    private var samples: [String: SettingValue?] {
        var functionKeys = FunctionKeyLayout()
        functionKeys.swap(.switchTab, .globe, on: .qwerty)
        return [
            "symbolLayout": SettingValue(encoding: ["0-0-0": ["+", "", "", "", ""]]),
            "flickSymbols": SettingValue(encoding: ["kana/や/1": "("]),
            "functionKeyLayout": SettingValue(encoding: functionKeys.changes),
            "flickDistanceOverrides": SettingValue(encoding: ["kana/あ": 32.0, "delete": 64]),
            "customThemes": SettingValue(encoding: [KeyboardTheme(id: "mine", name: "自分の", light: KeyboardTheme.presets[0].light)]),
        ]
    }

    /// Any string can be stored for these: what it means is looked up when it is used
    private let keysStoredAsTheyAre = ["accentColor", "themeID", "conversionEngine"]

    override func setUp() { KeyboardSettings.all.forEach { $0.reset() } }
    override func tearDown() { KeyboardSettings.all.forEach { $0.reset() } }

    private func samples(of setting: any AnyKeyboardSetting) -> [SettingValue] {
        setting.fileSamples + [samples[setting.key] ?? nil].compactMap { $0 }
    }

    func testKeysAreUnique() {
        let keys = KeyboardSettings.all.map(\.key)
        XCTAssertEqual(keys.count, Set(keys).count, "\(keys)")
    }

    /// Exported on one device and imported on another, each value of each setting comes out the same
    func testEverySettingIsCarriedOver() throws {
        for setting in KeyboardSettings.all {
            let standard = setting.fileValue
            let samples = samples(of: setting)
            XCTAssertFalse(samples.isEmpty, "\(setting.key): 試す値をsamplesに足す")
            for sample in samples {
                setting.apply(sample)
                XCTAssertEqual(setting.fileValue, sample, "\(setting.key): 保存した値を読み戻せない")
                let file = try KeyboardBackup.current().fileData()
                setting.reset()
                XCTAssertEqual(setting.fileValue, standard, "\(setting.key): 標準に戻らない")
                try KeyboardBackup.decode(file).apply()
                XCTAssertEqual(setting.fileValue, sample, "\(setting.key): 引き継がれない")
                setting.reset()
            }
        }
    }

    func testAllSettingsAreCarriedOverTogether() throws {
        for setting in KeyboardSettings.all {
            if let sample = samples(of: setting).last { setting.apply(sample) }
        }
        let changed = KeyboardBackup.Settings.current()
        XCTAssertEqual(Set(changed.values.keys), Set(KeyboardSettings.all.map(\.key)))
        let file = try KeyboardBackup.current().fileData()
        KeyboardSettings.all.forEach { $0.reset() }
        XCTAssertNotEqual(KeyboardBackup.Settings.current(), changed)
        try KeyboardBackup.decode(file).apply()
        XCTAssertEqual(KeyboardBackup.Settings.current(), changed)
    }

    /// A value that cannot be used is left out of a file being read, without stopping the rest
    func testUnusableValuesInAFileAreIgnored() throws {
        let unusable: [SettingValue] = [
            .null, .number(-1_000_000), .number(1_000_000), .string("存在しない"), .array([.string("存在しない")]), .object(["存在しない": .bool(true)]),
        ]
        for setting in KeyboardSettings.all {
            let sample = try XCTUnwrap(samples(of: setting).last)
            setting.apply(sample)
            for value in unusable {
                var backup = KeyboardBackup.current()
                backup.settings = .init(values: [setting.key: value])
                try KeyboardBackup.decode(backup.fileData()).apply()
                XCTAssertEqual(setting.fileValue, sample, "\(setting.key): \(value) で変わった")
            }
            setting.reset()
        }
    }

    /// What is stored may come from another version of the app
    func testUnusableStoredValuesReadAsStandard() {
        for setting in KeyboardSettings.all where !keysStoredAsTheyAre.contains(setting.key) {
            let standard = setting.fileValue
            for value in ["存在しない", 1_000_000.0, Data("{".utf8)] as [Any] {
                AppGroup.defaults.set(value, forKey: "keyboard.\(setting.key)")
                XCTAssertEqual(setting.fileValue, standard, "\(setting.key): \(value)")
            }
            setting.reset()
        }
    }

    func testUnknownSettingsInAFileAreIgnored() throws {
        var backup = KeyboardBackup.current()
        backup.settings = .init(values: ["fromNewerVersion": .bool(true), "zenzaiEnabled": .bool(true)])
        let read = try KeyboardBackup.decode(backup.fileData())
        XCTAssertEqual(read.settings.values, ["zenzaiEnabled": .bool(true)])
    }

    /// An engine chosen by no one (DefaultEngine decides) is not in the file, and an engine this app does not have is not taken
    func testConversionEngineIsCarriedOnlyWhenChosen() throws {
        XCTAssertNil(KeyboardBackup.Settings.current().values["conversionEngine"])
        KeyboardSettings.conversionEngine = .mozc
        var backup = KeyboardBackup.current()
        XCTAssertEqual(backup.settings.values["conversionEngine"], .string("mozc"))
        backup.settings.values["conversionEngine"] = .string("fromNewerVersion")
        KeyboardSettings.conversionEngine = .syrinx
        try KeyboardBackup.decode(backup.fileData()).apply()
        XCTAssertEqual(KeyboardSettings.conversionEngine, .syrinx)
    }
}
