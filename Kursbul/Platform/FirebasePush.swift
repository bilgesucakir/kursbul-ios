import FirebaseCore
import FirebaseMessaging
import UIKit
import UserNotifications

/// Firebase Messaging behind `PushMessaging`. Nothing is measured: no Analytics product, no delivery metrics, data collection
/// and auto-init off in Info.plist. The phone registers only when asked.
@MainActor
final class FirebasePush: NSObject, PushMessaging {
    static let shared = FirebasePush()

    private(set) var isConfigured = false
    var onInstallationId: ((String) -> Void)?
    private var tokenWaiters: [CheckedContinuation<Bool, Never>] = []

    /// At launch. Without the git-ignored `GoogleService-Info.plist` the app runs without push.
    func configure() {
        guard !isConfigured, Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else { return }
        FirebaseApp.configure()
        Messaging.messaging().delegate = self
        isConfigured = true
    }

    /// Apple's token first, then Firebase; the installation id arrives in the delegate call.
    func register() async {
        guard isConfigured, await appleToken() else { return }
        await withCheckedContinuation { done in
            Messaging.messaging().register { _ in done.resume() }
        }
    }

    func unregister() async -> Bool {
        guard isConfigured else { return true }
        return await withCheckedContinuation { done in
            Messaging.messaging().unregister { error in done.resume(returning: error == nil) }
        }
    }

    func received(appleToken token: Data) {
        guard isConfigured else { return }
        Messaging.messaging().apnsToken = token
        answer(true)
    }

    func appleTokenFailed() { answer(false) }

    private func appleToken() async -> Bool {
        if Messaging.messaging().apnsToken != nil { return true }
        return await withCheckedContinuation { waiter in
            tokenWaiters.append(waiter)
            guard tokenWaiters.count == 1 else { return }
            UIApplication.shared.registerForRemoteNotifications()
            // iOS may never answer without a connection; a sign-out must not wait behind it.
            Task {
                try? await Task.sleep(for: .seconds(15))
                answer(false)
            }
        }
    }

    private func answer(_ ok: Bool) {
        let waiting = tokenWaiters
        tokenWaiters = []
        waiting.forEach { $0.resume(returning: ok) }
    }
}

extension FirebasePush: MessagingDelegate {
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistration installationId: String?) {
        guard let installationId, !installationId.isEmpty else { return }
        Task { @MainActor in onInstallationId?(installationId) }
    }
}

/// Receives Apple's push token and the pushes themselves.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebasePush.shared.configure()
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        FirebasePush.shared.received(appleToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        FirebasePush.shared.appleTokenFailed()
    }
}

// The completion handler forms: iOS calls them on the main thread and wants the answer there.
extension AppDelegate: UNUserNotificationCenterDelegate {
    /// The person is already in the app: nothing is shown, only the unread number is read again (owner, 2026-12-23).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        MainActor.assumeIsolated { PushInbox.shared.arrivedInFront() }
        completionHandler([])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let tap = PushTap(userInfo: response.notification.request.content.userInfo) {
            MainActor.assumeIsolated { PushInbox.shared.tapped(tap) }
        }
        completionHandler()
    }
}
