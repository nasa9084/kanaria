// swift-tools-version: 5.9
// The unit tests that need nothing of iOS, run on Linux: `swift test --package-path Tests/Linux`.
// The folders are links to the real ones, and the modules have the names of the iOS test hosts, so the same test files
// run here and on the simulator (docs/testing.md)
import PackageDescription

/// Everything in Shared but what draws with SwiftUI or encrypts with CryptoKit
let sharedExcludes = ["Shared/Keyboard/KeyboardSettings+SwiftUI.swift", "Shared/Keyboard/KeyFont+UIKit.swift", "Shared/Keyboard/MozcKeyFile.swift"]

/// Stand-ins for the frameworks of iOS, with only what KeyboardState uses of them, under the names it imports
let stubs = ["AudioToolbox", "SwiftUI", "UIKit"]

let package = Package(
    name: "LinuxTests",
    dependencies: [.package(path: "../../Packages/Conversion"), .package(path: "../../Packages/Romaji")],
    targets: stubs.map { .target(name: $0, path: "Sources/Stubs/\($0)") } + [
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
            dependencies: ["Conversion", "Romaji"] + stubs.map { .byName(name: $0) },
            exclude: ["Shared/Keyboard/KeyFont+UIKit.swift", "Shared/Keyboard/MozcKeyFile.swift"],
            sources: [
                "Shims.swift",
                "KeyboardShims.swift",
                "Host/FakeTextProxy.swift",
                "Shared",
                "Dev/Keyboard/RomajiLetterInput.swift",
                "Dev/Shared/RomajiSetting.swift",
                "Dev/Keyboard/ConversionTimes.swift",
                "Dev/Keyboard/KeyboardSelfCheck.swift",
                "Keyboard/ArrowOrder.swift",
                "Keyboard/CandidateRows.swift",
                "Keyboard/CandidateTouch.swift",
                "Keyboard/ConversionObserver.swift",
                "Keyboard/CursorWalk.swift",
                "Keyboard/EmojiData.swift",
                "Keyboard/EmojiModel.swift",
                "Keyboard/EmojiNameData.swift",
                "Keyboard/EmojiNames.swift",
                "Keyboard/EngineFactory.swift",
                "Keyboard/ExternalTextChange.swift",
                "Keyboard/FlickDirection.swift",
                "Keyboard/FlickModel.swift",
                "Keyboard/FullWidthMark.swift",
                "Keyboard/HalfWidthKatakana.swift",
                "Keyboard/KeySwipe.swift",
                "Keyboard/KeyTouchLink.swift",
                "Keyboard/KeyboardGeometry.swift",
                "Keyboard/KeyboardSnapshot.swift",
                "Keyboard/KeyboardState.swift",
                "Keyboard/LetterInput.swift",
                "Keyboard/OneTimeCodeSwitch.swift",
                "Keyboard/RecentCommit.swift",
                "Keyboard/SnippetMenuModel.swift",
                "Keyboard/SuppressedWords.swift",
                "Keyboard/SymbolVariants.swift",
            ]
        ),
        // A test file added to either folder runs here too, unless it is listed as needing iOS (UIKit, StoreKit) or an engine
        .testTarget(name: "AppUnitTests", dependencies: ["AppTestHost"], exclude: [
            "ConversionReportTests.swift", "PurchaseTests.swift", "SyrinxLookupTests.swift", "ZenzBenchmarkTests.swift",
        ]),
        .testTarget(name: "KeyboardUnitTests", dependencies: ["KeyboardTestHost", "UIKit"], exclude: [
            "CandidateStripPixelTests.swift",
            "ConversionEngineTests.swift",
            "ConversionExampleTests.swift",
            "ConversionExamples.swift",
            "ConversionTests.swift",
            "DeleteAndClipboardTests.swift",
            "HalfWidthKatakanaConversionTests.swift",
            "HostedKeyboardTestCase.swift",
            "InputRecorderTests.swift",
            "KeyFontLoadingTests.swift",
            "KeyTouchAdoptionTests.swift",
            "KeyboardLifecycleTests.swift",
            "LayoutAndCompletionTests.swift",
            "KeyboardPictureTests.swift",
            "LearningTransferTests.swift",
            "MissingGlyphsTests.swift",
            "MozcEngineTests.swift",
            "SettingCombinationTests.swift",
            "SettingEffectTests.swift",
            "SpaceKeyTouchTests.swift",
            "SuppressedWordsTests.swift",
            "SyrinxEngineTests.swift",
            "UserDictionaryConversionTests.swift",
        ]),
    ]
)
