import Foundation
import Security

/// Stable 16-byte WebCrypto wrap key stored in Application Support.
/// When provided via `_WKWebsiteDataStoreDelegate`, WebKit skips the login
/// Keychain “WebCrypto Master Key” item (and its per-rebuild cdhash prompts).
enum WebCryptoMasterKeyStore {
    static let keyByteCount = 16

    static func fileURL(fileManager: FileManager = .default) throws -> URL {
        try AppPaths.applicationSupportDirectory(fileManager: fileManager)
            .appendingPathComponent("webcrypto-master.key", isDirectory: false)
    }

    /// Load existing key, migrate from Keychain once, or create a new one.
    static func loadOrCreate(fileManager: FileManager = .default) -> Data {
        if let data = try? Data(contentsOf: fileURL(fileManager: fileManager)),
           data.count == keyByteCount {
            return data
        }

        if let migrated = readKeychainMasterKey() {
            try? write(migrated, fileManager: fileManager)
            deleteKeychainMasterKey()
            return migrated
        }

        var bytes = [UInt8](repeating: 0, count: keyByteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let data = status == errSecSuccess ? Data(bytes) : Data((0..<keyByteCount).map { _ in UInt8.random(in: .min ... .max) })
        try? write(data, fileManager: fileManager)
        deleteKeychainMasterKey()
        return data
    }

    static func write(_ data: Data, fileManager: FileManager = .default) throws {
        precondition(data.count == keyByteCount)
        let url = try fileURL(fileManager: fileManager)
        try data.write(to: url, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    // MARK: - Keychain migration (legacy WebKit default)

    private static let keychainAccount = "com.apple.WebKit.WebCrypto.master+local.jsocial.app"
    private static let keychainLabel = "J-SOCIAL WebCrypto Master Key"

    static func readKeychainMasterKey() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, !data.isEmpty else {
            return nil
        }
        return normalizeMasterKey(data)
    }

    static func deleteKeychainMasterKey() {
        let byAccount: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount,
        ]
        SecItemDelete(byAccount as CFDictionary)
        let byLabel: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrLabel as String: keychainLabel,
        ]
        SecItemDelete(byLabel as CFDictionary)
    }

    /// Keychain password may be raw 16 bytes or base64 text of 16 bytes.
    static func normalizeMasterKey(_ data: Data) -> Data? {
        if data.count == keyByteCount { return data }
        if let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           let decoded = Data(base64Encoded: text),
           decoded.count == keyByteCount {
            return decoded
        }
        return nil
    }
}
