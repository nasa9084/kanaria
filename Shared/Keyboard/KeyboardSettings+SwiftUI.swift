import SwiftUI

extension KeyboardSettings.WideAlignment {
    var alignment: Alignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        case .stretch, .both, .candidatesRight, .candidatesLeft: .center
        }
    }
}

extension Color {
    /// Build from a hex RGB ("3478F6")
    init(hex: String) {
        let value = UInt32(hex, radix: 16) ?? 0x3478F6
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
