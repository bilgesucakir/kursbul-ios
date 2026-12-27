import KursbulKit
import SwiftUI

/// A tapped push: its data (API doc 35: `notificationId`, `type`, `side` and the payload fields, all strings) as the
/// notification it stands for, so it opens the same page as its row in Bildirimler. Nil when it is not one of ours.
struct PushTap: Identifiable, Equatable, Sendable {
    let notification: NotificationResponse
    /// Written for the Kurum side.
    let isManager: Bool
    var id: UUID { notification.id }

    init?(userInfo: [AnyHashable: Any]) {
        var data: [String: String] = [:]
        for (key, value) in userInfo {
            if let key = key as? String, let value = value as? String { data[key] = value }
        }
        guard let id = data["notificationId"].flatMap(UUID.init(uuidString:)),
              let type = data["type"], !type.isEmpty else { return nil }
        notification = NotificationResponse(id: id, type: NotificationType(rawValue: type),
                                            payload: data.mapValues(JSONValue.string), read: false)
        isManager = data["side"] == "manager"
    }
}

/// Pushes on their way from iOS to the open side. A tap that started the app waits here until the side is shown.
@MainActor
@Observable
final class PushInbox {
    static let shared = PushInbox()

    var tap: PushTap?
    private(set) var inFront = 0

    func tapped(_ tap: PushTap) { self.tap = tap }
    func arrivedInFront() { inFront += 1 }
    /// Nobody is signed in: an old tap must not open for the next account.
    func forget() { tap = nil }
}

extension View {
    /// Opens the page of a tapped push over this side, and keeps the unread number right when a push arrives in front.
    func opensPushes(manager: Bool, badge: UnreadBadge, destination: @escaping (NotificationTarget) -> AnyView?) -> some View {
        modifier(PushOpener(manager: manager, badge: badge, destination: destination))
    }
}

private struct PushOpener: ViewModifier {
    let manager: Bool
    let badge: UnreadBadge
    let destination: (NotificationTarget) -> AnyView?
    @Environment(AppModel.self) private var appModel
    @State private var inbox = PushInbox.shared
    @State private var shown: PushTap?

    func body(content: Content) -> some View {
        content
            .sheet(item: $shown) { tap in
                PushPage(tap: tap, destination: destination).environment(badge)
            }
            .onChange(of: inbox.tap, initial: true) { _, tap in
                guard let tap else { return }
                inbox.tap = nil
                if tap.isManager == manager { shown = tap }
            }
            .onChange(of: inbox.inFront) { Task { await badge.refresh(appModel.api) } }
    }
}

/// The page of one push, or Bildirimler when it leads nowhere on its own (the weekly list of new courses).
private struct PushPage: View {
    let tap: PushTap
    let destination: (NotificationTarget) -> AnyView?
    @Environment(AppModel.self) private var appModel
    @Environment(UnreadBadge.self) private var badge

    var body: some View {
        NavigationStack {
            Group {
                if let target = tap.notification.target, let page = destination(target) {
                    page
                } else {
                    NotificationsView(destination: destination)
                }
            }
            .toolbar { CloseToolbarItem() }
        }
        .task(id: tap.id) {
            guard let id = try? await appModel.api.accountId() else { return }
            _ = try? await appModel.api.send(NotificationEndpoints.markRead(accountId: id, notificationId: tap.id))
            await badge.refresh(appModel.api)
        }
    }
}
