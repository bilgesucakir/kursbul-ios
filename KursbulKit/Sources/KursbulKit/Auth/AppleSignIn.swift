import Foundation
import CryptoKit

public enum AppleSignInError: Error, Sendable, Equatable {
    /// The person closed the Apple sheet.
    case cancelled
    /// Apple gave no identity token.
    case missingToken
}

/// The nonce pair of doc 13 part 2: Apple gets the lowercase hex SHA-256, the API gets the raw value.
public struct AppleNonce: Sendable, Equatable {
    public let raw: String
    public let hashed: String

    public init(raw: String) {
        self.raw = raw
        self.hashed = SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public static func make() -> AppleNonce {
        AppleNonce(raw: PKCEPair.randomURLSafe(byteCount: 32))
    }
}

/// What Apple's sheet returns. Names come only on the first authorization of this app.
public struct AppleCredential: Sendable, Equatable, CustomStringConvertible {
    public let identityToken: String
    public let authorizationCode: String?
    public let firstName: String?
    public let lastName: String?

    public init(identityToken: String, authorizationCode: String?, firstName: String?, lastName: String?) {
        self.identityToken = identityToken
        self.authorizationCode = authorizationCode
        self.firstName = firstName
        self.lastName = lastName
    }

    public var description: String { "AppleCredential(hidden)" }
}

/// `POST /auth/apple` after Apple's sheet: a session, or the prefill for the sign-up completion screen.
public struct AppleSignInFlow: Sendable {
    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public func complete(_ credential: AppleCredential, nonce: AppleNonce) async throws -> SocialOutcome {
        let request = AppleSignInRequest(
            identityToken: credential.identityToken, rawNonce: nonce.raw,
            authorizationCode: credential.authorizationCode,
            firstName: credential.firstName, lastName: credential.lastName,
            deviceLabel: api.session.deviceLabel)
        switch try await api.send(AuthAPI.apple(request)) {
        case .session(let auth): return .signedIn(try await api.begin(with: auth))
        case .signupRequired(let prefill): return .signupRequired(prefill)
        case .unknown: throw APIError.decoding
        }
    }
}
