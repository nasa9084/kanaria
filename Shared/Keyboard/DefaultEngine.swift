import Conversion
import Foundation

/// Which engine converts while none has been chosen in the settings: Syrinx for those who start using Kanaria with 1.5 or
/// later, and azooKey, the default until then, for everyone else.
///
/// The app and the keyboard each decide it once, because either can be the first to run after an install or an update.
/// - App: writes it to the App Group as if it had been chosen, so the keyboard uses it too
/// - Keyboard: knows from its learning whether it was used before. Without Full Access it cannot write to the App Group,
///   so it keeps what it decided in its own defaults
enum DefaultEngine {
    /// In the process's own defaults, not the App Group
    static let decidedKey = "defaultConversionEngine"
    static let checkedKey = "defaultConversionEngineChecked"

    // MARK: - Rules (decided by values only, so they can be unit tested)

    /// The app's decision. nil: it cannot tell someone who has used the keyboard without changing a setting from someone who
    /// added it before opening the app for the first time, and leaves it to the keyboard
    static func decidedByApp(isKeyboardAdded: Bool, hasSettings: Bool) -> EngineID? {
        if hasSettings { return .azooKey }
        return isKeyboardAdded ? nil : .syrinx
    }

    /// The keyboard's decision. Every engine makes the folder for its learning when the keyboard is first used
    static func decidedByKeyboard(hasLearningFolder: Bool) -> EngineID {
        hasLearningFolder ? .azooKey : .syrinx
    }

    // MARK: - Deciding

    /// The app calls this when it starts, before it writes any setting
    static func decideInApp(isKeyboardAdded: Bool, own: UserDefaults = .standard) {
        // Once only: later, the settings also hold what was changed since
        guard !own.bool(forKey: checkedKey) else { return }
        own.set(true, forKey: checkedKey)
        guard !KeyboardSettings.hasChosenEngine,
              let engine = decidedByApp(isKeyboardAdded: isKeyboardAdded, hasSettings: KeyboardSettings.hasAny) else { return }
        KeyboardSettings.conversionEngine = engine
    }

    /// The keyboard calls this before it makes an engine, which would make the learning folder
    static func decideInKeyboard(learningDirectory: URL, hasFullAccess: Bool, own: UserDefaults = .standard) {
        guard !KeyboardSettings.hasChosenEngine else { return }
        let engine: EngineID
        if let decided = own.string(forKey: decidedKey) {
            engine = EngineID(rawValue: decided)
        } else {
            engine = decidedByKeyboard(hasLearningFolder: FileManager.default.fileExists(atPath: learningDirectory.path))
            own.set(engine.rawValue, forKey: decidedKey)
            KeyboardLog.add("変換エンジンが選ばれていないので、\(engine.rawValue)を使う")
        }
        // So that the settings show the one in use
        if hasFullAccess { KeyboardSettings.conversionEngine = engine }
    }
}
