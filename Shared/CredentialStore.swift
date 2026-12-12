import Foundation
import Security

extension AppGroup {
    static let credentials = CredentialStore<Credentials>(account: "IIJCredentials", removesLegacyOnSave: true)
    static let session = CredentialStore<MyIIJmioSession>(account: "MyIIJmioBearerToken.v1", removesLegacyOnSave: false)
}

struct CredentialStore<Value: Codable> {
    let account: String
    let removesLegacyOnSave: Bool

    private func query(shared: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            // 既存のログイン情報とセッションを引き続き読めるよう、サービス識別子は改名前のまま維持する。
            kSecAttrService as String: "com.yyyywaiwai.IIJWidget",
            kSecAttrAccount as String: account
        ]
        if shared, let group = AppGroup.keychainAccessGroup { query[kSecAttrAccessGroup as String] = group }
        return query
    }

    func save(_ value: Value) throws {
        let key = query(shared: true)
        var attributes = key
        let data = try JSONEncoder().encode(value)
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        if removesLegacyOnSave, AppGroup.keychainAccessGroup != nil { try? delete(shared: false) }

        var status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(key as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func load() throws -> Value? {
        if let current = try load(shared: true) { return current }
        guard AppGroup.keychainAccessGroup != nil, let legacy = try load(shared: false) else { return nil }
        // 資格情報は保存時、トークンは旧データの移行時にだけ旧項目を削除する。
        try? save(legacy)
        if !removesLegacyOnSave { try? delete(shared: false) }
        return legacy
    }

    private func load(shared: Bool) throws -> Value? {
        var key = query(shared: shared)
        key[kSecReturnData as String] = true
        key[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(key as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
        guard let data = result as? Data else { throw KeychainError(status: errSecInternalComponent) }
        return try JSONDecoder().decode(Value.self, from: data)
    }

    func delete() throws {
        try delete(shared: true)
        if AppGroup.keychainAccessGroup != nil { try delete(shared: false) }
    }

    private func delete(shared: Bool) throws {
        let status = SecItemDelete(query(shared: shared) as CFDictionary)
        if status != errSecSuccess, status != errSecItemNotFound { throw KeychainError(status: status) }
    }
}

struct KeychainError: LocalizedError {
    let status: OSStatus

    var errorDescription: String? {
        SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)"
    }
}
