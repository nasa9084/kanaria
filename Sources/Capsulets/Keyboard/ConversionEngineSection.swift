import Conversion
import SwiftUI

/// Choosing the conversion engine, and the settings of the one chosen. All of it comes from the engines' descriptors
struct ConversionEngineSection: View {
    @State private var engine = KeyboardSettings.conversionEngine
    @State private var zenzaiEnabled = KeyboardSettings.zenzaiEnabled
    @State private var zenzaiModel = KeyboardSettings.zenzaiModel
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
                if zenzaiEnabled {
                    Picker("モデル", selection: $zenzaiModel) {
                        ForEach(ZenzaiModel.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .accessibilityIdentifier("zenzai-model")
                }
            } footer: {
                Text(zenzaiDescription + "メモリを多く使うので、キーボードが落ちることがあります。変換も少し遅くなります。モデルの「軽さ優先」は、「正確さ優先」より速く、使うメモリも少ない代わりに、変換の間違いが少し増えます。次にキーボードを出したときから変わります。モデル: zenz-v3.2-small、zenz-v3.2-xsmall（Keita Miwa、CC BY-SA 4.0）")
            }
            .onChange(of: zenzaiEnabled) { _, isOn in
                KeyboardSettings.zenzaiEnabled = isOn
            }
            .onChange(of: zenzaiModel) { _, model in
                KeyboardSettings.zenzaiModel = model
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

private extension ZenzaiModel {
    var label: String {
        switch self {
        case .small: "正確さ優先"
        case .xsmall: "軽さ優先"
        }
    }
}
