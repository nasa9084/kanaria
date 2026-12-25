import CommonCrypto
import CryptoKit
import Foundation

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
