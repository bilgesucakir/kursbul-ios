import Foundation
import Observation

public enum SocialSignupFailure: Sendable, Equatable {
    case invalid(ValidationIssue)
    case consentsMissing
    /// 400 `INVALID_SIGNUP_TOKEN`: the 10 minutes ran out. Start again.
    case signupExpired
    /// 409 `ACCOUNT_EXISTS` or `IDENTITY_IN_USE`.
    case accountExists
    /// 400 `LEGAL_VERSION_OUTDATED`: the versions were reloaded, send again.
    case legalOutdated
    case offline
    case other
}

/// Finish a Google (later Apple) sign-up: names, birth date, account type and the two consents
/// (`POST /auth/social/complete`, doc 13). The email comes from the sign-up token, never from the form.
@MainActor
@Observable
public final class SocialSignupViewModel {
    public var firstName: String
    public var lastName: String
    public var birthDate: Date
    public var accountType: SignUpAccountType = .user
    public var acceptedTerms = false
    public var acceptedPrivacy = false

    public private(set) var email: String?
    public private(set) var versions: LegalVersions?
    public private(set) var isWorking = false
    public private(set) var failure: SocialSignupFailure?

    @ObservationIgnored private let prefill: SignupPrefill
    @ObservationIgnored private let loadVersions: @Sendable () async throws -> LegalVersions
    @ObservationIgnored private let complete: @Sendable (SocialCompleteRequest) async throws -> SocialSignInResponse
    @ObservationIgnored private let begin: @Sendable (AuthResponse) async throws -> SignedInAccount
    @ObservationIgnored private let deviceLabel: String
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let onSignedIn: @MainActor (SignedInAccount) async -> Void

    public init(
        prefill: SignupPrefill,
        deviceLabel: String,
        now: @escaping @Sendable () -> Date = { Date() },
        loadVersions: @escaping @Sendable () async throws -> LegalVersions,
        complete: @escaping @Sendable (SocialCompleteRequest) async throws -> SocialSignInResponse,
        begin: @escaping @Sendable (AuthResponse) async throws -> SignedInAccount,
        onSignedIn: @escaping @MainActor (SignedInAccount) async -> Void
    ) {
        self.prefill = prefill
        self.email = prefill.email
        self.firstName = prefill.firstName ?? ""
        self.lastName = prefill.lastName ?? ""
        // A neutral start in the picker; the check below rejects under-18 and "never touched" dates.
        self.birthDate = Calendar(identifier: .gregorian).date(byAdding: .year, value: -30, to: now()) ?? now()
        self.deviceLabel = deviceLabel
        self.now = now
        self.loadVersions = loadVersions
        self.complete = complete
        self.begin = begin
        self.onSignedIn = onSignedIn
    }

    public convenience init(prefill: SignupPrefill, api: APIClient, deviceLabel: String,
                            onSignedIn: @escaping @MainActor (SignedInAccount) async -> Void) {
        self.init(prefill: prefill, deviceLabel: deviceLabel,
                  loadVersions: { try await api.send(LegalAPI.versions()) },
                  complete: { try await api.send(AuthAPI.completeSocialSignUp($0)) },
                  begin: { try await api.begin(with: $0) },
                  onSignedIn: onSignedIn)
    }

    /// Loads the current legal versions and links. Safe to call again.
    public func loadLegal() async {
        do {
            versions = try await loadVersions()
        } catch {
            failure = Self.failure(for: error)
        }
    }

    public func submit() async {
        guard !isWorking else { return }
        let first = FormValidation.normalizeName(firstName)
        let last = FormValidation.normalizeName(lastName)
        let today = LocalDate.todayInIstanbul(now: now())
        let birth = LocalDate(birthDate, in: TimeZone(identifier: "Europe/Istanbul") ?? .current)
        if let issue = FormValidation.checkName(first) ?? FormValidation.checkName(last)
            ?? FormValidation.checkBirthDate(birth, today: today) {
            failure = .invalid(issue)
            return
        }
        guard acceptedTerms, acceptedPrivacy else {
            failure = .consentsMissing
            return
        }
        isWorking = true
        failure = nil
        defer { isWorking = false }
        do {
            let current = try await currentVersions()
            let request = SocialCompleteRequest(
                signupToken: prefill.signupToken, birthDate: birth, accountType: accountType,
                acceptedTermsVersion: current.terms.version, acceptedPrivacyVersion: current.privacy.version,
                firstName: first, lastName: last, deviceLabel: deviceLabel)
            switch try await complete(request) {
            case .session(let auth):
                let account = try await begin(auth)
                await onSignedIn(account)
            case .signupRequired, .unknown:
                failure = .other
            }
        } catch {
            if case .some(.legalVersionOutdated) = (error as? APIError)?.code { versions = nil }
            failure = Self.failure(for: error)
        }
    }

    private func currentVersions() async throws -> LegalVersions {
        if let versions { return versions }
        let loaded = try await loadVersions()
        versions = loaded
        return loaded
    }

    static func failure(for error: Error) -> SocialSignupFailure {
        guard let apiError = error as? APIError else { return .other }
        if case .network = apiError { return .offline }
        switch apiError.code {
        case .some(.invalidSignupToken): return .signupExpired
        case .some(.accountExists), .some(.identityInUse): return .accountExists
        case .some(.legalVersionOutdated): return .legalOutdated
        case .some(.underage): return .invalid(.underage)
        default: return .other
        }
    }
}
