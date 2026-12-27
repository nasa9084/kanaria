import Foundation

/// The Zenzai models to choose from, for every conversion engine that uses Zenzai
enum ZenzaiModel: String, CaseIterable {
    /// The name of the model and of its file (.github/scripts/fetch-zenzai-model.sh)
    case small = "zenz-v3.2-small"
    case xsmall = "zenz-v3.2-xsmall"

    /// The file, which only the keyboard has. nil if this build does not have it
    var url: URL? { Bundle.main.url(forResource: rawValue, withExtension: "gguf") }
}
