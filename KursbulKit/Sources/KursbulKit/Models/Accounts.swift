import Foundation

// API doc 17 (users) and the account routes of doc 13. Never `/me`: the account id is always in the path.

public enum AccountType: String, UnknownCaseCodable {
    case user = "USER"
    case providerManager = "PROVIDER_MANAGER"
    case admin = "ADMIN"
    case unknown = "UNKNOWN"
}

public enum AccountStatus: String, UnknownCaseCodable {
    case active = "ACTIVE"
    case disabled = "DISABLED"
    case unknown = "UNKNOWN"
}

public enum AccountLanguage: String, UnknownCaseCodable {
    case tr = "TR"
    case en = "EN"
    case unknown = "UNKNOWN"
}

public enum AuthMethod: String, UnknownCaseCodable {
    case emailPassword = "EMAIL_PASSWORD"
    case google = "GOOGLE"
    case apple = "APPLE"
    case unknown = "UNKNOWN"
}

/// `GET /accounts/{accountId}` and the answer of `PUT .../profile` (`AccountResponse`).
public struct AccountResponse: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let accountType: AccountType
    public let email: String
    public let emailVerified: Bool
    public let firstName: String
    public let lastName: String
    public let phone: String?
    public let birthDate: LocalDate?
    public let status: AccountStatus
    public let hasPassword: Bool
    public let homeCityId: Int?
    public let homeCityName: String?
    public let homeDistrictId: Int?
    public let homeDistrictName: String?
    public let homeNeighborhoodId: Int?
    public let homeNeighborhoodName: String?
    public let language: AccountLanguage?
    public let createdAt: Date
    public let acceptedTermsVersion: String?
    public let acceptedPrivacyVersion: String?
    /// True: show the accept screen before anything else (doc 26). The API does not block.
    public let legalUpdateRequired: Bool
}

/// `PUT /accounts/{accountId}/profile`: a full replace. A nil phone or home location clears it;
/// a nil `language` keeps the current one (doc 17).
public struct UpdateProfileRequest: Encodable, Sendable, Equatable {
    public var firstName: String
    public var lastName: String
    public var phone: String?
    public var homeCityId: Int?
    public var homeDistrictId: Int?
    public var homeNeighborhoodId: Int?
    public var language: AccountLanguage?

    public init(firstName: String, lastName: String, phone: String? = nil, homeCityId: Int? = nil,
                homeDistrictId: Int? = nil, homeNeighborhoodId: Int? = nil, language: AccountLanguage? = nil) {
        self.firstName = firstName
        self.lastName = lastName
        self.phone = phone
        self.homeCityId = homeCityId
        self.homeDistrictId = homeDistrictId
        self.homeNeighborhoodId = homeNeighborhoodId
        self.language = language
    }
}

/// `POST /accounts/{accountId}/consents` (`AcceptLegalRequest`, doc 26).
public struct AcceptLegalRequest: Encodable, Sendable, Equatable {
    public var termsVersion: String
    public var privacyVersion: String

    public init(termsVersion: String, privacyVersion: String) {
        self.termsVersion = termsVersion
        self.privacyVersion = privacyVersion
    }
}

/// A 6-digit code (`VerifyCodeRequest`): email verification, email change confirmation.
public struct VerifyCodeRequest: Encodable, Sendable, CustomStringConvertible {
    public var code: String

    public init(code: String) {
        self.code = code
    }

    public var description: String { "VerifyCodeRequest(hidden)" }
}

public struct ChangePasswordRequest: Encodable, Sendable, CustomStringConvertible {
    public var currentPassword: String
    public var newPassword: String

    public init(currentPassword: String, newPassword: String) {
        self.currentPassword = currentPassword
        self.newPassword = newPassword
    }

    public var description: String { "ChangePasswordRequest(hidden)" }
}

/// One of: `password`; `code` (account without a password); `googleIdToken`; `appleIdentityToken` + `rawNonce`.
public struct DeleteAccountRequest: Encodable, Sendable, CustomStringConvertible {
    public var password: String?
    public var code: String?
    public var googleIdToken: String?
    public var appleIdentityToken: String?
    public var rawNonce: String?

    public init(password: String? = nil, code: String? = nil, googleIdToken: String? = nil,
                appleIdentityToken: String? = nil, rawNonce: String? = nil) {
        self.password = password
        self.code = code
        self.googleIdToken = googleIdToken
        self.appleIdentityToken = appleIdentityToken
        self.rawNonce = rawNonce
    }

    public var description: String { "DeleteAccountRequest(hidden)" }
}

/// `POST /accounts/{accountId}/email-change`: `currentPassword`, or `code` for an account without a password.
public struct EmailChangeRequest: Encodable, Sendable, CustomStringConvertible {
    public var newEmail: String
    public var currentPassword: String?
    public var code: String?

    public init(newEmail: String, currentPassword: String? = nil, code: String? = nil) {
        self.newEmail = newEmail
        self.currentPassword = currentPassword
        self.code = code
    }

    public var description: String { "EmailChangeRequest(hidden)" }
}

/// `GET /accounts/{accountId}/sessions` item.
public struct SessionResponse: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let createdAt: Date
    public let lastUsedAt: Date?
    public let deviceLabel: String?
    public let current: Bool
}

/// `GET /accounts/{accountId}/identities` item (never the subject or a token).
public struct IdentityResponse: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let method: AuthMethod
    public let providerEmail: String?
    public let createdAt: Date
    public let lastUsedAt: Date?
}

/// Routes under `/accounts/{accountId}` (doc 13 and 17).
public enum AccountAPI {
    private static func path(_ accountId: UUID, _ rest: String...) -> [String] {
        ["accounts", accountId.pathSegment] + rest
    }

    /// Allowed before the email is verified.
    public static func account(_ accountId: UUID) -> Endpoint<AccountResponse> {
        Endpoint(.get, path(accountId))
    }

    public static func updateProfile(_ accountId: UUID, _ request: UpdateProfileRequest) -> Endpoint<AccountResponse> {
        Endpoint(.put, path(accountId, "profile"), body: RequestBody(request))
    }

    public static func acceptLegal(_ accountId: UUID, _ request: AcceptLegalRequest) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "consents"), body: RequestBody(request))
    }

    public static func confirmEmail(_ accountId: UUID, code: String) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "email-verification", "confirm"), body: RequestBody(VerifyCodeRequest(code: code)))
    }

    public static func resendEmailVerification(_ accountId: UUID) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "email-verification", "resend"))
    }

    /// Only for accounts without a password (else 409 `PASSWORD_REAUTH_REQUIRED`).
    public static func requestDeletionCode(_ accountId: UUID) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "deletion-code"))
    }

    public static func delete(_ accountId: UUID, _ request: DeleteAccountRequest) -> Endpoint<EmptyResponse> {
        Endpoint(.delete, path(accountId), body: RequestBody(request))
    }

    public static func changePassword(_ accountId: UUID, _ request: ChangePasswordRequest) -> Endpoint<EmptyResponse> {
        Endpoint(.put, path(accountId, "password"), body: RequestBody(request))
    }

    public static func revokeAllSessions(_ accountId: UUID) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "sessions", "revoke-all"))
    }

    public static func sessions(_ accountId: UUID) -> Endpoint<[SessionResponse]> {
        Endpoint(.get, path(accountId, "sessions"))
    }

    public static func revokeSession(_ accountId: UUID, sessionId: UUID) -> Endpoint<EmptyResponse> {
        Endpoint(.delete, path(accountId, "sessions", sessionId.pathSegment))
    }

    public static func identities(_ accountId: UUID) -> Endpoint<[IdentityResponse]> {
        Endpoint(.get, path(accountId, "identities"))
    }

    public static func unlinkIdentity(_ accountId: UUID, identityId: UUID) -> Endpoint<EmptyResponse> {
        Endpoint(.delete, path(accountId, "identities", identityId.pathSegment))
    }

    public static func requestEmailChangeCode(_ accountId: UUID) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "email-change", "code"))
    }

    public static func requestEmailChange(_ accountId: UUID, _ request: EmailChangeRequest) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "email-change"), body: RequestBody(request))
    }

    public static func confirmEmailChange(_ accountId: UUID, code: String) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "email-change", "confirm"), body: RequestBody(VerifyCodeRequest(code: code)))
    }
}
