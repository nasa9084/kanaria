import Conversion

/// The conversion engines to choose from in the settings. Another one is added here, with an EngineFactory for the keyboard
enum ConversionEngines {
    static var available: [EngineDescriptor] = [.syrinx, .azooKey, .mozc]

    /// Used when the chosen one cannot start, and while none is chosen or decided on (DefaultEngine)
    static let standard = EngineDescriptor.azooKey

    /// The engine with the ID, or the standard one if this app does not have it
    static func descriptor(_ id: EngineID) -> EngineDescriptor {
        available.first { $0.id == id } ?? standard
    }
}

extension EngineID {
    static let syrinx = EngineID(rawValue: "syrinx")
    static let azooKey = EngineID(rawValue: "azooKey")
    static let mozc = EngineID(rawValue: "mozc")
}

extension EngineDescriptor {
    /// Our own engine. It does not use Zenzai yet
    static let syrinx = EngineDescriptor(id: .syrinx, name: "Syrinx")

    static let azooKey = EngineDescriptor(
        id: .azooKey, name: "azooKey",
        zenzaiDescription: "文の流れを読む小さな言語モデルで、1 番目の候補を選び直します（「じかんたったから」→「時間経ったから」など）。"
    )

    /// Experimental
    static let mozc = EngineDescriptor(
        id: .mozc, name: "Mozc（実験）",
        zenzaiDescription: "文の流れを読む小さな言語モデルで、Mozcが出した上位の候補を並べ替えます（「冷凍食品をかいとう」→「解凍」が先頭に）。Mozcの候補に無いものは出ません。",
        options: [.mozcToggleTable]
    )
}

extension EngineOption {
    /// Read the typed text through Mozc's multi-tap toggle table, where a repeated character moves on to the
    /// next one on its key ("、、" → "。", "ああ" → "い"). The keyboard itself has no multi-tap input
    static let mozcToggleTable = EngineOption(
        id: "mozcToggleTable", title: "トグル入力の変換表を使う",
        explanation: "オンにすると、Mozcが打った文字をトグル入力（同じキーを続けて押すと次の文字に進む）の表に通してから変換します。「、、」は「。」、「、、、」は「？」、「ああ」は「い」として変換され、「かかく」から「価格」は出なくなります。キーボードの打ち方は変わりません。"
    )
}
