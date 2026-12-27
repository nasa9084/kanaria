import SwiftUI

/// Choosing a width, a space or the height of the keyboard
struct KeyboardLengthSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let identifier: String
    var unit = "pt"
    var ends = (minimum: "狭い", maximum: "広い")

    private var valueText: String { "\(Int(value))\(unit)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title, value: valueText)
            Slider(value: $value, in: range, step: step) {
                Text(title)
            } minimumValueLabel: {
                Text(ends.minimum).font(.lineSeed(.caption))
            } maximumValueLabel: {
                Text(ends.maximum).font(.lineSeed(.caption))
            }
            .accessibilityIdentifier(identifier)
            .accessibilityValue(valueText)
        }
    }
}
