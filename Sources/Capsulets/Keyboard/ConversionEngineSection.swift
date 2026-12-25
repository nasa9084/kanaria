import Conversion
import SwiftUI

/// Choosing the conversion engine, and the settings of the one chosen. All of it comes from the engines' descriptors
struct ConversionEngineSection: View {
    @State private var engine = KeyboardSettings.conversionEngine
    @State private var zenzaiEnabled = KeyboardSettings.zenzaiEnabled
    @State private var settings = KeyboardSettings.engineSettings(for: ConversionEngines.descriptor(KeyboardSettings.conversionEngine))

    private var descriptor: EngineDescriptor { ConversionEngines.descriptor(engine) }

    var body: some View {
        Section {
            Picker("変換エンジン", selection: $engine) {
                ForEach(ConversionEngines.available) { descriptor in
                    Text(descriptor.name).tag(descriptor.id)
                }
            }
            .accessibilityIdentifier("conversion-engine")
        } footer: {
            Text("かなを漢字に変えるしくみを選びます。登録した単語は、どれでも候補に出ます。次にキーボードを出したときから変わります。")
        }
        .onChange(of: engine) { _, engine in
            KeyboardSettings.conversionEngine = engine
            settings = KeyboardSettings.engineSettings(for: ConversionEngines.descriptor(engine))
        }
        if let zenzaiDescription = descriptor.zenzaiDescription {
            Section {
                Toggle("Zenzai（実験）", isOn: $zenzaiEnabled)
                    .accessibilityIdentifier("zenzai")
            } footer: {
                Text(zenzaiDescription + "メモリを多く使うので、キーボードが落ちることがあります。変換も少し遅くなります。次にキーボードを出したときから変わります。モデル: zenz-v3-small（Keita Miwa、CC BY-SA 4.0）")
            }
            .onChange(of: zenzaiEnabled) { _, isOn in
                KeyboardSettings.zenzaiEnabled = isOn
            }
        }
        ForEach(descriptor.options) { option in
            Section {
                Toggle(option.title, isOn: Binding(get: { settings[option] }, set: { isOn in
                    settings[option] = isOn
                    KeyboardSettings.setEngineOption(option, isOn)
                }))
                .accessibilityIdentifier("engine-option-\(option.id)")
            } footer: {
                Text(option.explanation)
            }
        }
    }
}
