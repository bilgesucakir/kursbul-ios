import Foundation
import KursbulKit
import Security

/// The refresh token in the Keychain: this device only, never synced to iCloud,
/// readable after the first unlock (so a refresh can run in the background later).
/// The access token is never stored (it stays in `AuthSession`).
struct KeychainTokenStore: TokenStore {
    private let service = "com.kursbul.app.auth"
    private let account = "refreshToken"

    enum KeychainError: Error {
        case unexpectedStatus(OSStatus)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    func readRefreshToken() throws -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func saveRefreshToken(_ token: String) throws {
        let data = Data(token.utf8)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        switch updateStatus {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var add = baseQuery
            add.merge(attributes) { _, new in new }
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError.unexpectedStatus(addStatus) }
        default:
            throw KeychainError.unexpectedStatus(updateStatus)
        }
    }

    func deleteRefreshToken() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    /// Keychain items survive deleting the app. On the first start after an install, drop any old session,
    /// so a reinstalled app starts signed out. The flag holds no token.
    static func forgetSessionAfterReinstall(_ store: KeychainTokenStore, defaults: UserDefaults = .standard) {
        let key = "kursbul.hasLaunchedBefore"
        guard !defaults.bool(forKey: key) else { return }
        try? store.deleteRefreshToken()
        defaults.set(true, forKey: key)
    }
}
