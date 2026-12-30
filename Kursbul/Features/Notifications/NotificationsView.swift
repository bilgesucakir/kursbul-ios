import KursbulKit
import SwiftUI

// Bildirimler: the in-app inbox (web `NotificationsView`, API doc 20). The same screen on both sides: a tab on the
// Kurum side, behind the bell on the user side. Titles are not in the payload (doc 20), so a row says what kind of
// thing happened and opens it by id.

/// Where a notification leads, read from its payload ids.
enum NotificationTarget: Hashable {
    case application(UUID)
    case conversation(UUID)
    case courseSpace(UUID, UserCourseSpaceView.Tab)
    case course(UUID)
    /// The search with the filters of the weekly list of new courses.
    case search(branchIds: [Int], cityId: Int?, districtId: Int?)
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
        case .newCourseMatch: return weeklySearch ?? uuid("courseId").map { .course($0) }
        case .newAnnouncement: return uuid("courseId").map { .courseSpace($0, .announcements) }
        case .newEvent: return uuid("courseId").map { .courseSpace($0, .events) }
        case .duesReminder: return uuid("courseId").map { .courseSpace($0, .dues) }
        default: return uuid("courseId").map(NotificationTarget.course)
        }
    }
}

extension NotificationResponse {
    /// `searchQuery` holds the names of doc 18: "branchIds=3,7&districtId=12&cityId=34".
    private var weeklySearch: NotificationTarget? {
        guard let query = text("searchQuery") else { return nil }
        var parts = URLComponents()
        parts.percentEncodedQuery = query.contains("%") ? query : query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)
        func value(_ name: String) -> String? { parts.queryItems?.first { $0.name == name }?.value }
        let branches = (value("branchIds") ?? "").split(separator: ",").compactMap { Int($0) }
        guard !branches.isEmpty else { return nil }
        return .search(branchIds: branches, cityId: value("cityId").flatMap { Int($0) }, districtId: value("districtId").flatMap { Int($0) })
    }
}

struct NotificationsView: View {
    /// The screen a notification opens on this side; nil shows the row without a link.
    let destination: (NotificationTarget) -> AnyView?
    @Environment(AppModel.self) private var appModel
    @Environment(UnreadBadge.self) private var badge
    @Environment(\.lively) private var lively
    @State private var token = 0
    @State private var unreadOnly = false
    @State private var runner = ActionRunner()
    @State private var names: [UUID: String] = [:]
    @State private var isBlank = false

    var body: some View {
        KursbulList {
            // `names` is captured here on purpose: read only inside the rows, their arrival would not redraw them.
            // Nothing to choose from while there is no notification at all.
            if !isBlank { tools }
            NotificationDays(unreadOnly: unreadOnly, isBlank: $isBlank, api: appModel.api) { [names] item in row(item, names) }
                .id("\(token)-\(unreadOnly)")
        }
        .pageTitle("tab.notifications")
        .refreshable { token += 1; await badge.refresh(appModel.api) }
        .actionAlert(runner)
        .task { if names.isEmpty { names = await lively ? NotificationNames.load(appModel.api) : NotificationNames.loadPanel(appModel.api) } }
    }

    private var tools: some View {
            Section {
                Picker("notif.show", selection: $unreadOnly) {
                    Text("apps.filter.all").tag(false)
                    Text("notif.unreadShort").tag(true)
                }
                .pickerStyle(.segmented)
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
                .disabled(runner.isBusy || badge.count == 0)
            }
    }

    @ViewBuilder private func row(_ item: NotificationResponse, _ names: [UUID: String]) -> some View {
        let label = NotificationRow(item: item, course: names)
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

/// The course names a notification does not carry: by course and by conversation, from the person's own lists (as on the web).
private enum NotificationNames {
    /// The same for the kurum side, from its own courses and conversations.
    static func loadPanel(_ api: APIClient) async -> [UUID: String] {
        guard let account = try? await api.accountId(), let provider = try? await api.send(ProviderAPI.forAccount(account)).id else { return [:] }
        async let courses = try? api.send(ProviderPagesAPI.courses(provider, status: nil, page: 0, size: 100))
        async let conversations = try? api.send(ProviderPagesAPI.conversations(provider, page: 0, size: 100))
        var names: [UUID: String] = [:]
        for course in await courses?.items ?? [] { names[course.id] = course.name }
        for item in await conversations?.items ?? [] { names[item.id] = item.courseName }
        return names
    }

    static func load(_ api: APIClient) async -> [UUID: String] {
        guard let id = try? await api.accountId() else { return [:] }
        async let courses = try? api.send(AccountApplicationEndpoints.myCourses(accountId: id, page: 0, size: 100))
        async let applications = try? api.send(AccountApplicationEndpoints.list(accountId: id, page: 0, size: 100))
        async let conversations = try? api.send(AccountChatEndpoints.list(accountId: id, page: 0, size: 100))
        var names: [UUID: String] = [:]
        for item in await applications?.items ?? [] { if let course = item.courseId { names[course] = item.courseName } }
        for item in await courses?.items ?? [] { if let course = item.courseId { names[course] = item.courseName } }
        for item in await conversations?.items ?? [] { names[item.id] = item.courseName }
        return names
    }
}

/// The notifications under the day they came; the next page loads at the end.
private struct NotificationDays<Row: View>: View {
    let unreadOnly: Bool
    @Binding var isBlank: Bool
    @ViewBuilder let row: (NotificationResponse) -> Row
    @State private var model: PagedListModel<NotificationResponse>

    init(unreadOnly: Bool, isBlank: Binding<Bool>, api: APIClient, @ViewBuilder row: @escaping (NotificationResponse) -> Row) {
        self.unreadOnly = unreadOnly
        _isBlank = isBlank
        self.row = row
        _model = State(initialValue: PagedListModel { page in
            let id = try await api.accountId()
            return try await api.send(NotificationEndpoints.list(accountId: id, unreadOnly: unreadOnly, page: page, size: 20))
        })
    }

    var body: some View {
        ForEach(DayGroup.groups(model.items, date: \.createdAt)) { day in
            Section {
                ForEach(day.items) { item in
                    row(item).task { if item.id == model.items.last?.id { await model.loadMore() } }
                }
            } header: { SectionHeading(verbatim: day.title) }
        }
        if model.failed || model.isLoading || model.items.isEmpty {
            Section {
                if model.failed {
                    Text("page.failed")
                    Button("action.retry") { Task { await model.loadMore() } }
                } else if model.isLoading {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    Text(unreadOnly ? "notif.emptyUnread" : "notif.empty").foregroundStyle(KursbulColor.muted)
                }
            }
            // Not `.task`: the row is replaced as soon as the load starts, and that would cancel it.
            .onAppear { Task { await model.loadIfNeeded() } }
            .onChange(of: model.isKnownEmpty) { _, empty in isBlank = empty && !unreadOnly }
        }
    }
}

private struct NotificationRow: View {
    let item: NotificationResponse
    let course: [UUID: String]
    @Environment(\.lively) private var lively

    var body: some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            if lively {
                let look = item.look
                ColorSymbol(symbol: look.symbol, color: look.color, size: KursbulSpacing.tapTarget, ink: look.ink)
            } else {
                Image(systemName: item.read ? "bell" : "bell.badge.fill")
                    .foregroundStyle(item.read ? KursbulColor.muted : KursbulColor.primary)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(lively ? item.userSentence : item.panelSentence).font(item.read ? KursbulFont.body : KursbulFont.item).foregroundStyle(KursbulColor.ink)
                if let course = courseName { Text(course).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                if let date = item.createdAt {
                    Text(DayText.clock(date)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
            }
        }
        .frame(minHeight: KursbulSpacing.tapTarget, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint(item.read ? Text("") : Text("notif.unread"))
    }

    /// The sentence of a dues reminder names the course itself.
    private var courseName: String? {
        if lively, item.type == .duesReminder { return nil }
        return item.text("courseName") ?? (item.uuid("conversationId") ?? item.uuid("courseId")).flatMap { course[$0] }
    }
}

extension NotificationResponse {
    /// The colour says what it is about (web `notificationKind`).
    var look: (symbol: String, color: Color, ink: Color) {
        let ended = ["REJECTED", "REMOVED", "WITHDRAWN", "LEFT", "COURSE_UNAVAILABLE"].contains(text("status") ?? "")
        switch type {
        case .newMessage: return ("bubble.left", CourseType.sports.color, KursbulColor.onType)
        case .newAnnouncement: return ("megaphone", CourseType.music.color, KursbulColor.onType)
        case .newEvent: return ("calendar", CourseType.music.color, KursbulColor.onType)
        case .duesReminder: return ("turkishlirasign", CourseType.craftsHobbies.color, KursbulColor.onType)
        case .newCourseMatch: return ("star", CourseType.education.color, KursbulColor.onType)
        case .unknown, nil: return ("bell", KursbulColor.sunk, KursbulColor.ink)
        default:
            return ended ? ("xmark", CourseType.art.color, KursbulColor.onType) : ("doc.text", KursbulColor.action, KursbulColor.onPrimary)
        }
    }

    /// The sentence of the web's list for the user side.
    var userSentence: String {
        let status = text("status") ?? ""
        if type == .duesReminder { return duesSentence ?? enumText(type) }
        if text("kind") == "COURSE_JOIN" { return catalogText("notif.join.\(status)", fallback: enumText(type)) }
        if type == .applicationStatus { return catalogText("notif.app.\(status)", fallback: enumText(type)) }
        return enumText(type)
    }

    /// The sentence of the web's list for the kurum side.
    var panelSentence: String {
        let status = text("status") ?? ""
        if text("kind") == "COURSE_JOIN" { return catalogText("notif.panelJoin.\(status)", fallback: String(localized: "notif.panelJoin.other")) }
        if type == .applicationStatus { return catalogText("notif.panelApp.\(status)", fallback: String(localized: "notif.panelApp.other")) }
        return enumText(type)
    }

    private func number(_ key: String) -> Int? {
        if case .number(let value)? = payload?[key] { return Int(value) }
        return nil
    }

    /// "Piyano aidat ödeme tarihi: 1-5 Aralık", then a reminder on the last day.
    private var duesSentence: String? {
        guard let course = text("courseName") else { return nil }
        if text("kind") == "LAST" { return String(localized: "notif.dues.last \(course)") }
        guard text("kind") == "FIRST", let start = number("startDay"), let end = number("endDay") else { return nil }
        let days = DayText.duesDays(from: start, to: end, periodStart: text("periodStart").flatMap(LocalDate.init(isoString:)))
        return String(localized: "notif.dues.first \(course) \(days)")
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
                .foregroundStyle(.white)
                .accessibilityLabel(Text("tab.notifications"))
                .accessibilityValue(badge.count > 0 ? Text("notif.badge \(badge.count)") : Text(""))
        }
    }
}
