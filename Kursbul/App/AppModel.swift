import Foundation
import KursbulKit
import Observation

/// App-wide state: the session and which side is shown.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case launching
        /// Guest: only Ara, no tab bar (owner 2026-12-13); sign-in opens over it.
        case signedOut
        /// Google knows the person but the API has no account yet (`SIGNUP_REQUIRED`).
        case socialSignup(SignupPrefill)
        /// Looking for (users).
        case userSide(AccountResponse)
        /// Kurum paneli (kurum managers).
        case kurumSide(AccountResponse)
        /// Signed in, but the email is not verified yet (doc 13: every other call answers 403).
        case verifyEmail(AccountResponse)
        /// The terms or privacy text changed since the person accepted it (doc 26).
        case legalUpdate(AccountResponse)
        /// Admin accounts work on the web only.
        case unsupportedAccount
        /// The stored session could not be checked (no connection); the refresh token is kept.
        case offline
    }

    private(set) var phase: Phase = .launching {
        didSet {
            switch phase {
            case .signedOut:
                push?.signedOut()
                PushInbox.shared.forget()
                return
            case .userSide(let account), .kurumSide(let account):
                push?.signedIn(account.id)
            default: break
            }
            authPrompt = nil
        }
    }
    /// The sign-in screen shown over the guest tabs, or nil.
    var authPrompt: AuthPrompt?
    let api: APIClient

    enum AuthPrompt: String, Identifiable {
        case signIn, register
        var id: String { rawValue }
    }

    func askToSignIn(_ prompt: AuthPrompt = .signIn) {
        authPrompt = prompt
    }

    /// A guest tried an action that needs an account: a popup explains it, with Giriş yap and Vazgeç.
    enum GuestAction: String, Identifiable {
        case save, apply, message
        var id: String { rawValue }
    }

    var guestAction: GuestAction?

    func askGuest(_ action: GuestAction) {
        guestAction = action
    }

    @ObservationIgnored private var eventsTask: Task<Void, Never>?

    /// Nil in previews and tests, which show no Google button.
    let googleFlow: GoogleSignInFlow?

    /// This phone as a push target; nil in previews and tests.
    @ObservationIgnored private let push: PushRegistration?

    init(api: APIClient, googleFlow: GoogleSignInFlow? = nil, push: PushRegistration? = nil) {
        self.api = api
        self.push = push
        self.googleFlow = googleFlow
    }

    static func live() -> AppModel {
        let store = KeychainTokenStore()
        KeychainTokenStore.forgetSessionAfterReinstall(store)
        let transport = URLSessionTransport.makeDefault()
        let api = APIClient(
            baseURL: AppConfig.apiBaseURL,
            transport: transport,
            tokenStore: store,
            deviceLabel: AppConfig.deviceLabel
        )
        let google = AppConfig.googleOAuth.map { config in
            GoogleSignInFlow(config: config, transport: transport, api: api) { url, scheme in
                try await GoogleWebAuth.authorize(url: url, callbackScheme: scheme)
            }
        }
        return AppModel(api: api, googleFlow: google, push: PushRegistration(api: api, messaging: FirebasePush.shared))
    }

    func showSocialSignup(_ prefill: SignupPrefill) {
        phase = .socialSignup(prefill)
    }

    func cancelSocialSignup() {
        phase = .signedOut
    }

    /// Called once from the scene: listens for sign-out and restores a stored session.
    func start() async {
        if eventsTask == nil {
            let events = api.session.events
            eventsTask = Task { [weak self] in
                for await event in events {
                    if case .signedOut = event { self?.phase = .signedOut }
                }
            }
        }
        await restore()
    }

    func restore() async {
        phase = .launching
        do {
            guard let signedIn = try await api.restoreSession() else {
                phase = .signedOut
                return
            }
            try await showSide(for: signedIn.accountId)
        } catch APIError.network {
            phase = .offline
        } catch {
            phase = .signedOut
        }
    }

    func signOut() async {
        await push?.signingOut()
        await api.signOut()
        phase = .signedOut
    }

    /// After sign-in (step iOS 2 adds the screens that call this).
    func didSignIn(_ account: SignedInAccount) async {
        do {
            try await showSide(for: account.accountId)
        } catch APIError.network {
            phase = .offline
        } catch {
            phase = .signedOut
        }
    }

    /// Reads the account again after the verify-email or legal step and shows what comes next.
    func continueAfterGate() async {
        guard let id = await api.session.account?.accountId else { phase = .signedOut; return }
        do { try await showSide(for: id) } catch APIError.network { phase = .offline } catch { phase = .signedOut }
    }

    /// `GET /accounts/{accountId}`; the verify-email and legal steps come first, then the account type picks the side.
    private func showSide(for accountId: UUID) async throws {
        let account = try await api.send(AccountAPI.account(accountId))
        if !account.emailVerified, account.accountType != .admin {
            phase = .verifyEmail(account)
            return
        }
        if account.legalUpdateRequired, account.accountType != .admin {
            phase = .legalUpdate(account)
            return
        }
        switch account.accountType {
        case .user: phase = .userSide(account)
        case .providerManager: phase = .kurumSide(account)
        case .admin, .unknown: phase = .unsupportedAccount
        }
    }
}
