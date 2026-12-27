import KursbulKit
import SwiftUI

// Bildirimler: the in-app inbox (web `NotificationsView`, API doc 20). The same screen on both sides: a tab on the
// Kurum side, behind the bell on the user side. Titles are not in the payload (doc 20), so a row says what kind of
// thing happened and opens it by id.

/// Where a notification leads, read from its payload ids.
enum NotificationTarget: Hashable {
    case application(UUID)
    case conversation(UUID)
    case courseSpace(UUID)
    case course(UUID)
}

extension NotificationResponse {
    func uuid(_ key: String) -> UUID? {
        if case .string(let text)? = payload?[key] { return UUID(uuidString: text) }
        return nil
    }

    func text(_ key: String) -> String? {
        if case .string(let text)? = payload?[key] { return text }
        return nil
    }

    var target: NotificationTarget? {
        if let id = uuid("conversationId") { return .conversation(id) }
        if let id = uuid("applicationId") { return .application(id) }
        switch type {
        case .newAnnouncement, .newEvent: return uuid("courseId").map(NotificationTarget.courseSpace)
        default: return uuid("courseId").map(NotificationTarget.course)
        }
    }
}

struct NotificationsView: View {
    /// The screen a notification opens on this side; nil shows the row without a link.
    let destination: (NotificationTarget) -> AnyView?
    @Environment(AppModel.self) private var appModel
    @Environment(UnreadBadge.self) private var badge
    @State private var token = 0
    @State private var unreadOnly = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulList {
            Section {
                Toggle("notif.unreadOnly", isOn: $unreadOnly)
                Button("notif.readAll") {
                    Task {
                        await runner.run {
                            let id = try await appModel.api.accountId()
                            _ = try await appModel.api.send(NotificationEndpoints.markAllRead(accountId: id))
                            token += 1
                            await badge.refresh(appModel.api)
                        }
                    }
                }
                .compactRow()
                .disabled(runner.isBusy)
            }
            Section {
                PagedRows(fetch: { [api = appModel.api, unreadOnly] page in
                    let id = try await api.accountId()
                    return try await api.send(NotificationEndpoints.list(accountId: id, unreadOnly: unreadOnly, page: page, size: 20))
                }) { item in
                    row(item)
                }
                .id("\(token)-\(unreadOnly)")
            }
        }
        .navigationTitle("tab.notifications")
        .refreshable { token += 1; await badge.refresh(appModel.api) }
        .actionAlert(runner)
    }

    @ViewBuilder private func row(_ item: NotificationResponse) -> some View {
        let label = NotificationRow(item: item)
        if let target = item.target, let view = destination(target) {
            NavigationLink {
                view.task { await markRead(item) }
            } label: { label }
        } else {
            Button { Task { await markRead(item) } } label: { label }
                .buttonStyle(.plain)
        }
    }

    private func markRead(_ item: NotificationResponse) async {
        guard !item.read else { return }
        await runner.run {
            let id = try await appModel.api.accountId()
            _ = try await appModel.api.send(NotificationEndpoints.markRead(accountId: id, notificationId: item.id))
            await badge.refresh(appModel.api)
        }
    }
}

private struct NotificationRow: View {
    let item: NotificationResponse

    var body: some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            Image(systemName: item.read ? "bell" : "bell.badge.fill")
                .foregroundStyle(item.read ? KursbulColor.muted : KursbulColor.primary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(enumText(item.type)).font(item.read ? KursbulFont.body : KursbulFont.item).foregroundStyle(KursbulColor.ink)
                if let course = item.text("courseName") { Text(course).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                if let status = item.text("status").flatMap(ApplicationStatus.init(rawValue:)) { status.statusLabel }
                if let date = item.createdAt {
                    Text(date.formatted(date: .abbreviated, time: .shortened)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
            }
        }
        .frame(minHeight: KursbulSpacing.tapTarget, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint(item.read ? Text("") : Text("notif.unread"))
    }
}

/// The unread count for the Bildirimler tab badge and the bell (polled until push exists, doc 20).
@MainActor
@Observable
final class UnreadBadge {
    private(set) var count = 0

    func refresh(_ api: APIClient) async {
        guard let id = try? await api.accountId(),
              let answer = try? await api.send(NotificationEndpoints.unreadCount(accountId: id)) else { return }
        count = answer.unread
    }

    /// Every 60 seconds while the view is on screen.
    func poll(_ api: APIClient) async {
        while !Task.isCancelled {
            await refresh(api)
            try? await Task.sleep(for: .seconds(60))
        }
    }
}

/// The bell in the navigation bar of the user side (there is no Bildirimler tab there).
struct NotificationBell: View {
    let destination: (NotificationTarget) -> AnyView?
    @Environment(UnreadBadge.self) private var badge

    var body: some View {
        NavigationLink {
            NotificationsView(destination: destination)
        } label: {
            Image(systemName: badge.count > 0 ? "bell.badge" : "bell")
                .accessibilityLabel(Text("tab.notifications"))
                .accessibilityValue(badge.count > 0 ? Text("notif.badge \(badge.count)") : Text(""))
        }
    }
}
