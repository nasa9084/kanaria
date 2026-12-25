import Foundation

// What the shared code uses from Apple's frameworks, just enough for the unit tests to build and run on Linux.
// (KeyboardTestHost/Shims.swift is a link to this file)

protocol ObservableObject: AnyObject {}

@propertyWrapper
struct Published<Value> {
    var wrappedValue: Value
}

struct CGVector: Equatable {
    static let zero = CGVector(dx: 0, dy: 0)

    var dx: CGFloat
    var dy: CGFloat
}

extension FileManager {
    /// Linux has no App Groups: a folder of this process stands in for one
    func containerURL(forSecurityApplicationGroupIdentifier identifier: String) -> URL? {
        let url = temporaryDirectory.appendingPathComponent("\(identifier)-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
        try? createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

extension URL {
    func startAccessingSecurityScopedResource() -> Bool { false }
    func stopAccessingSecurityScopedResource() {}
}

/// The real one needs CryptoKit. It has work to do only after Mozc was used, which these tests do not do
enum MozcKeyFile {
    struct UnsupportedError: Error {}

    static let name = ".encrypt_key.db"

    static func rewrap(in directory: URL, from writer: String, to reader: String) throws {
        guard !FileManager.default.fileExists(atPath: directory.appendingPathComponent(name).path) else { throw UnsupportedError() }
    }
}
