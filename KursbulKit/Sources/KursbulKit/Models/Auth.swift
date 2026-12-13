import Foundation

// API doc 13: authentication (part 1 email + password, part 2 Google and Apple).
// Field names are the API's (`dto/auth`). Types that hold secrets hide them from `print` / `dump`.

/// Answer of login and refresh (`AuthResponse`). `accessTokenExpiresIn` is in seconds.
public struct AuthResponse: Decodable, Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    public let accessToken: String
    public let refreshToken: String
    public let accessTokenExpiresIn: Int
    public let accountId: UUID
    public let emailVerified: Bool

    public init(accessToken: String, refreshToken: String, accessTokenExpiresIn: Int, accountId: UUID, emailVerified: Bool) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.accessTokenExpiresIn = accessTokenExpiresIn
        self.accountId = accountId
        self.emailVerified = emailVerified
    }

    public var description: String { "AuthResponse(hidden)" }
    public var debugDescription: String { description }
}

/// Only these two can be chosen at sign-up; `ADMIN` is impossible through the API.
public enum SignUpAccountType: String, Codable, Sendable, CaseIterable {
    case user = "USER"
    case providerManager = "PROVIDER_MANAGER"
}

public struct RegisterRequest: Encodable, Sendable, CustomStringConvertible {
    public var email: String
    public var password: String
    public var firstName: String
    public var lastName: String
    public var birthDate: LocalDate
    public var accountType: SignUpAccountType
    public var acceptedTermsVersion: String
    public var acceptedPrivacyVersion: String

    public init(email: String, password: String, firstName: String, lastName: String, birthDate: LocalDate,
                accountType: SignUpAccountType, acceptedTermsVersion: String, acceptedPrivacyVersion: String) {
        self.email = email
        self.password = password
        self.firstName = firstName
        self.lastName = lastName
        self.birthDate = birthDate
        self.accountType = accountType
        self.acceptedTermsVersion = acceptedTermsVersion
        self.acceptedPrivacyVersion = acceptedPrivacyVersion
    }

    public var description: String { "RegisterRequest(hidden)" }
}

public struct LoginRequest: Encodable, Sendable, CustomStringConvertible {
    public var email: String
    public var password: String
    public var deviceLabel: String?

    public init(email: String, password: String, deviceLabel: String?) {
        self.email = email
        self.password = password
        self.deviceLabel = deviceLabel
    }

    public var description: String { "LoginRequest(hidden)" }
}

public struct RefreshRequest: Encodable, Sendable, CustomStringConvertible {
    public var refreshToken: String
    public var deviceLabel: String?

    public init(refreshToken: String, deviceLabel: String?) {
        self.refreshToken = refreshToken
        self.deviceLabel = deviceLabel
    }

    public var description: String { "RefreshRequest(hidden)" }
}

public struct LogoutRequest: Encodable, Sendable, CustomStringConvertible {
    public var refreshToken: String

    public init(refreshToken: String) {
        self.refreshToken = refreshToken
    }

    public var description: String { "LogoutRequest(hidden)" }
}

public struct PasswordResetRequest: Encodable, Sendable {
    public var email: String

    public init(email: String) {
        self.email = email
    }
}

public struct PasswordResetConfirmRequest: Encodable, Sendable, CustomStringConvertible {
    public var email: String
    public var code: String
    public var newPassword: String

    public init(email: String, code: String, newPassword: String) {
        self.email = email
        self.code = code
        self.newPassword = newPassword
    }

    public var description: String { "PasswordResetConfirmRequest(hidden)" }
}

public struct GoogleSignInRequest: Encodable, Sendable, CustomStringConvertible {
    public var idToken: String
    public var deviceLabel: String?

    public init(idToken: String, deviceLabel: String?) {
        self.idToken = idToken
        self.deviceLabel = deviceLabel
    }

    public var description: String { "GoogleSignInRequest(hidden)" }
}

/// `rawNonce` is the random value the app made; Apple got its lowercase hex SHA-256 (doc 13 part 2).
public struct AppleSignInRequest: Encodable, Sendable, CustomStringConvertible {
    public var identityToken: String
    public var rawNonce: String
    public var authorizationCode: String?
    public var firstName: String?
    public var lastName: String?
    public var deviceLabel: String?

    public init(identityToken: String, rawNonce: String, authorizationCode: String?, firstName: String?,
                lastName: String?, deviceLabel: String?) {
        self.identityToken = identityToken
        self.rawNonce = rawNonce
        self.authorizationCode = authorizationCode
        self.firstName = firstName
        self.lastName = lastName
        self.deviceLabel = deviceLabel
    }

    public var description: String { "AppleSignInRequest(hidden)" }
}

public struct SocialCompleteRequest: Encodable, Sendable, CustomStringConvertible {
    public var signupToken: String
    public var birthDate: LocalDate
    public var accountType: SignUpAccountType
    public var acceptedTermsVersion: String
    public var acceptedPrivacyVersion: String
    public var firstName: String
    public var lastName: String
    public var deviceLabel: String?

    public init(signupToken: String, birthDate: LocalDate, accountType: SignUpAccountType, acceptedTermsVersion: String,
                acceptedPrivacyVersion: String, firstName: String, lastName: String, deviceLabel: String?) {
        self.signupToken = signupToken
        self.birthDate = birthDate
        self.accountType = accountType
        self.acceptedTermsVersion = acceptedTermsVersion
        self.acceptedPrivacyVersion = acceptedPrivacyVersion
        self.firstName = firstName
        self.lastName = lastName
        self.deviceLabel = deviceLabel
    }

    public var description: String { "SocialCompleteRequest(hidden)" }
}

/// Data to prefill the sign-up form after a Google / Apple sign-in of a new person.
/// Keep `signupToken` in memory only; it expires after 10 minutes.
public struct SignupPrefill: Sendable, Equatable, CustomStringConvertible {
    public let signupToken: String
    public let email: String?
    public let firstName: String?
    public let lastName: String?

    public init(signupToken: String, email: String?, firstName: String?, lastName: String?) {
        self.signupToken = signupToken
        self.email = email
        self.firstName = firstName
        self.lastName = lastName
    }

    public var description: String { "SignupPrefill(hidden)" }
}

/// Answer of `/auth/google`, `/auth/apple` and `/auth/social/complete` (`SocialSignInResponse`).
public enum SocialSignInResponse: Decodable, Sendable, Equatable, CustomStringConvertible {
    case session(AuthResponse)
    case signupRequired(SignupPrefill)
    /// A `result` this app version does not know.
    case unknown

    private enum CodingKeys: String, CodingKey {
        case result, accessToken, refreshToken, accessTokenExpiresIn, accountId, emailVerified
        case signupToken, email, firstName, lastName
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .result) {
        case "SESSION":
            self = .session(AuthResponse(
                accessToken: try c.decode(String.self, forKey: .accessToken),
                refreshToken: try c.decode(String.self, forKey: .refreshToken),
                accessTokenExpiresIn: try c.decode(Int.self, forKey: .accessTokenExpiresIn),
                accountId: try c.decode(UUID.self, forKey: .accountId),
                emailVerified: try c.decode(Bool.self, forKey: .emailVerified)
            ))
        case "SIGNUP_REQUIRED":
            self = .signupRequired(SignupPrefill(
                signupToken: try c.decode(String.self, forKey: .signupToken),
                email: try c.decodeIfPresent(String.self, forKey: .email),
                firstName: try c.decodeIfPresent(String.self, forKey: .firstName),
                lastName: try c.decodeIfPresent(String.self, forKey: .lastName)
            ))
        default:
            self = .unknown
        }
    }

    public var description: String { "SocialSignInResponse(hidden)" }
}

/// Doc 13 endpoints that need no account id. Paths are under `/api/v1`.
public enum AuthAPI {
    /// 202 for new and existing emails alike; log in right after (doc 13 "Decisions").
    public static func register(_ request: RegisterRequest) -> Endpoint<EmptyResponse> {
        Endpoint(.post, ["auth", "register"], body: RequestBody(request), requiresAuth: false)
    }

    public static func login(_ request: LoginRequest) -> Endpoint<AuthResponse> {
        Endpoint(.post, ["auth", "login"], body: RequestBody(request), requiresAuth: false)
    }

    public static func refresh(_ request: RefreshRequest) -> Endpoint<AuthResponse> {
        Endpoint(.post, ["auth", "refresh"], body: RequestBody(request), requiresAuth: false)
    }

    /// Needs the access token; revokes that refresh token's family.
    public static func logout(_ request: LogoutRequest) -> Endpoint<EmptyResponse> {
        Endpoint(.post, ["auth", "logout"], body: RequestBody(request))
    }

    public static func requestPasswordReset(_ request: PasswordResetRequest) -> Endpoint<EmptyResponse> {
        Endpoint(.post, ["auth", "password-reset", "request"], body: RequestBody(request), requiresAuth: false)
    }

    public static func confirmPasswordReset(_ request: PasswordResetConfirmRequest) -> Endpoint<EmptyResponse> {
        Endpoint(.post, ["auth", "password-reset", "confirm"], body: RequestBody(request), requiresAuth: false)
    }

    public static func google(_ request: GoogleSignInRequest) -> Endpoint<SocialSignInResponse> {
        Endpoint(.post, ["auth", "google"], body: RequestBody(request), requiresAuth: false)
    }

    public static func apple(_ request: AppleSignInRequest) -> Endpoint<SocialSignInResponse> {
        Endpoint(.post, ["auth", "apple"], body: RequestBody(request), requiresAuth: false)
    }

    public static func completeSocialSignUp(_ request: SocialCompleteRequest) -> Endpoint<SocialSignInResponse> {
        Endpoint(.post, ["auth", "social", "complete"], body: RequestBody(request), requiresAuth: false)
    }
}
