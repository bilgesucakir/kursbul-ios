import KursbulKit
import SwiftUI

enum PanelPageID: String, Hashable, CaseIterable, Identifiable {
    case courses, applications, messages, students, dues, equipment, info, locations, team, membership, stats, activity, settings

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .courses: "panel.group.courses"
        case .applications: "panel.tab.applications"
        case .messages: "tab.messages"
        case .info: "kurum.info"
        case .locations: "kurum.locations"
        case .team: "kurum.team"
        case .membership: "kurum.membership"
        case .settings: "kurum.settings"
        case .stats: "kurum.stats"
        case .students: "kurum.students"
        case .dues: "kurum.dues"
        case .equipment: "kurum.equipment"
        case .activity: "kurum.activity"
        }
    }

    var systemImage: String {
        switch self {
        case .courses: "books.vertical"
        case .applications: "tray.full"
        case .messages: "bubble.left.and.bubble.right"
        case .info: "info.circle"
        case .locations: "mappin.and.ellipse"
        case .team: "person.2"
        case .membership: "checkmark.seal"
        case .settings: "gearshape"
        case .stats: "chart.bar"
        case .students: "person.2.crop.square.stack"
        case .dues: "turkishlirasign.circle"
        case .equipment: "shippingbox"
        case .activity: "clock.arrow.circlepath"
        }
    }
}

/// Where a link in the panel leads.
enum PanelRoute: Hashable {
    case page(PanelPageID)
    case applications(ApplicationStatus?)
    case course(UUID)
    case courseApplications(UUID)
    case application(UUID)
    case thread(UUID)
}

struct PanelRouteView: View {
    let route: PanelRoute
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel

    var body: some View {
        switch route {
        case .page(.courses): CoursesPage(provider: provider)
        case .page(.applications): ApplicationsPage(provider: provider, initialStatus: nil)
        case .applications(let status): ApplicationsPage(provider: provider, initialStatus: status)
        case .page(.messages): MessagesPage(provider: provider)
        case .page(.info): ProviderInfoPage(provider: provider)
        case .page(.locations): LocationsPage(provider: provider)
        case .page(.team): TeamPage(provider: provider)
        case .page(.membership): MembershipPage(provider: provider)
        case .page(.settings): SettingsPage(provider: provider)
        case .page(.stats): StatsPage(provider: provider)
        case .page(.students): StudentsPage(provider: provider)
        case .page(.dues): KurumDuesPage(provider: provider)
        case .page(.equipment): EquipmentPage(provider: provider)
        case .page(.activity): ActivityPage(provider: provider)
        case .course(let id): CourseDetailPage(provider: provider, courseId: id, api: appModel.api)
        case .courseApplications(let id): CourseApplicationsPage(provider: provider, courseId: id, api: appModel.api)
        case .application(let id): ApplicationDetailPage(provider: provider, applicationId: id, api: appModel.api)
        case .thread(let id): ThreadScreen(provider: provider, threadId: id, api: appModel.api)
        }
    }
}

extension PanelDestination {
    var route: PanelRoute {
        switch self {
        case .applications(let status): .applications(status.flatMap(ApplicationStatus.init(rawValue:)))
        case .messages: .page(.messages)
        case .course(let id): .course(id)
        case .courses: .page(.courses)
        case .locations: .page(.locations)
        case .membership: .page(.membership)
        }
    }
}

// MARK: Kurslar

struct CoursesPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var status: CourseStatus?
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        let selected = status
        List {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.courseCounts(id)) }) { counts in
                Picker("courses.status", selection: $status) {
                    Text("courses.filter.all \(counts.total)").tag(CourseStatus?.none)
                    ForEach([CourseStatus.draft, .published, .archived], id: \.self) { item in
                        Text("courses.filter.status \(String(localized: item.label)) \(counts.byStatus[item.rawValue] ?? 0)").tag(CourseStatus?.some(item))
                    }
                }
                .pickerStyle(.menu)
                .font(KursbulFont.body)
            }
            Section {
                PagedRows(fetch: { page in try await api.send(ProviderPagesAPI.courses(id, status: selected, page: page)) }) { course in
                    NavigationLink(value: PanelRoute.course(course.id)) { CourseRowView(course: course) }
                }
            }
            .id("\(selected?.rawValue ?? "all")-\(reload)")
        }
        .navigationTitle("panel.group.courses")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { CourseFormView(provider: provider, courseId: nil) } label: { Label("course.new", systemImage: "plus") }
            }
        }
        .refreshable { reload += 1 }
        .reloadOnReturn($reload)
    }
}

extension CourseStatus {
    var label: LocalizedStringResource {
        switch self {
        case .draft: "status.course.draft"
        case .published: "status.course.published"
        case .archived: "status.course.archived"
        case .unknown: "status.unknown"
        }
    }
}

struct CourseRowView: View {
    let course: CourseRow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(course.name).font(KursbulFont.body.bold())
            HStack {
                Text(course.status.label)
                Text(course.acceptingApplications ? "courses.accepting" : "courses.notAccepting")
            }
            .font(KursbulFont.body).foregroundStyle(.secondary)
            if let price { Text(price).font(KursbulFont.body) }
            if course.onAdminHold == true { Text("courses.hold").font(KursbulFont.body).foregroundStyle(.red) }
            if let new = course.newApplicationCount, new > 0 { Text("fact.newApplications \(new)").font(KursbulFont.body).foregroundStyle(.tint) }
        }
        .frame(minHeight: KursbulSpacing.tapTarget, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var price: String? {
        if course.free == true { return String(localized: "courses.free") }
        guard let amount = course.hasActiveDiscount == true ? course.discountedPriceAmount ?? course.priceAmount : course.priceAmount else { return nil }
        let money = amount.formatted(.currency(code: course.currency ?? "TRY"))
        guard let period = course.billingPeriod else { return money }
        return "\(money) · \(localizedValue("billing." + period))"
    }
}

// MARK: Başvurular

struct ApplicationsPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var status: ApplicationStatus?
    @State private var unseenOnly = false
    @State private var reload = 0

    init(provider: ProviderSummary, initialStatus: ApplicationStatus?) {
        self.provider = provider
        _status = State(initialValue: initialStatus)
    }

    var body: some View {
        let api = appModel.api
        let id = provider.id
        let selected = status
        let unseen = unseenOnly
        List {
            Section {
                Picker("apps.status", selection: $status) {
                    Text("apps.filter.all").tag(ApplicationStatus?.none)
                    ForEach(ApplicationStatus.allCases.filter { $0 != .unknown }, id: \.self) { item in
                        Text(item.label).tag(ApplicationStatus?.some(item))
                    }
                }
                .pickerStyle(.menu)
                .font(KursbulFont.body)
                Toggle("apps.unseenOnly", isOn: $unseenOnly).font(KursbulFont.body)
            }
            Section {
                PagedRows(fetch: { page in
                    try await api.send(ProviderPagesAPI.applications(id, status: selected, unseenOnly: unseen, page: page))
                }) { application in
                    NavigationLink(value: PanelRoute.application(application.id)) { ApplicationRowView(application: application) }
                }
            }
            .id("\(selected?.rawValue ?? "all")-\(unseen)-\(reload)")
        }
        .navigationTitle("panel.tab.applications")
        .refreshable { reload += 1 }
        .reloadOnReturn($reload)
    }
}

extension ApplicationStatus {
    var label: LocalizedStringKey { LocalizedStringKey("status.app." + rawValue) }
}

struct ApplicationRowView: View {
    let application: ApplicationRow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if application.unseen {
                    Circle().fill(.tint).frame(width: 8, height: 8).accessibilityHidden(true)
                }
                Text("\(application.applicantFirstName) \(application.applicantLastName)").font(KursbulFont.body.bold())
            }
            Text(application.courseName).font(KursbulFont.body)
            HStack {
                Text(application.status.label)
                if let age = application.applicantAge { Text("apps.age \(age)") }
                Text(shortDate(application.submittedAt))
            }
            .font(KursbulFont.body).foregroundStyle(.secondary)
        }
        .frame(minHeight: KursbulSpacing.tapTarget, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Mesajlar

struct MessagesPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        List {
            PagedRows(fetch: { page in try await api.send(ProviderPagesAPI.conversations(id, page: page)) }) { row in
                NavigationLink(value: PanelRoute.thread(row.id)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(row.userFirstName) \(row.userLastName)").font(KursbulFont.body.bold())
                    if let course = row.courseName { Text(course).font(KursbulFont.body).foregroundStyle(.secondary) }
                    if let preview = row.lastMessage?.preview { Text(preview).font(KursbulFont.body).lineLimit(2) }
                    HStack {
                        if row.unreadCount > 0 { Text("messages.unread \(row.unreadCount)").foregroundStyle(.tint) }
                        if row.blockedByMe == true { Text("messages.blocked") }
                        Text(shortDate(row.lastMessageAt))
                    }
                    .font(KursbulFont.body).foregroundStyle(.secondary)
                }
                .frame(minHeight: KursbulSpacing.tapTarget, alignment: .leading)
                .accessibilityElement(children: .combine)
                }
            }
            .id(reload)
        }
        .navigationTitle("tab.messages")
        .refreshable { reload += 1 }
        .reloadOnReturn($reload)
    }
}
