import Foundation
import Security

/// Guarda as chaves de API no Keychain do iPhone (nunca em texto puro).
enum KeychainStore {
    private static let service = "app.granaia.secrets"

    static func set(_ value: String, for key: String) {
        delete(key)
        guard !value.isEmpty, let data = value.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data,
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func get(_ key: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }

    static func delete(_ key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

enum SecretKey {
    static let anthropic = "anthropicApiKey"
    static let pluggyClientId = "pluggyClientId"
    static let pluggyClientSecret = "pluggyClientSecret"
}

enum PrefKey {
    static let claudeModel = "claudeModel"
    static let pluggyItemIds = "pluggyItemIds"
    static let lastSync = "lastSync"
    static let lockEnabled = "lockEnabled"
    static let notificationsEnabled = "notificationsEnabled"
    static let weeklySummary = "weeklySummary"
    static let didOnboard = "didOnboard"
    static let userName = "userName"

    static let defaultModel = "claude-sonnet-5-5"
}
