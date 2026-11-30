import Foundation
import Security

/// Stores the optional controller password in the Keychain (never in UserDefaults).
enum Keychain {
    private static let service = "com.incentivests.lido"
    private static let account = "controllerPassword"

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    /// The stored password, or an empty string if none is set.
    static var controllerPassword: String {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Saves the password. An empty password deletes the entry.
    static func setControllerPassword(_ password: String) {
        SecItemDelete(baseQuery as CFDictionary)
        guard !password.isEmpty else { return }
        var item = baseQuery
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }
}
