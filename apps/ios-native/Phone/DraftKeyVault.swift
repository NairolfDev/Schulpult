import CryptoKit
import Foundation
import Security

/// Schlüssel für die lokale Verschlüsselung der Eduvidual-Entwürfe. Er liegt nur auf diesem Gerät im Schlüsselbund.
enum DraftKeyVault {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "dev.nairolf.schulpult.drafts",
        kSecAttrAccount as String: "key",
    ]

    static func store() -> EduvidualDraftStore? {
        key().map { EduvidualDraftStore(key: $0) }
    }

    static func key() -> SymmetricKey? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data, data.count == 32 { return SymmetricKey(data: data) }
        guard status == errSecItemNotFound || status == errSecSuccess else { return nil }
        // Unbrauchbaren Eintrag ersetzen; alte Entwürfe lassen sich dann nicht mehr lesen und werden verworfen.
        SecItemDelete(query as CFDictionary)
        let fresh = EduvidualDraftStore.makeKey()
        var add = query
        add[kSecValueData as String] = fresh.withUnsafeBytes { Data($0) }
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess ? fresh : nil
    }
}
