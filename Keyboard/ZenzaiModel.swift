import Foundation

/// The Zenzai model bundled with the keyboard, for every conversion engine that uses it
enum ZenzaiModel {
    /// nil if this build does not have it
    static let url = Bundle.main.url(forResource: "zenz-v3-small", withExtension: "gguf")
}
