import Foundation
import KursbulKit
import Observation

/// App-wide state: the session and which side is shown.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case launching
        case signedOut
        /// Looking for (users).
        case userSide(AccountResponse)
        /// Kurum paneli (kurum managers).
        case kurumSide(AccountResponse)
        /// Admin accounts work on the web only.
        case unsupportedAccount
        /// The stored session could not be checked (no connection); the refresh token is kept.
        case offline
    }

    private(set) var phase: Phase = .launching
    let api: APIClient

    @ObservationIgnored private var eventsTask: Task<Void, Never>?

    init(api: APIClient) {
        self.api = api
    }

    static func live() -> AppModel {
        let store = KeychainTokenStore()
        KeychainTokenStore.forgetSessionAfterReinstall(store)
        let api = APIClient(
            baseURL: AppConfig.apiBaseURL,
            transport: URLSessionTransport.makeDefault(),
            tokenStore: store,
            deviceLabel: AppConfig.deviceLabel
        )
        return AppModel(api: api)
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

    /// `GET /accounts/{accountId}`; the account type picks the side.
    /// Step iOS 2 puts the verify-email screen (`emailVerified == false`) and the legal accept screen
    /// (`legalUpdateRequired == true`, doc 26) in front of both sides.
    private func showSide(for accountId: UUID) async throws {
        let account = try await api.send(AccountAPI.account(accountId))
        switch account.accountType {
        case .user: phase = .userSide(account)
        case .providerManager: phase = .kurumSide(account)
        case .admin, .unknown: phase = .unsupportedAccount
        }
    }
}
