// swift-tools-version: 5.9
// The unit tests that need nothing of iOS, run on Linux: `swift test --package-path Tests/Linux`.
// The folders are links to the real ones, and the modules have the names of the iOS test hosts, so the same test files
// run here and on the simulator (docs/testing.md)
import PackageDescription

/// Everything in Shared but what draws with SwiftUI or encrypts with CryptoKit
let sharedExcludes = ["Shared/Keyboard/KeyboardSettings+SwiftUI.swift", "Shared/Keyboard/MozcKeyFile.swift"]

let package = Package(
    name: "LinuxTests",
    dependencies: [.package(path: "../../Packages/Conversion"), .package(path: "../../Packages/Romaji")],
    targets: [
        .target(
            name: "AppTestHost",
            dependencies: ["Conversion"],
            exclude: sharedExcludes,
            sources: [
                "Shims.swift",
                "Shared",
                "Dev/App/DataCopy.swift",
                "Dev/Shared",
                "Capsulets/About/Changelog.swift",
                "Capsulets/About/OpenSourceLicenses.swift",
                "Capsulets/About/WhatsNew.swift",
                "Capsulets/Common/AppName.swift",
                "Capsulets/Common/BackupFile.swift",
                "Capsulets/Common/DeviceModel.swift",
                "Capsulets/Keyboard/KeyboardBackup.swift",
                "Capsulets/Keyboard/KeyboardInstallation.swift",
            ]
        ),
        .target(
            name: "KeyboardTestHost",
            dependencies: ["Conversion", "Romaji"],
            exclude: sharedExcludes,
            sources: [
                "Shims.swift",
                "Shared",
                "Dev/Keyboard/RomajiLetterInput.swift",
                "Dev/Shared/RomajiSetting.swift",
                "Dev/Keyboard/ConversionTimes.swift",
                "Keyboard/ArrowOrder.swift",
                "Keyboard/CandidateTouch.swift",
                "Keyboard/ExternalTextChange.swift",
                "Keyboard/FlickDirection.swift",
                "Keyboard/FullWidthMark.swift",
                "Keyboard/HalfWidthKatakana.swift",
                "Keyboard/KeyTouchLink.swift",
                "Keyboard/LetterInput.swift",
                "Keyboard/OneTimeCodeSwitch.swift",
                "Keyboard/RecentCommit.swift",
            ]
        ),
        // A test file added to either folder runs here too, unless it is listed as needing iOS (UIKit, StoreKit) or an engine
        .testTarget(name: "AppUnitTests", dependencies: ["AppTestHost"], exclude: [
            "ConversionReportTests.swift", "PurchaseTests.swift", "SyrinxLookupTests.swift", "ZenzBenchmarkTests.swift",
        ]),
        .testTarget(name: "KeyboardUnitTests", dependencies: ["KeyboardTestHost"], exclude: [
            "CandidateStripPixelTests.swift",
            "CompletionInProgressTests.swift",
            "ConversionEngineTests.swift",
            "ConversionExampleTests.swift",
            "ConversionExamples.swift",
            "ConversionTests.swift",
            "DeleteAndClipboardTests.swift",
            "EmojiAliasInputTests.swift",
            "EngineRegistrationTests.swift",
            "FieldKindTests.swift",
            "HalfWidthKatakanaConversionTests.swift",
            "HostedKeyboardTestCase.swift",
            "InputRecorderTests.swift",
            "KeyTouchAdoptionTests.swift",
            "KeyboardLifecycleTests.swift",
            "KeyboardStateTests.swift",
            "LayoutAndCompletionTests.swift",
            "LearningTransferTests.swift",
            "MissingGlyphsTests.swift",
            "MozcEngineTests.swift",
            "NextKeyboardTests.swift",
            "RomajiKeyboardTests.swift",
            "SettingCombinationTests.swift",
            "SettingEffectTests.swift",
            "SuppressedWordsTests.swift",
            "SyntaxKeyTests.swift",
            "SyrinxEngineTests.swift",
            "UserDictionaryConversionTests.swift",
        ]),
    ]
)
