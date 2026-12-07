import Foundation

/// Keeps the refresh token only. The access token is never stored (it lives in `AuthSession`, in memory).
/// The app uses the Keychain (`KeychainTokenStore`, this device only, not synced); tests use `InMemoryTokenStore`.
public protocol TokenStore: Sendable {
    func readRefreshToken() throws -> String?
    func saveRefreshToken(_ token: String) throws
    func deleteRefreshToken() throws
}

/// For tests and previews. Nothing leaves memory.
public final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    public init(refreshToken: String? = nil) {
        self.token = refreshToken
    }

    public func readRefreshToken() throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    public func saveRefreshToken(_ token: String) throws {
        lock.lock()
        defer { lock.unlock() }
        self.token = token
    }

    public func deleteRefreshToken() throws {
        lock.lock()
        defer { lock.unlock() }
        token = nil
    }
}
