import Foundation
import Security

/// WebUntis-Zugangsdaten je Profil (Konto = Profil-ID aus `ProfileSync.profileId`).
enum CredentialVault {
    private static let service = "dev.nairolf.schulpult.webuntis"
    private static let legacyAccount = "login"
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    enum VaultError: Error { case status(OSStatus) }

    static func id(_ login: SchoolLogin) -> String { ProfileSync.profileId(server: login.server, school: login.school, user: login.username) }

    static func load(profile: String) throws -> SchoolLogin? { try read(profile) }
    static func save(_ login: SchoolLogin) throws { try write(login, account: id(login)) }
    static func clear(profile: String) throws { try delete(profile) }

    /// Übernimmt den früheren Einzelzugang in die Profilliste (einmalig, danach ist er gelöscht).
    static func migrateLegacy() throws -> SchoolLogin? {
        guard let login = try read(legacyAccount) else { return nil }
        try save(login)
        try delete(legacyAccount)
        return login
    }

    private static func read(_ account: String) throws -> SchoolLogin? {
        var request = query(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw VaultError.status(status) }
        guard let data = item as? Data else { throw VaultError.status(errSecDecode) }
        return try JSONDecoder().decode(SchoolLogin.self, from: data)
    }
    private static func write(_ login: SchoolLogin, account: String) throws {
        let data = try JSONEncoder().encode(login)
        let attributes: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query(account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let item = query(account).merging(attributes) { _, value in value }
            let addStatus = SecItemAdd(item as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw VaultError.status(addStatus) }
        } else if status != errSecSuccess { throw VaultError.status(status) }
    }
    private static func delete(_ account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw VaultError.status(status) }
    }
}

struct EduvidualCredentials: Codable {
    let username: String
    /// Leer bei einer Anmeldung im Browser.
    let password: String
    /// Zugang aus der Anmeldung im Browser; liegt nur hier im Schlüsselbund.
    var token: String? = nil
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
