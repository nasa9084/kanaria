import CommonCrypto
import CryptoKit
import Foundation

/// The procedure for carrying conversion learning between Kanaria and Kanaria Dev (the development build, a separate app).
///
/// Learning lives inside each keyboard extension, where no app can reach it. As with clearing it (LearningReset), an app
/// writes a request to the keyboard's App Group, and the keyboard carries it out the next time it appears:
/// - copyOut: put a copy of the learning in the App Group (needs Full Access, since the keyboard writes there)
/// - replace: take the learning placed in the App Group in place of its own, keeping its own aside
/// - putBack: go back to the learning set aside by a replace
///
/// The two keyboards never share the files themselves: an engine keeps an index of the files it read, and another
/// writer makes that index point at the wrong words.
/// Kanaria only answers requests; the screen that makes them is in Kanaria Dev (Dev/App/DataCopy.swift)
struct LearningTransfer {
    enum Action: String, Codable {
        case copyOut, replace, putBack
    }

    struct Request: Codable, Equatable {
        /// Identifies the request
        var time: Double
        var action: Action
        /// For putBack: the time of the replace to undo. If that one was never carried out, there is nothing to put back
        var replacedAt: Double?
    }

    struct Result: Codable, Equatable {
        /// The time of the request it answers
        var time: Double
        var succeeded: Bool
    }

    /// The App Group's settings and folder (of the running app, or of the other one)
    let defaults: UserDefaults
    let container: URL

    /// Settings under this prefix belong to the procedure, not to the user
    static let keyPrefix = "keyboard.learningTransfer"
    private static let requestKey = keyPrefix + ".request"
    private static let resultKey = keyPrefix + ".result"

    init(defaults: UserDefaults, container: URL) {
        self.defaults = defaults
        self.container = container
    }

    /// nil when this process has no access to the App Group
    init?(groupID: String) {
        guard let defaults = UserDefaults(suiteName: groupID),
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
        else { return nil }
        self.init(defaults: defaults, container: container)
    }

    /// The running app's own App Group
    static var own: LearningTransfer? { LearningTransfer(groupID: AppGroup.id) }

    private var folder: URL { container.appendingPathComponent("LearningTransfer", isDirectory: true) }
    /// The copy the keyboard puts out, and the copy it is to take. Each is a LearningCopy
    var outgoing: LearningCopy { LearningCopy(folder: folder.appendingPathComponent("out", isDirectory: true)) }
    var incoming: LearningCopy { LearningCopy(folder: folder.appendingPathComponent("in", isDirectory: true)) }

    // MARK: - The app's side

    /// Ask the keyboard. A new request takes the place of one not yet carried out. Returns the time of the request
    @discardableResult
    func ask(_ action: Action, undoing replacedAt: Double? = nil, now: Date = Date()) -> Double {
        let request = Request(time: now.timeIntervalSince1970, action: action, replacedAt: replacedAt)
        write(request, Self.requestKey)
        return request.time
    }

    /// Withdraw the request and delete the copies
    func cancel() {
        defaults.removeObject(forKey: Self.requestKey)
        removeCopies()
    }

    func removeCopies() {
        try? FileManager.default.removeItem(at: folder)
    }

    var request: Request? { read(Self.requestKey) }

    /// The keyboard's answer (it can be written only with Full Access)
    var result: Result? { read(Self.resultKey) }

    func answer(_ result: Result) {
        write(result, Self.resultKey)
    }

    private func read<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func write<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}

/// A copy of a keyboard's learning folder on its way to the other keyboard
struct LearningCopy {
    let folder: URL

    private var learning: URL { folder.appendingPathComponent("KanaKanji", isDirectory: true) }
    private var vendorIDFile: URL { folder.appendingPathComponent("vendor-id.txt") }

    var exists: Bool { FileManager.default.fileExists(atPath: learning.path) }

    /// Make this a copy of a learning folder (an empty one if nothing has been learned yet).
    /// vendorID: the identifierForVendor of the process that wrote the folder (see MozcKeyFile)
    func write(from directory: URL, vendorID: String?) throws {
        let fileManager = FileManager.default
        remove()
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        if let vendorID {
            try Data(vendorID.utf8).write(to: vendorIDFile)
        }
        if fileManager.fileExists(atPath: directory.path) {
            try fileManager.copyItem(at: directory, to: learning)
        } else {
            try fileManager.createDirectory(at: learning, withIntermediateDirectories: true)
        }
    }

    /// Put the contents at `directory` (which must not exist), readable by the process whose identifierForVendor is vendorID
    func read(to directory: URL, vendorID: String?) throws {
        try FileManager.default.copyItem(at: learning, to: directory)
        let writer = (try? String(contentsOf: vendorIDFile, encoding: .utf8)) ?? ""
        if let vendorID, !writer.isEmpty, writer != vendorID {
            try MozcKeyFile.rewrap(in: directory.appendingPathComponent("Mozc", isDirectory: true), from: writer, to: vendorID)
        }
    }

    /// Hand the copy over to the other App Group
    func copy(to other: LearningCopy) throws {
        other.remove()
        try FileManager.default.createDirectory(at: other.folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: folder, to: other.folder)
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }
}

/// Carries out the requests on the keyboard's side. The conversion engine must not be running meanwhile
struct LearningTransferHandler {
    enum Outcome: Equatable {
        case done(LearningTransfer.Action)
        /// Cannot be done now (no Full Access); stays requested
        case waiting
        /// Tried again the next time the keyboard appears, unless given up
        case failed(givenUp: Bool)
    }

    let transfer: LearningTransfer
    let learningDirectory: URL
    /// The extension's own settings (writable without Full Access)
    let localDefaults: UserDefaults
    let vendorID: String?

    private static let handledKey = LearningTransfer.keyPrefix + ".handledAt"
    private static let attemptsKey = LearningTransfer.keyPrefix + ".attempts"
    /// The time of the replace that set the kept learning aside
    private static let keptForKey = LearningTransfer.keyPrefix + ".keptFor"
    static let maxAttempts = 3

    /// The learning set aside by the last replace
    var keptDirectory: URL { learningDirectory.appendingPathExtension("before-copy") }
    private var stagedDirectory: URL { learningDirectory.appendingPathExtension("staged") }

    /// The request not yet carried out
    var pending: LearningTransfer.Request? {
        guard let request = transfer.request, request.time != localDefaults.double(forKey: Self.handledKey) else { return nil }
        return request
    }

    func perform(_ request: LearningTransfer.Request, hasFullAccess: Bool) -> Outcome {
        if request.action == .copyOut, !hasFullAccess {
            return .waiting
        }
        var succeeded = true
        do {
            switch request.action {
            case .copyOut: try transfer.outgoing.write(from: learningDirectory, vendorID: vendorID)
            case .replace: try replace(request)
            case .putBack: try putBack(request)
            }
        } catch {
            let attempts = localDefaults.integer(forKey: Self.attemptsKey) + 1
            guard attempts >= Self.maxAttempts else {
                localDefaults.set(attempts, forKey: Self.attemptsKey)
                return .failed(givenUp: false)
            }
            succeeded = false
        }
        localDefaults.set(0, forKey: Self.attemptsKey)
        localDefaults.set(request.time, forKey: Self.handledKey)
        if hasFullAccess {
            transfer.answer(.init(time: request.time, succeeded: succeeded))
        }
        return succeeded ? .done(request.action) : .failed(givenUp: true)
    }

    /// Learning was cleared: the one set aside goes too
    func forgetKept() {
        try? FileManager.default.removeItem(at: keptDirectory)
        localDefaults.removeObject(forKey: Self.keptForKey)
    }

    private func replace(_ request: LearningTransfer.Request) throws {
        let fileManager = FileManager.default
        // Finish what an earlier try started, if the keyboard was stopped partway
        if localDefaults.double(forKey: Self.keptForKey) == request.time { return }
        if !fileManager.fileExists(atPath: learningDirectory.path), fileManager.fileExists(atPath: keptDirectory.path) {
            try fileManager.moveItem(at: keptDirectory, to: learningDirectory)
        }
        // Get everything that can fail out of the way before touching the learning in use
        try? fileManager.removeItem(at: stagedDirectory)
        try fileManager.createDirectory(at: learningDirectory, withIntermediateDirectories: true)
        try transfer.incoming.read(to: stagedDirectory, vendorID: vendorID)
        forgetKept()
        try fileManager.moveItem(at: learningDirectory, to: keptDirectory)
        do {
            try fileManager.moveItem(at: stagedDirectory, to: learningDirectory)
        } catch {
            try? fileManager.moveItem(at: keptDirectory, to: learningDirectory)
            throw error
        }
        localDefaults.set(request.time, forKey: Self.keptForKey)
        // Fails without Full Access; the copy then stays until the app removes it
        transfer.incoming.remove()
    }

    private func putBack(_ request: LearningTransfer.Request) throws {
        let fileManager = FileManager.default
        guard let replacedAt = request.replacedAt, localDefaults.double(forKey: Self.keptForKey) == replacedAt,
              fileManager.fileExists(atPath: keptDirectory.path)
        else { return }
        try? fileManager.removeItem(at: stagedDirectory)
        if fileManager.fileExists(atPath: learningDirectory.path) {
            try fileManager.moveItem(at: learningDirectory, to: stagedDirectory)
        }
        do {
            try fileManager.moveItem(at: keptDirectory, to: learningDirectory)
        } catch {
            try? fileManager.moveItem(at: stagedDirectory, to: learningDirectory)
            throw error
        }
        try? fileManager.removeItem(at: stagedDirectory)
        localDefaults.removeObject(forKey: Self.keptForKey)
    }
}

/// Mozc encrypts its history with a random password, which it keeps in .encrypt_key.db encrypted in turn with a key made
/// from identifierForVendor and the user ID (Encryptor::ProtectData for iOS in mozc/src/base/encryptor.cc). That identifier
/// can differ between two apps, depending on how they were installed, and Mozc would then start over with an empty
/// history. So a copied folder gets its password encrypted for the app that will read it
enum MozcKeyFile {
    struct UnreadableError: Error {}

    static let name = ".encrypt_key.db"

    static func rewrap(in directory: URL, from writer: String, to reader: String, userID: uid_t = getuid()) throws {
        let file = directory.appendingPathComponent(name)
        // Mozc was never used
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let password = try unwrap(Data(contentsOf: file), vendorID: writer, userID: userID)
        try crypt(CCOperation(kCCEncrypt), password, key: key(vendorID: reader, userID: userID)).write(to: file, options: .atomic)
    }

    static func unwrap(_ data: Data, vendorID: String, userID: uid_t = getuid()) throws -> Data {
        try crypt(CCOperation(kCCDecrypt), data, key: key(vendorID: vendorID, userID: userID))
    }

    /// The same derivation as Mozc's (it imitates Windows's CryptDeriveKey with SHA-1)
    private static func key(vendorID: String, userID: uid_t) -> Data {
        let hash = Array(Insecure.SHA1.hash(data: Data((vendorID + String(userID, radix: 16)).utf8)))
        func half(_ filler: UInt8) -> Data {
            var block = [UInt8](repeating: filler, count: 64)
            for (index, byte) in hash.enumerated() {
                block[index] ^= byte
            }
            return Data(Insecure.SHA1.hash(data: Data(block)))
        }
        return (half(0x36) + half(0x5C)).prefix(kCCKeySizeAES256)
    }

    /// AES-256 in CBC mode with PKCS padding and an all-zero initial vector
    private static func crypt(_ operation: CCOperation, _ input: Data, key: Data) throws -> Data {
        var output = [UInt8](repeating: 0, count: input.count + kCCBlockSizeAES128)
        var count = 0
        let status = CCCrypt(
            operation, CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
            Array(key), key.count, nil, Array(input), input.count, &output, output.count, &count
        )
        guard status == kCCSuccess else { throw UnreadableError() }
        return Data(output.prefix(count))
    }
}
