import Foundation

/// An error code from the API body (`code`). Kept open: a code the app does not know yet is still a value.
/// The UI shows its own text per code; the server `message` is never shown and never stored.
public struct ErrorCode: RawRepresentable, Hashable, Sendable, Codable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }
    public var description: String { rawValue }

    /// No body, or a body without a code.
    public static let unknown: ErrorCode = "UNKNOWN"

    // Doc 13 (auth): general
    public static let validationFailed: ErrorCode = "VALIDATION_FAILED"
    public static let invalidRequest: ErrorCode = "INVALID_REQUEST"
    public static let weakPassword: ErrorCode = "WEAK_PASSWORD"
    public static let underage: ErrorCode = "UNDERAGE"
    public static let legalVersionOutdated: ErrorCode = "LEGAL_VERSION_OUTDATED"
    public static let invalidOrExpiredCode: ErrorCode = "INVALID_OR_EXPIRED_CODE"
    public static let reauthenticationRequired: ErrorCode = "REAUTHENTICATION_REQUIRED"
    public static let unauthenticated: ErrorCode = "UNAUTHENTICATED"
    public static let invalidCredentials: ErrorCode = "INVALID_CREDENTIALS"
    public static let invalidRefreshToken: ErrorCode = "INVALID_REFRESH_TOKEN"
    public static let forbidden: ErrorCode = "FORBIDDEN"
    public static let emailNotVerified: ErrorCode = "EMAIL_NOT_VERIFIED"
    public static let accountDisabled: ErrorCode = "ACCOUNT_DISABLED"
    public static let reauthenticationFailed: ErrorCode = "REAUTHENTICATION_FAILED"
    public static let notFound: ErrorCode = "NOT_FOUND"
    public static let soleProviderOwner: ErrorCode = "SOLE_PROVIDER_OWNER"
    public static let noPasswordIdentity: ErrorCode = "NO_PASSWORD_IDENTITY"
    public static let passwordReauthRequired: ErrorCode = "PASSWORD_REAUTH_REQUIRED"
    public static let tooManyRequests: ErrorCode = "TOO_MANY_REQUESTS"
    public static let codeCooldown: ErrorCode = "CODE_COOLDOWN"
    public static let internalError: ErrorCode = "INTERNAL_ERROR"
    public static let serverBusy: ErrorCode = "SERVER_BUSY"

    // Doc 13 part 2 (Google, Apple)
    public static let invalidSocialToken: ErrorCode = "INVALID_SOCIAL_TOKEN"
    public static let invalidSignupToken: ErrorCode = "INVALID_SIGNUP_TOKEN"
    public static let socialEmailMissing: ErrorCode = "SOCIAL_EMAIL_MISSING"
    public static let accountExistsUnverified: ErrorCode = "ACCOUNT_EXISTS_UNVERIFIED"
    public static let accountExists: ErrorCode = "ACCOUNT_EXISTS"
    public static let identityInUse: ErrorCode = "IDENTITY_IN_USE"
    public static let methodAlreadyLinked: ErrorCode = "METHOD_ALREADY_LINKED"
    public static let lastLoginMethod: ErrorCode = "LAST_LOGIN_METHOD"
    public static let passwordNotUnlinkable: ErrorCode = "PASSWORD_NOT_UNLINKABLE"
    public static let providerNotConfigured: ErrorCode = "PROVIDER_NOT_CONFIGURED"
    public static let sessionNotFound: ErrorCode = "SESSION_NOT_FOUND"

    // Doc 17 (users)
    public static let invalidPhone: ErrorCode = "INVALID_PHONE"
    public static let homeLocationIncomplete: ErrorCode = "HOME_LOCATION_INCOMPLETE"
    public static let unknownCity: ErrorCode = "UNKNOWN_CITY"
    public static let unknownDistrict: ErrorCode = "UNKNOWN_DISTRICT"
    public static let unknownNeighborhood: ErrorCode = "UNKNOWN_NEIGHBORHOOD"
    public static let unknownBranch: ErrorCode = "UNKNOWN_BRANCH"
    public static let interestsForUsersOnly: ErrorCode = "INTERESTS_FOR_USERS_ONLY"
    public static let courseNotFound: ErrorCode = "COURSE_NOT_FOUND"
    public static let savedCoursesLimit: ErrorCode = "SAVED_COURSES_LIMIT"

    // Doc 15 / 16
    public static let noProvider: ErrorCode = "NO_PROVIDER"
    public static let staleVersion: ErrorCode = "STALE_VERSION"
    public static let versionRequired: ErrorCode = "VERSION_REQUIRED"
}

/// One field problem, if the API ever sends `fieldErrors`. Only the field name and code are kept.
public struct FieldError: Decodable, Sendable, Equatable {
    public let field: String
    public let code: String?

    public init(field: String, code: String? = nil) {
        self.field = field
        self.code = code
    }
}

/// A non-2xx answer from the API.
public struct ServerError: Sendable, Equatable {
    public let status: Int
    public let code: ErrorCode
    public let fieldErrors: [FieldError]
    /// Seconds from `Retry-After` (429), when the header is a number.
    public let retryAfter: Int?

    public init(status: Int, code: ErrorCode, fieldErrors: [FieldError] = [], retryAfter: Int? = nil) {
        self.status = status
        self.code = code
        self.fieldErrors = fieldErrors
        self.retryAfter = retryAfter
    }

    /// The API sends `{code, message}` today (`ApiError` record); `status` and `fieldErrors` are read when present.
    /// `message` is deliberately not decoded: the app never shows server text.
    private struct Body: Decodable {
        let status: Int?
        let code: String?
        let fieldErrors: [FieldError]?
    }

    static func from(status: Int, data: Data, retryAfterHeader: String?) -> ServerError {
        let body = try? JSONDecoder().decode(Body.self, from: data)
        let code = body?.code.flatMap { $0.isEmpty ? nil : ErrorCode(rawValue: $0) } ?? .unknown
        let retryAfter = retryAfterHeader.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return ServerError(status: status, code: code, fieldErrors: body?.fieldErrors ?? [], retryAfter: retryAfter)
    }
}

/// Why the network call itself failed (no answer from the API).
public enum NetworkFailure: Sendable, Equatable {
    case offline
    case timedOut
    case insecureConnection
    case other
}

/// Every error `APIClient` throws (besides `CancellationError`).
public enum APIError: Error, Sendable, Equatable {
    /// The API answered with an error status.
    case server(ServerError)
    /// No answer.
    case network(NetworkFailure)
    /// The answer could not be decoded.
    case decoding
    /// The answer was not HTTP.
    case invalidResponse
    /// No session (never signed in, signed out, or the refresh token was refused).
    case notSignedIn

    public var serverError: ServerError? {
        if case .server(let error) = self { return error }
        return nil
    }

    public var code: ErrorCode? { serverError?.code }
    public var status: Int? { serverError?.status }

    /// 409 `STALE_VERSION` on a `PUT` with a `version`: someone else changed it, reload (doc 15 / 16).
    public var isVersionConflict: Bool { status == 409 && code == .staleVersion }
}
