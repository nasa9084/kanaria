@_exported import Foundation

// What the keyboard uses of SwiftUI apart from the views, so that KeyboardState builds on Linux.
// ObservableObject and Published are in Shims.swift: files that do not import SwiftUI use them too

public struct Color: Equatable {
    private let red, green, blue: Double

    public init(red: Double, green: Double, blue: Double) {
        (self.red, self.green, self.blue) = (red, green, blue)
    }
}

public enum Alignment {
    case leading, center, trailing
}
