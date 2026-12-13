import Foundation
import Observation

/// What the sign-in screen shows when sign-in fails. The screen owns the text for each case;
/// the server message is never shown.
public enum SignInFailure: Sendable, Equatable {
    case emailInvalid
    case passwordMissing
    case invalidCredentials
    case emailNotVerified
    case accountDisabled
    case tooManyRequests
    case offline
    /// Google answered 503 `PROVIDER_NOT_CONFIGURED`.
    case googleNotConfigured
    case appleNotConfigured
    /// 409 `ACCOUNT_EXISTS_UNVERIFIED`: an account with this email exists but its email is not verified.
    case accountExistsUnverified
    case googleDenied
    case other
}

/// Sign-in with email + password or Google (iOS step 2). No UI types, so it runs under `swift test`.
@MainActor
@Observable
public final class SignInViewModel {
    public var email = ""
    public var password = ""
    public private(set) var isWorking = false
    public private(set) var failure: SignInFailure?

    /// False when the build has no Google client id: the Google button is hidden.
    public let canUseGoogle: Bool
    public let canUseApple: Bool

    @ObservationIgnored private let signIn: @Sendable (String, String) async throws -> SignedInAccount
    @ObservationIgnored private let google: (@Sendable () async throws -> SocialOutcome)?
    @ObservationIgnored private let apple: (@Sendable (AppleCredential, AppleNonce) async throws -> SocialOutcome)?
    @ObservationIgnored private var appleNonce: AppleNonce?
    @ObservationIgnored private let onSignedIn: @MainActor (SignedInAccount) async -> Void
    @ObservationIgnored private let onSignupRequired: @MainActor (SignupPrefill) -> Void

    public init(
        signIn: @escaping @Sendable (String, String) async throws -> SignedInAccount,
        google: (@Sendable () async throws -> SocialOutcome)? = nil,
        apple: (@Sendable (AppleCredential, AppleNonce) async throws -> SocialOutcome)? = nil,
        onSignedIn: @escaping @MainActor (SignedInAccount) async -> Void,
        onSignupRequired: @escaping @MainActor (SignupPrefill) -> Void = { _ in }
    ) {
        self.signIn = signIn
        self.google = google
        self.apple = apple
        self.canUseGoogle = google != nil
        self.canUseApple = apple != nil
        self.onSignedIn = onSignedIn
        self.onSignupRequired = onSignupRequired
    }

    public convenience init(
        api: APIClient,
        google: GoogleSignInFlow? = nil,
        apple: AppleSignInFlow? = nil,
        onSignedIn: @escaping @MainActor (SignedInAccount) async -> Void,
        onSignupRequired: @escaping @MainActor (SignupPrefill) -> Void = { _ in }
    ) {
        let googleAction: (@Sendable () async throws -> SocialOutcome)? = google.map { flow in
            let action: @Sendable () async throws -> SocialOutcome = { try await flow.run() }
            return action
        }
        let appleAction: (@Sendable (AppleCredential, AppleNonce) async throws -> SocialOutcome)? = apple.map { flow in
            let action: @Sendable (AppleCredential, AppleNonce) async throws -> SocialOutcome = { credential, nonce in
                try await flow.complete(credential, nonce: nonce)
            }
            return action
        }
        self.init(signIn: { email, password in try await api.signIn(email: email, password: password) },
                  google: googleAction,
                  apple: appleAction,
                  onSignedIn: onSignedIn,
                  onSignupRequired: onSignupRequired)
    }

    public var canSubmit: Bool { !isWorking && !email.isEmpty && !password.isEmpty }

    public func submit() async {
        guard !isWorking else { return }
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if FormValidation.checkEmail(trimmed) != nil {
            failure = .emailInvalid
            return
        }
        if password.isEmpty {
            failure = .passwordMissing
            return
        }
        isWorking = true
        failure = nil
        defer { isWorking = false }
        do {
            let account = try await signIn(trimmed, password)
            password = ""
            await onSignedIn(account)
        } catch {
            failure = Self.failure(for: error)
        }
    }

    public func signInWithGoogle() async {
        guard !isWorking, let google else { return }
        isWorking = true
        failure = nil
        defer { isWorking = false }
        do {
            switch try await google() {
            case .signedIn(let account): await onSignedIn(account)
            case .signupRequired(let prefill): onSignupRequired(prefill)
            }
        } catch GoogleOAuthError.cancelled {
            // The person closed the sheet: no message.
        } catch GoogleOAuthError.accessDenied {
            failure = .googleDenied
        } catch {
            failure = Self.failure(for: error)
        }
    }

    /// Call from the Apple button's request step. Returns the hashed nonce to hand to Apple.
    public func prepareApple() -> String {
        let nonce = AppleNonce.make()
        appleNonce = nonce
        failure = nil
        return nonce.hashed
    }

    /// Call from the Apple button's completion step.
    public func finishApple(_ result: Result<AppleCredential, Error>) async {
        guard !isWorking, let apple, let nonce = appleNonce else { return }
        isWorking = true
        defer { isWorking = false }
        appleNonce = nil
        do {
            switch try await apple(try result.get(), nonce) {
            case .signedIn(let account): await onSignedIn(account)
            case .signupRequired(let prefill): onSignupRequired(prefill)
            }
        } catch AppleSignInError.cancelled {
            // The person closed the sheet: no message.
        } catch {
            let mapped = Self.failure(for: error)
            failure = mapped == .googleNotConfigured ? .appleNotConfigured : mapped
        }
    }

    static func failure(for error: Error) -> SignInFailure {
        guard let apiError = error as? APIError else { return .other }
        if case .network = apiError { return .offline }
        switch apiError.code {
        case .some(.invalidCredentials): return .invalidCredentials
        case .some(.emailNotVerified): return .emailNotVerified
        case .some(.accountDisabled): return .accountDisabled
        case .some(.tooManyRequests): return .tooManyRequests
        case .some(.providerNotConfigured): return .googleNotConfigured
        case .some(.accountExistsUnverified): return .accountExistsUnverified
        default: return .other
        }
    }
}
