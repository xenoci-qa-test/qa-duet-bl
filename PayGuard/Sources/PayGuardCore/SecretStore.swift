import CryptoKit
import Foundation
import Security
public protocol SecretStore {
    func write(_ data: Data, for name: String) throws
    func read(_ name: String) throws -> Data?
    func delete(_ name: String) throws
}
public enum SecretStoreError: Error, Equatable {
    case keychain(Int32)
    case sealFailed
}
public final class MemorySecretStore: SecretStore {
    private var items: [String: Data] = [:]
    public init() {}
    public func write(_ data: Data, for name: String) { items[name] = data }
    public func read(_ name: String) -> Data? { items[name] }
    public func delete(_ name: String) { items[name] = nil }
}
public struct KeychainSecretStore: SecretStore {
    private let service: String
    public init(service: String) { self.service = service }
    private func query(_ name: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: name]
    }
    public func write(_ data: Data, for name: String) throws {
        let change: [CFString: Any] = [kSecValueData: data]
        var status = SecItemUpdate(query(name) as CFDictionary, change as CFDictionary)
        if status == errSecItemNotFound {
            var item = query(name)
            item[kSecValueData] = data
            item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw SecretStoreError.keychain(status) }
    }
    public func read(_ name: String) throws -> Data? {
        var item = query(name)
        item[kSecReturnData] = true
        item[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(item as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw SecretStoreError.keychain(status) }
        return result as? Data
    }
    public func delete(_ name: String) throws {
        let status = SecItemDelete(query(name) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw SecretStoreError.keychain(status) }
    }
}
// Encrypts with AES-GCM and binds each value to its name, so values cannot be swapped.
public struct EncryptedStore: SecretStore {
    private let base: SecretStore
    private let key: SymmetricKey
    public init(base: SecretStore, key: SymmetricKey) {
        self.base = base
        self.key = key
    }
    public func write(_ data: Data, for name: String) throws {
        let box = try AES.GCM.seal(data, using: key, authenticating: Data(name.utf8))
        guard let combined = box.combined else { throw SecretStoreError.sealFailed }
        try base.write(combined, for: name)
    }
    public func read(_ name: String) throws -> Data? {
        guard let combined = try base.read(name) else { return nil }
        let box = try AES.GCM.SealedBox(combined: combined)
        return try AES.GCM.open(box, using: key, authenticating: Data(name.utf8))
    }
    public func delete(_ name: String) throws { try base.delete(name) }
}
