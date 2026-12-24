import SwiftUI

/// Choosing a width or a space of the keyboard in pt
struct KeyboardLengthSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let identifier: String

    private var valueText: String { "\(Int(value))pt" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title, value: valueText)
            Slider(value: $value, in: range, step: step) {
                Text(title)
            } minimumValueLabel: {
                Text("狭い").font(.lineSeed(.caption))
            } maximumValueLabel: {
                Text("広い").font(.lineSeed(.caption))
            }
            .accessibilityIdentifier(identifier)
            .accessibilityValue(valueText)
        }
    }
}
