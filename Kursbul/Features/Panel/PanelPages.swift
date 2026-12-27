import KursbulKit
import SwiftUI

enum PanelPageID: String, Hashable, CaseIterable, Identifiable {
    case courses, applications, messages, students, dues, equipment, info, locations, team, membership, stats, activity, settings

    var id: String { rawValue }

    /// The landing's two groups, in the order of the web panel menu.
    static let manage: [PanelPageID] = [.courses, .students, .dues, .equipment, .applications, .messages, .stats, .membership]
    static let kurum: [PanelPageID] = [.info, .locations, .team, .settings, .activity]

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
        KursbulList {
            Section {
                Picker("courses.status", selection: $status) {
                    Text("apps.filter.all").tag(CourseStatus?.none)
                    ForEach([CourseStatus.published, .draft, .archived], id: \.self) { item in
                        Text(item.label).tag(CourseStatus?.some(item))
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

/// Whole amounts without kuruş ("₺900"), as on the course cards.
func shortMoney(_ amount: Double, _ currency: String?) -> String {
    amount.formatted(.currency(code: currency ?? "TRY").precision(.fractionLength(amount == amount.rounded() ? 0 : 2)))
}

/// "Ayşe Örnek (12)", as in the web tables.
func nameWithAge(_ name: String, _ age: Int?) -> String {
    age.map { "\(name) (\($0))" } ?? name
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
        TitledRow(course.name, price) {
            HStack {
                course.status.statusLabel
                if course.status == .published && !course.acceptingApplications {
                    StatusLabel(text: String(localized: "courses.notAccepting"), tone: .neutral)
                }
                if course.onAdminHold == true { StatusLabel(text: String(localized: "courses.hold"), tone: .bad) }
                if let new = course.newApplicationCount, new > 0 { TintLabel(text: String(localized: "fact.newApplications \(new)")) }
            }
        }
        .padding(.vertical, KursbulSpacing.s1)
        .accessibilityElement(children: .combine)
    }

    private var price: String? {
        if course.free == true { return String(localized: "courses.free") }
        guard let amount = course.hasActiveDiscount == true ? course.discountedPriceAmount ?? course.priceAmount : course.priceAmount else { return nil }
        let money = shortMoney(amount, course.currency)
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
        KursbulList {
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
        HStack(alignment: .firstTextBaseline, spacing: KursbulSpacing.s2) {
            // Not opened yet (web Başvurular).
            if application.unseen {
                Circle().fill(KursbulColor.error).frame(width: 9, height: 9).accessibilityLabel(Text("notif.unread"))
            }
            TitledRow(nameWithAge("\(application.applicantFirstName) \(application.applicantLastName)", application.applicantAge), application.courseName) {
                HStack {
                    application.status.statusLabel
                    Spacer()
                    Text(shortDate(application.submittedAt)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
            }
        }
        .padding(.vertical, KursbulSpacing.s1)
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
        KursbulList {
            PagedRows(fetch: { page in try await api.send(ProviderPagesAPI.conversations(id, page: page)) }) { row in
                NavigationLink(value: PanelRoute.thread(row.id)) {
                    ConversationRowView(name: "\(row.userFirstName) \(row.userLastName)", course: row.courseName, preview: row.lastMessage?.preview,
                                        date: row.lastMessageAt, unread: row.unreadCount, blocked: row.blockedByMe == true)
                }
            }
            .id(reload)
        }
        .navigationTitle("tab.messages")
        .refreshable { reload += 1 }
        .reloadOnReturn($reload)
    }
}
