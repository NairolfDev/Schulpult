import Foundation
import Security

enum CredentialVault {
    private static let service = "dev.nairolf.schulpult.webuntis"
    private static let account = "login"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    enum VaultError: Error { case status(OSStatus) }

    static func load() throws -> SchoolLogin? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw VaultError.status(status) }
        guard let data = item as? Data else { throw VaultError.status(errSecDecode) }
        return try JSONDecoder().decode(SchoolLogin.self, from: data)
    }
    static func save(_ login: SchoolLogin) throws {
        let data = try JSONEncoder().encode(login)
        let attributes: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            attributes.forEach { item[$0.key] = $0.value }
            let addStatus = SecItemAdd(item as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw VaultError.status(addStatus) }
        } else if status != errSecSuccess { throw VaultError.status(status) }
    }
    static func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw VaultError.status(status) }
    }
}

struct EduvidualCredentials: Codable {
    let username: String
    let password: String
}

enum EduvidualVault {
    private static let service = "dev.nairolf.schulpult.eduvidual"
    private static func query(_ profile: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: profile]
    }
    static func load(profile: String) throws -> EduvidualCredentials? {
        var request = query(profile)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw CredentialVault.VaultError.status(status) }
        guard let data = item as? Data else { throw CredentialVault.VaultError.status(errSecDecode) }
        return try JSONDecoder().decode(EduvidualCredentials.self, from: data)
    }
    static func save(_ credentials: EduvidualCredentials, profile: String) throws {
        let data = try JSONEncoder().encode(credentials)
        let attributes: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query(profile) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let item = query(profile).merging(attributes) { _, value in value }
            let added = SecItemAdd(item as CFDictionary, nil)
            guard added == errSecSuccess else { throw CredentialVault.VaultError.status(added) }
        } else if status != errSecSuccess {
            throw CredentialVault.VaultError.status(status)
        }
    }
    static func clear(profile: String) throws {
        let status = SecItemDelete(query(profile) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw CredentialVault.VaultError.status(status) }
    }
}
