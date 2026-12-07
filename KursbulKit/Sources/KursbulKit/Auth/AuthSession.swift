import Foundation

/// Who is signed in, as the login / refresh answer says.
public struct SignedInAccount: Sendable, Equatable {
    public let accountId: UUID
    public let emailVerified: Bool

    public init(accountId: UUID, emailVerified: Bool) {
        self.accountId = accountId
        self.emailVerified = emailVerified
    }
}

public enum SignOutReason: Sendable, Equatable {
    /// The person tapped "Çıkış yap".
    case userRequested
    /// The refresh token was refused (expired, revoked, reused) or the account no longer accepts tokens.
    case sessionExpired
}

public enum AuthEvent: Sendable, Equatable {
    case signedIn(SignedInAccount)
    case signedOut(SignOutReason)
}

/// Owns the tokens (doc 13 "Tokens").
/// - The access token stays in memory only; the refresh token is in the `TokenStore` only.
/// - Many calls that need a new access token at the same time share **one** refresh: the API rotates the refresh
///   token on every use and treats a second use of the old one as theft (the whole family is revoked).
/// - Each refresh stores the new refresh token it got back (rotation).
public actor AuthSession {
    public typealias Refresher = @Sendable (_ refreshToken: String) async throws -> AuthResponse

    /// Sent with login and refresh.
    public nonisolated let deviceLabel: String
    /// Sign-in and sign-out events, for `AppModel`. One listener.
    public nonisolated let events: AsyncStream<AuthEvent>

    private let store: any TokenStore
    private let refresher: Refresher
    private let now: @Sendable () -> Date
    private let continuation: AsyncStream<AuthEvent>.Continuation

    private var accessToken: String?
    private var accessTokenExpiresAt: Date?
    private var refreshTask: Task<String, any Error>?
    public private(set) var account: SignedInAccount?

    /// Refresh this long before the access token expires, so a call never leaves with a token about to die.
    static let expiryMargin: TimeInterval = 30

    public init(
        tokenStore: any TokenStore,
        deviceLabel: String,
        now: @escaping @Sendable () -> Date = { Date() },
        refresher: @escaping Refresher
    ) {
        self.store = tokenStore
        self.deviceLabel = deviceLabel
        self.now = now
        self.refresher = refresher
        let (stream, continuation) = AsyncStream.makeStream(of: AuthEvent.self, bufferingPolicy: .bufferingNewest(8))
        self.events = stream
        self.continuation = continuation
    }

    deinit {
        continuation.finish()
    }

    public var accountId: UUID? { account?.accountId }

    /// Starts a session from a login / social sign-in answer.
    @discardableResult
    public func begin(with response: AuthResponse) throws -> SignedInAccount {
        refreshTask?.cancel()
        refreshTask = nil
        try store.saveRefreshToken(response.refreshToken)
        let account = apply(response)
        continuation.yield(.signedIn(account))
        return account
    }

    /// After an app start: uses the stored refresh token. Nil when there is none.
    /// A refused token ends the session and returns nil; a network failure throws (the token is kept).
    public func restore() async throws -> SignedInAccount? {
        guard try store.readRefreshToken() != nil else { return nil }
        do {
            _ = try await refreshedAccessToken()
        } catch APIError.notSignedIn {
            return nil
        }
        if let account { continuation.yield(.signedIn(account)) }
        return account
    }

    /// An access token that is not about to expire; refreshes first when needed.
    public func validAccessToken() async throws -> String {
        if let accessToken, let accessTokenExpiresAt, now() < accessTokenExpiresAt.addingTimeInterval(-Self.expiryMargin) {
            return accessToken
        }
        return try await refreshedAccessToken()
    }

    /// Called when the API answered 401 to `rejected`. If another call already refreshed, its token is returned;
    /// otherwise one refresh runs (shared with every other caller that arrives meanwhile).
    public func accessToken(afterRejectionOf rejected: String) async throws -> String {
        if let accessToken, accessToken != rejected {
            return accessToken
        }
        accessToken = nil
        accessTokenExpiresAt = nil
        return try await refreshedAccessToken()
    }

    /// For logout: the refresh token to revoke on the server.
    public func storedRefreshToken() -> String? {
        try? store.readRefreshToken()
    }

    /// Forgets everything on this device (does not call the API; `APIClient.signOut()` does).
    public func end(reason: SignOutReason) {
        let wasSignedIn = account != nil || (try? store.readRefreshToken()) != nil
        refreshTask?.cancel()
        refreshTask = nil
        accessToken = nil
        accessTokenExpiresAt = nil
        account = nil
        try? store.deleteRefreshToken()
        if wasSignedIn || reason == .userRequested {
            continuation.yield(.signedOut(reason))
        }
    }

    // MARK: Private

    private func refreshedAccessToken() async throws -> String {
        if let refreshTask {
            return try await refreshTask.value
        }
        let task = Task { try await self.performRefresh() }
        refreshTask = task
        defer {
            if refreshTask == task { refreshTask = nil }
        }
        return try await task.value
    }

    private func performRefresh() async throws -> String {
        guard let refreshToken = try store.readRefreshToken() else {
            throw APIError.notSignedIn
        }
        let response: AuthResponse
        do {
            response = try await refresher(refreshToken)
        } catch APIError.server(let error) where [400, 401, 403].contains(error.status) {
            // INVALID_REFRESH_TOKEN, ACCOUNT_DISABLED, a malformed token: the session is over.
            end(reason: .sessionExpired)
            throw APIError.notSignedIn
        }
        try Task.checkCancellation()
        _ = apply(response)
        // Rotation: the old token is used up now. If the Keychain write fails the session still works until the
        // app closes; the next start then signs in again.
        try? store.saveRefreshToken(response.refreshToken)
        return response.accessToken
    }

    private func apply(_ response: AuthResponse) -> SignedInAccount {
        accessToken = response.accessToken
        accessTokenExpiresAt = now().addingTimeInterval(TimeInterval(response.accessTokenExpiresIn))
        let account = SignedInAccount(accountId: response.accountId, emailVerified: response.emailVerified)
        self.account = account
        return account
    }
}
