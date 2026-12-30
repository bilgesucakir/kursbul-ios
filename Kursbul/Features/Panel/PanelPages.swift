import KursbulKit
import SwiftUI

enum PanelPageID: String, Hashable, CaseIterable, Identifiable {
    case courses, applications, messages, students, dues, equipment, info, locations, team, membership, stats, settings, help

    var id: String { rawValue }

    /// The landing's two groups, in the order of the web panel menu.
    static let manage: [PanelPageID] = [.courses, .students, .dues, .equipment, .applications, .messages, .stats, .membership]
    static let kurum: [PanelPageID] = [.info, .locations, .team, .settings, .help]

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
        case .help: "kurum.help"
        case .stats: "kurum.stats"
        case .students: "kurum.students"
        case .dues: "kurum.dues"
        case .equipment: "kurum.equipment"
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
        case .help: "questionmark.circle"
        case .stats: "chart.bar"
        case .students: "person.2.crop.square.stack"
        case .dues: "turkishlirasign.circle"
        case .equipment: "shippingbox"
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
        case .page(.info): ProviderFormView(provider: provider)
        case .page(.help): HelpPage()
        case .page(.locations): LocationsPage(provider: provider)
        case .page(.team): TeamPage(provider: provider)
        case .page(.membership): MembershipPage(provider: provider)
        case .page(.settings): SettingsPage(provider: provider)
        case .page(.stats): StatsPage(provider: provider)
        case .page(.students): StudentsPage(provider: provider)
        case .page(.dues): KurumDuesPage(provider: provider)
        case .page(.equipment): EquipmentPage(provider: provider)
        case .course(let id): CourseDetailPage(provider: provider, courseId: id, api: appModel.api)
        case .courseApplications(let id): ApplicationsPage(provider: provider, courseId: id)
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
    @Environment(PanelPlan.self) private var plan
    @State private var query = CoursesQuery()
    @State private var reload = 0
    @State private var isBlank = false
    @State private var published: Int?
    @State private var opened: CourseShortcut?

    /// The two numbers in a row open the page they count.
    enum CourseShortcut: Hashable { case applications(UUID), members(UUID) }

    var body: some View {
        BlankOr(isBlank: $isBlank, reload: $reload) {
            BlankList("courses.empty.title", "courses.empty.text") {
                NavigationLink { CourseFormView(provider: provider, courseId: nil) } label: { Label("courses.add", systemImage: "plus").foregroundStyle(KursbulColor.action) }
            }
        } content: { list }
            .pageTitle("panel.group.courses")
            .navigationDestination(item: $opened) { shortcut in
                switch shortcut {
                case .applications(let id): ApplicationsPage(provider: provider, courseId: id)
                case .members(let id): CourseMembersView(provider: provider, courseId: id)
                }
            }
    }

    private var list: some View {
        let api = appModel.api
        let id = provider.id
        let q = query
        return KursbulList {
            Section {
                PagedRows(empty: q.isNarrowed ? "list.noMatch" : "page.empty", action: q.isNarrowed ? ("search.clearAll", { query = CoursesQuery(sort: q.sort) }) : nil,
                          isBlank: q.isNarrowed ? nil : $isBlank,
                          fetch: { page in try await api.send(ProviderPagesAPI.courses(id, status: q.status, q: q.text, sort: q.sort, page: page)) }) { course in
                    NavigationLink(value: PanelRoute.course(course.id)) { CourseRowView(course: course, hidesMembers: plan.hides("STUDENT_MANAGEMENT")) { opened = $0 } }
                }
                .id(ListKey(q, reload))
            } header: {
                if let published, let most = PlanRules.limit("MAX_COURSES", in: plan.membership) {
                    Text("courses.planCount \(published) \(most)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted).textCase(nil)
                }
            }
        }
        .task(id: reload) { published = try? await api.send(ProviderPagesAPI.courseCounts(id)).byStatus["PUBLISHED"] ?? 0 }
        .listTools(isFiltered: q.isFiltered, clear: { query.status = nil }, sort: $query.sort, sorts: CourseSort.allCases) {
            FilterPicker(title: "courses.status", selection: $query.status,
                         options: [CourseStatus.published, .draft, .archived].map { ($0, String(localized: $0.label)) })
        }
        .listSearch($query.text, prompt: "courses.search")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { CourseFormView(provider: provider, courseId: nil) } label: { Label("course.new", systemImage: "plus") }
            }
        }
    }
}

/// Whole amounts without kuruş ("₺900"), as on the course cards.
func shortMoney(_ amount: Double, _ currency: String?) -> String {
    amount.formatted(.currency(code: currency ?? "TRY").locale(.app).precision(.fractionLength(amount == amount.rounded() ? 0 : 2)))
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
    let hidesMembers: Bool
    let open: (CoursesPage.CourseShortcut) -> Void

    var body: some View {
        let new = course.newApplicationCount ?? 0
        let joins = hidesMembers ? 0 : course.pendingJoinCount ?? 0
        TitledRow(course.name, kind, course.updatedAt.map { String(localized: "courses.updated \(shortDate($0))") }) {
            WrapLayout {
                course.status.statusLabel
                if course.status == .published && !course.acceptingApplications {
                    StatusLabel(text: String(localized: "courses.notAccepting"), tone: .neutral)
                }
                if course.hasActiveDiscount == true { StatusLabel(text: String(localized: "courses.discounted"), tone: .neutral) }
                if course.onAdminHold == true { StatusLabel(text: String(localized: "courses.hold"), tone: .bad) }
            }
            if course.onAdminHold == true, let note = course.adminHoldNote, !note.isEmpty {
                Text("courses.holdNote \(note)").font(KursbulFont.small).foregroundStyle(KursbulColor.ink)
            }
            if new > 0 || joins > 0 {
                HStack(spacing: KursbulSpacing.s4) {
                    if new > 0 { Button { open(.applications(course.id)) } label: { Text("courses.newApps \(new)") } }
                    if joins > 0 { Button { open(.members(course.id)) } label: { Text("courses.pendingJoins \(joins)") } }
                }
                .font(KursbulFont.button)
                .buttonStyle(.borderless)
                .frame(minHeight: KursbulSpacing.tapTarget)
            }
        }
        .padding(.vertical, KursbulSpacing.s1)
    }

    /// "Spor, Voleybol, Grup"
    private var kind: String {
        [course.type.map { localizedValue("courseType." + $0) }, course.branch?.localName ?? course.customBranchName, course.lessonFormat.map { localizedValue("lessonFormat." + $0) }]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

// MARK: Başvurular

/// Of all courses, or of one.
struct ApplicationsPage: View {
    let provider: ProviderSummary
    private let isOneCourse: Bool
    @Environment(AppModel.self) private var appModel
    @State private var query: ApplicationsQuery
    @State private var courses: [CourseRefResponse] = []
    @State private var reload = 0
    @State private var isBlank = false
    @State private var messaging: ApplicationRow?
    @State private var thread: UUID?

    init(provider: ProviderSummary, initialStatus: ApplicationStatus?) {
        self.provider = provider
        isOneCourse = false
        _query = State(initialValue: ApplicationsQuery(status: initialStatus.map(ApplicationsQuery.Status.one)))
    }

    init(provider: ProviderSummary, courseId: UUID) {
        self.provider = provider
        isOneCourse = true
        _query = State(initialValue: ApplicationsQuery(courseId: courseId))
    }

    var body: some View {
        BlankOr(isBlank: $isBlank, reload: $reload) {
            BlankList("apps.empty.title", "apps.empty.text")
        } content: { list }
            .pageTitle(isOneCourse ? "course.applications" : "panel.tab.applications")
            .navigationDestination(item: $thread) { ThreadScreen(provider: provider, threadId: $0, api: appModel.api) }
            .sheet(item: $messaging) { row in
                MessageApplicantSheet(provider: provider, applicationId: row.id, api: appModel.api) { thread = $0 }
            }
    }

    private var list: some View {
        let api = appModel.api
        let id = provider.id
        let q = query
        let isNarrowed = isOneCourse ? q.status != nil || !q.text.isEmpty : q.isNarrowed
        return KursbulList {
            PagedRows(empty: isNarrowed ? "apps.noMatch" : "page.empty", action: isNarrowed ? ("search.clearAll", { clear(); query.text = "" }) : nil,
                      isBlank: isNarrowed ? nil : $isBlank, fetch: { page in
                try await api.send(ProviderPagesAPI.applications(id, courseId: q.courseId, status: q.apiStatus, unseenOnly: q.status == .new, q: q.text,
                                                                 sort: q.sort, page: page))
            }) { application in
                NavigationLink(value: PanelRoute.application(application.id)) { ApplicationRowView(application: application) { messaging = application } }
            }
            .id(ListKey(q, reload))
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                CourseExportButton(title: "export.applicants", message: "export.kvkk.message.applicants", courses: isOneCourse ? nil : courses, courseId: q.courseId) { course in
                    try await api.send(ProviderExportEndpoints.applicants(providerId: id, courseId: course, acknowledgeKvkk: true))
                }
            }
        }
        .listTools(isFiltered: isOneCourse ? q.status != nil : q.isFiltered, clear: clear, sort: $query.sort, sorts: ApplicationSort.allCases) {
            FilterPicker(title: "apps.status", selection: $query.status, options: ApplicationsQuery.statuses.map { ($0, name($0)) })
            if !isOneCourse {
                FilterPicker(title: "students.course", all: "stats.allCourses", selection: $query.courseId, options: courses.map { ($0.id, $0.name ?? "") })
            }
        }
        .listSearch($query.text, prompt: "apps.search")
        .task { if !isOneCourse, courses.isEmpty { courses = await loadCourseRefs(api, id) } }
    }

    private func clear() {
        query.status = nil
        if !isOneCourse { query.courseId = nil }
    }

    private func name(_ status: ApplicationsQuery.Status) -> String {
        switch status {
        case .new: String(localized: "apps.new")
        case .one(let status): localizedValue("status.app." + status.rawValue)
        }
    }
}

extension ApplicationStatus {
    var label: LocalizedStringKey { LocalizedStringKey("status.app." + rawValue) }
}

struct ApplicationRowView: View {
    let application: ApplicationRow
    let message: () -> Void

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
            .accessibilityElement(children: .combine)
            // The API opens a conversation only while the application is active.
            if ApplicationActions(status: application.status, tryoutRequired: false).message {
                Button(action: message) {
                    Image(systemName: "bubble.left").foregroundStyle(KursbulColor.action)
                        .frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("apps.message"))
            }
        }
        .padding(.vertical, KursbulSpacing.s1)
    }
}

// MARK: Mesajlar

struct MessagesPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var sort = ConversationSort.newest
    @State private var reload = 0
    @State private var isBlank = false

    var body: some View {
        BlankOr(isBlank: $isBlank, reload: $reload) { BlankList("chat.empty.provider") } content: { list }
            .pageTitle("tab.messages")
    }

    private var list: some View {
        let api = appModel.api
        let id = provider.id
        let order = sort
        return KursbulList {
            PagedRows(isBlank: $isBlank, fetch: { page in try await api.send(ProviderPagesAPI.conversations(id, sort: order, page: page)) }) { row in
                NavigationLink(value: PanelRoute.thread(row.id)) {
                    ConversationRowView(name: "\(row.userFirstName) \(row.userLastName)", course: row.courseName, preview: row.lastMessage?.preview,
                                        date: row.lastMessageAt, unread: row.unreadCount, blocked: row.blockedByMe == true)
                }
            }
            .id(ListKey(order, reload))
        }
        .toolbar { ToolbarItem(placement: .topBarLeading) { ListSortMenu(sort: $sort, sorts: ConversationSort.allCases) } }
    }
}
