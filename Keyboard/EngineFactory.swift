import Conversion
import Foundation

/// How the keyboard makes a conversion engine. The app knows only its descriptor (ConversionEngines)
struct EngineFactory {
    let descriptor: EngineDescriptor
    /// The folder where only this engine keeps what it learned, if it has one inside KeyboardState.learningDirectory.
    /// Learning is cleared by removing it while the engine is not running (a running one clears it itself)
    var learningFolder: URL?
    /// nil: it could not start (for example, this build does not have its data)
    let make: (EngineSettings) -> (any ConversionEngine)?

    var id: EngineID { descriptor.id }

    /// The engines this keyboard can make
    static var available: [EngineFactory] = [.syrinx, .azooKey, .mozc]

    /// Makes the engine asked for, or azooKey if it cannot start
    static func makeEngine(_ id: EngineID, settings: (EngineDescriptor) -> EngineSettings) -> (engine: any ConversionEngine, descriptor: EngineDescriptor) {
        if id != EngineDescriptor.azooKey.id {
            if let factory = available.first(where: { $0.id == id }), let engine = factory.make(settings(factory.descriptor)) {
                return (engine, factory.descriptor)
            }
            KeyboardLog.add("変換エンジン（\(id.rawValue)）を使えなかったのでazooKeyを使う")
        }
        return (makeAzooKey(), .azooKey)
    }

    private static func makeAzooKey() -> AzooKeyEngine {
        AzooKeyEngine(learningDirectory: KeyboardState.learningDirectory)
    }

    static let syrinx = EngineFactory(descriptor: .syrinx) { _ in SyrinxEngine() }

    static let azooKey = EngineFactory(descriptor: .azooKey) { _ in makeAzooKey() }

    static let mozc: EngineFactory = {
        let folder = KeyboardState.learningDirectory.appendingPathComponent("Mozc", isDirectory: true)
        return EngineFactory(descriptor: .mozc, learningFolder: folder) { settings in
            guard MozcEngine.dataURL != nil else {
                KeyboardLog.add("Mozcのデータがこのビルドにない")
                return nil
            }
            return MozcEngine(profileDirectory: folder, usesToggleTable: settings[.mozcToggleTable])
        }
    }()
}
