import Conversion

extension EngineID {
    static let syrinx = EngineID(rawValue: "syrinx")
}

extension EngineDescriptor {
    /// Our own engine, only in Kanaria Dev (docs/kanaria-dev.md). It does not use Zenzai yet
    static let syrinx = EngineDescriptor(id: .syrinx, name: "Syrinx（開発中）")
}
