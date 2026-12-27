import Foundation
import KursbulKit

/// What registers this phone for push. The app uses `FirebasePush`; tests use a fake.
@MainActor
protocol PushMessaging: AnyObject {
    /// False without `GoogleService-Info.plist` in the build: then nothing registers.
    var isConfigured: Bool { get }
    /// Gets the installation id, also again with the same value.
    var onInstallationId: ((String) -> Void)? { get set }
    func register() async
    /// False when it failed (offline).
    func unregister() async -> Bool
}

/// This phone as a push target of the signed-in account (API doc 35; the same behaviour as Android's `PushRegistration`).
///
/// - Signed in (start or sign-in, both sides): the phone registers, and every installation id is sent to the API, which
///   answers the same device for the same id.
/// - Sign-out by the person: the device is deleted first (that needs the session), then the phone unregisters.
///   A session that ended by itself only unregisters. An unregister that failed is tried again at the next signed-out start.
@MainActor
final class PushRegistration {
    private static let registeredKey = "push.registered"
    private static func deviceKey(_ accountId: UUID) -> String { "push.device.\(accountId.uuidString)" }

    private let api: APIClient
    private let messaging: any PushMessaging
    private let store: UserDefaults
    private let signOutLimit: Duration
    private var account: UUID?
    private var upload: Task<Void, Never>?
    /// Register and unregister run one after the other, so a quick sign-out and sign-in ends registered.
    private var last: Task<Void, Never>?

    init(api: APIClient, messaging: any PushMessaging, store: UserDefaults = .standard, signOutLimit: Duration = .seconds(4)) {
        self.api = api
        self.messaging = messaging
        self.store = store
        self.signOutLimit = signOutLimit
        messaging.onInstallationId = { [weak self] id in self?.received(id) }
    }

    func signedIn(_ accountId: UUID) {
        account = accountId
        guard messaging.isConfigured else { return }
        enqueue { [weak self] in
            guard let self, account == accountId else { return }
            store.set(true, forKey: Self.registeredKey)
            await messaging.register()
        }
    }

    /// Before the session ends on purpose. Never fails the sign-out and never holds it longer than the limit.
    func signingOut() async {
        guard messaging.isConfigured, let accountId = account else { return }
        account = nil
        let running = upload
        let key = Self.deviceKey(accountId)
        let work = Task { [api, store] in
            await running?.value
            guard let device = store.string(forKey: key).flatMap(UUID.init(uuidString:)) else { return }
            _ = try? await api.send(DeviceEndpoints.remove(accountId: accountId, deviceId: device))
        }
        let limit = Task { [signOutLimit] in
            guard (try? await Task.sleep(for: signOutLimit)) != nil else { return }
            running?.cancel()
            work.cancel()
        }
        await work.value
        limit.cancel()
        store.removeObject(forKey: key)
        unregister()
    }

    /// Nobody is signed in (any reason, also at start).
    func signedOut() {
        if let accountId = account { store.removeObject(forKey: Self.deviceKey(accountId)) }
        account = nil
        unregister()
    }

    /// For tests: everything started so far has finished.
    func settled() async {
        await last?.value
        await upload?.value
    }

    private func unregister() {
        guard messaging.isConfigured, store.bool(forKey: Self.registeredKey) else { return }
        enqueue { [weak self] in
            guard let self, account == nil, store.bool(forKey: Self.registeredKey) else { return }
            if await messaging.unregister() { store.set(false, forKey: Self.registeredKey) }
        }
    }

    private func received(_ installationId: String) {
        guard let accountId = account else { return }
        let before = upload
        upload = Task { [weak self, api, store] in
            await before?.value
            guard self?.account == accountId, !Task.isCancelled else { return }
            // Offline: the next start sends it again.
            guard let device = try? await api.send(DeviceEndpoints.register(accountId: accountId, DeviceRequest(platform: .ios, token: installationId)))
            else { return }
            store.set(device.id.uuidString, forKey: Self.deviceKey(accountId))
        }
    }

    private func enqueue(_ step: @escaping @MainActor () async -> Void) {
        let before = last
        last = Task {
            await before?.value
            await step()
        }
    }
}
