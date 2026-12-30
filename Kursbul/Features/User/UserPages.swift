import KursbulKit
import SwiftUI

// The user side pages (web `docs/sides/user.md`, API docs 19, 20, 21, 31): apply, Başvurularım, Kurslarım,
// joining with a code. Başvur is in ApplyView, Kurs alanı in CourseSpace, Mesajlar in MessagesView.

// MARK: Başvurularım

struct ApplicationsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var token = 0
    @State private var applications: [ApplicationSummaryResponse]?
    @State private var failed = false
    @State private var query = OwnListQuery()

    @Environment(\.openSearch) private var openSearch

    var body: some View {
        // A stack, so the page itself stays while the two change places.
        ZStack {
            if applications?.isEmpty == true {
                BlankList("apps.empty", "apps.empty.text") {
                    if let openSearch { FilledButton("apps.find", action: openSearch) }
                } more: { how }
            } else {
                list
            }
        }
        .pageTitle("tab.myApplications")
        .task(id: token) { await load() }
        .refreshable { await load() }
        .reloadOnReturn($token)
    }

    private var how: some View { StepsCard(title: "apps.how", steps: ["apps.how.1", "apps.how.2", "apps.how.3", "apps.how.4"], note: "apps.how.note", isNumbered: true) }

    private var list: some View {
        KursbulList {
            OwnListRows(items: applications, failed: failed, query: $query, empty: "apps.empty", nothingFound: "apps.noMatch", retry: { token += 1 }) { item in
                NavigationLink { UserApplicationPage(applicationId: item.id) } label: {
                    HStack(alignment: .top, spacing: KursbulSpacing.s3) {
                        TypeSquare(type: item.courseType)
                        TitledRow(item.courseName ?? "", item.providerName, item.studentName) {
                            if item.status == .tryoutPending { TryoutLine(applicationId: item.id) }
                            HStack {
                                item.status?.statusLabel
                                Spacer()
                                Text(shortDate(item.submittedAt)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                            }
                        }
                    }
                    .padding(.vertical, KursbulSpacing.s1)
                }
            }
            if applications != nil, !query.isNarrowed { how }
        }
        // The chosen status, as on the web on a phone; a tap takes it away.
        .bandHead(isShown: query.status != nil) {
            if let status = query.status {
                HStack {
                    Button { query.status = nil } label: {
                        HStack(spacing: KursbulSpacing.s2) {
                            Text(status.label)
                            Image(systemName: "xmark").imageScale(.small).accessibilityHidden(true)
                        }
                        .bandPill(on: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text("filter.clear"))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal)
            }
        }
        .ownListTools($query, items: applications) { sort in
            // The rows are applications, so the name that is sorted by says whose it is.
            switch sort {
            case .nameAsc: String(localized: "sort.courseAsc")
            case .nameDesc: String(localized: "sort.courseDesc")
            default: enumText(sort)
            }
        }
    }

    private func load() async {
        let api = appModel.api
        failed = false
        do {
            let id = try await api.accountId()
            applications = try await everyPage { try await api.send(AccountApplicationEndpoints.list(accountId: id, page: $0, size: 100)) }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}

/// When and where the tryout is. The list does not carry it, so the row reads its own application (as on the web).
private struct TryoutLine: View {
    let applicationId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var tryout: ApplicationResponseTryout?

    var body: some View {
        Group {
            if let tryout, let at = dateTimeText(tryout.at) {
                Text("apps.tryoutLine \([at, tryout.place].compactMap { $0 }.joined(separator: ", "))")
                    .font(KursbulFont.smallStrong)
                    .foregroundStyle(KursbulColor.ink)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task {
            guard tryout == nil, let account = try? await appModel.api.accountId() else { return }
            tryout = try? await appModel.api.send(AccountApplicationEndpoints.get(accountId: account, applicationId: applicationId)).tryout
        }
    }
}

struct UserApplicationPage: View {
    let applicationId: UUID
    /// Opened right after sending it.
    var justSent = false
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()
    @State private var messaging = false

    var body: some View {
        let api = appModel.api
        let id = applicationId
        LoadingView(fetch: {
            let account = try await api.accountId()
            return try await api.send(AccountApplicationEndpoints.get(accountId: account, applicationId: id))
        }) { app, reload in
            let history = (app.history ?? []).sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) }
            KursbulList {
                if justSent {
                    Section {
                        VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                            Label("apply.sent", systemImage: "checkmark.circle.fill").font(KursbulFont.item).foregroundStyle(KursbulColor.success)
                            Text("apply.sent.text \(app.providerName ?? "")").font(KursbulFont.small)
                        }
                    }
                }
                Section {
                    VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                        Text(app.courseName ?? "").font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                        app.status?.statusLabel
                    }
                    if let provider = app.providerId {
                        NavigationLink { PublicProviderPage(providerId: provider) } label: {
                            Text(app.providerName ?? "").font(KursbulFont.item).foregroundStyle(KursbulColor.primary)
                        }
                    }
                    if let course = app.courseId { NavigationLink("apps.course") { PublicCoursePage(courseId: course) } }
                    if history.isEmpty {
                        InfoRow(label: "apps.submitted", value: dateTimeText(app.submittedAt))
                        InfoRow(label: "apps.accepted", value: dateTimeText(app.acceptedAt))
                    }
                }
                if let reason = app.rejectionReason {
                    KursbulSection("apps.rejection") {
                        Text(enumText(reason))
                        if let note = app.rejectionNote { Text(note) }
                    }
                }
                if let note = app.removalNote { KursbulSection("apps.removal") { Text(note) } }
                if let tryout = app.tryout {
                    KursbulSection("apps.tryout") {
                        InfoRow(label: "apps.tryoutAt", value: dateTimeText(tryout.at))
                        InfoRow(label: "apps.tryoutPlace", value: tryout.place)
                        if let notes = tryout.notes { Text(notes) }
                    }
                }
                HistorySection(steps: history)
                if let applicant = app.applicant {
                    KursbulSection("apply.step.person") {
                        Text(fullName(applicant.firstName, applicant.lastName))
                        InfoRow(label: "social.birthDate", value: dayText(applicant.birthDate))
                        InfoRow(label: "apply.relationship", value: enumText(app.relationship))
                        InfoRow(label: "detail.gender", value: applicant.gender.map { enumText($0) })
                        InfoRow(label: "filter.grade", value: applicant.grade.map(gradeText))
                        InfoRow(label: "apply.phone", value: applicant.phone)
                    }
                }
                if let guardian = app.guardian {
                    KursbulSection("apply.guardian") {
                        Text(fullName(guardian.firstName, guardian.lastName))
                        InfoRow(label: "apply.phone", value: guardian.phone)
                    }
                }
                if let health = app.health {
                    KursbulSection("apps.health") {
                        InfoRow(label: "apps.height", value: health.heightCm.map { "\($0.formatted(.number.locale(.app))) cm" })
                        InfoRow(label: "apps.weight", value: health.weightKg.map { "\($0.formatted(.number.locale(.app))) kg" })
                        InfoRow(label: "apps.supportNeeds", value: String(localized: health.hasSupportNeeds ? "detail.yes" : "detail.no"))
                        InfoRow(label: "apps.supportText", value: health.supportNeedsText)
                    }
                }
                if let notes = app.notes { KursbulSection("apply.notes") { Text(notes) } }
                Section {
                    if let conversation = app.conversationId {
                        NavigationLink { UserThreadScreen(conversationId: conversation) } label: { Label("apps.openThread", systemImage: "bubble.left") }
                    } else if let provider = app.providerId {
                        MessageButton { messaging = true }
                            .sheet(isPresented: $messaging, onDismiss: { Task { await reload() } }) {
                                NavigationStack {
                                    StartConversationView(providerId: provider, providerName: app.providerName, courseId: app.courseId, courseName: app.courseName)
                                }
                            }
                    }
                    if app.status == .submitted || app.status == .inReview || app.status == .tryoutPending {
                        AsyncButton("apps.withdraw", role: .destructive, confirm: "apps.withdraw.confirm", runner: runner) {
                            let account = try await api.accountId()
                            _ = try await api.send(AccountApplicationEndpoints.withdraw(accountId: account, applicationId: id))
                            await reload()
                        }
                    }
                    if app.status == .accepted {
                        AsyncButton("apps.leave", role: .destructive, confirm: "apps.leave.confirm", runner: runner) {
                            let account = try await api.accountId()
                            _ = try await api.send(AccountApplicationEndpoints.leave(accountId: account, applicationId: id))
                            await reload()
                        }
                    }
                    if app.health != nil {
                        AsyncButton("apps.withdrawHealth", role: .destructive, confirm: "apps.withdrawHealth.confirm", runner: runner) {
                            let account = try await api.accountId()
                            _ = try await api.send(AccountApplicationEndpoints.withdrawHealthConsent(accountId: account, applicationId: id))
                            await reload()
                        }
                    }
                }
            }
        }
        .pageTitle("apps.detail")
        .actionAlert(runner)
    }
}

// MARK: Kurslarım

struct MyCoursesView: View {
    @Environment(AppModel.self) private var appModel
    @State private var token = 0
    @State private var courses: [MyCourseResponse]?
    @State private var failed = false
    @State private var query = OwnListQuery()

    var body: some View {
        ZStack {
            if courses?.isEmpty == true { list } else { list.ownListTools($query, items: courses) }
        }
        .bandHead {
            HStack {
                NavigationLink { JoinWithCodeView() } label: { Label("join.withCode", systemImage: "plus").bandPill(on: true) }
                    .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(.horizontal)
        }
        .pageTitle("tab.myCourses")
        .task(id: token) { await load() }
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }

    private var list: some View {
        let api = appModel.api
        return KursbulList {
            Section {
                OwnListRows(items: courses, failed: failed, query: $query, empty: "myCourses.empty", nothingFound: "search.empty", retry: { token += 1 }) { course in
                    if let courseId = course.courseId {
                        NavigationLink { UserCourseSpaceView(courseId: courseId, courseName: course.courseName ?? "") } label: {
                            HStack(alignment: .top, spacing: KursbulSpacing.s3) {
                                TypeSquare(type: course.courseType)
                                TitledRow(course.courseName ?? "", course.providerName, course.studentName)
                            }
                            .padding(.vertical, KursbulSpacing.s1)
                        }
                    }
                }
            }
            // While searching, only what was searched for.
            if !query.isNarrowed {
                KursbulSection("myCourses.upcoming") {
                    IndexedPagedRows(empty: "space.noUpcoming", fetch: { page in
                        let id = try await api.accountId()
                        return try await api.send(AccountCourseSpaceEndpoints.upcomingEvents(accountId: id, page: page, size: 5))
                    }) { event in
                        EventRow(event: event)
                    }
                    .id("events-\(token)")
                }
                Section {
                    NavigationLink { CourseJoinsView() } label: { MenuLabel("join.requests", symbol: "person.badge.clock", color: CourseType.music.color) }
                }
                if courses != nil {
                    StepsCard(title: "myCourses.space", steps: ["myCourses.space.1", "myCourses.space.2", "myCourses.space.3"], note: "myCourses.space.note", isNumbered: false)
                }
            }
        }
    }

    private func load() async {
        let api = appModel.api
        failed = false
        do {
            let id = try await api.accountId()
            courses = try await everyPage { try await api.send(AccountApplicationEndpoints.myCourses(accountId: id, page: $0, size: 100)) }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}

struct EventRow: View {
    let event: EventResponse
    @Environment(\.lively) private var lively

    var body: some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            if lively, let date = event.startsAt { DateBlock(date: date) }
            TitledRow(event.title ?? "", event.courseName, event.place) {
                Text(dateTimeText(event.startsAt) ?? "").font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.ink)
            }
        }
    }
}

struct AnnouncementRow: View {
    let item: AnnouncementResponse

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if item.pinned { Image(systemName: "pin.fill").font(KursbulFont.small).foregroundStyle(KursbulColor.primary).accessibilityLabel(Text("space.pinned")) }
                Text(item.title ?? "").font(KursbulFont.item)
            }
            Text(item.body ?? "")
            Text(dateTimeText(item.createdAt) ?? "").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
        }
    }
}

// MARK: Join with a code (doc 31)

struct JoinWithCodeView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var codeProblem: LocalizedStringResource?
    @State private var found: JoinCodeLookupResponse?
    @State private var form = ApplyForm()
    @State private var versions: LegalVersions?
    @State private var showsProblems = false
    @State private var answered: [ApplyField: ApplyProblem] = [:]
    @State private var general: LocalizedStringResource?
    @State private var isBusy = false
    @State private var sent = false

    private let today = LocalDate.todayInIstanbul()

    var body: some View {
        KursbulForm {
            if let found { person(found) } else { codeSection }
        }
        .id(found == nil)
        .disabled(isBusy)
        .pageTitle("join.withCode")
        .onChange(of: form) { answered = [:] }
        .alert("join.sent", isPresented: $sent) { Button("action.ok") { dismiss() } }
    }

    private var codeSection: some View {
        Section {
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                TextField("join.inviteCode", text: $code)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .submitLabel(.continue).onSubmit { Task { await lookUp() } }
                    .onChange(of: code) { codeProblem = nil }
                if let codeProblem { Text(codeProblem).font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
            }
            FilledButton("apply.next", isBusy: isBusy) { Task { await lookUp() } }
        }
    }

    @ViewBuilder private func person(_ found: JoinCodeLookupResponse) -> some View {
        let course = ApplyCourse(found)
        let minor = form.isMinor(on: today)
        let shown = problems(course).merging(answered) { own, _ in own }
        Section {
            TitledRow(found.courseName ?? "", found.providerName)
            Button("join.changeCode") { self.found = nil; general = nil }.compactRow()
        }
        KursbulSection("join.student") { PersonFields(form: $form, course: course, problems: shown) }
        if minor { KursbulSection("apply.guardian") { GuardianFields(form: $form, problems: shown) } }
        Section {
            FormField(problem: shown[.privacy]) { LegalToggle(title: "social.privacy", isOn: $form.privacy, document: versions?.privacy) }
            if minor {
                FormField(problem: shown[.guardianConsent]) {
                    LegalToggle(title: "joins.guardianConsent", isOn: $form.guardianConsent, document: versions?.guardian)
                }
            }
            if let general { Text(general).font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
            FilledButton("join.send", isBusy: isBusy) { Task { await send(course) } }
        }
    }

    /// Before the button was pressed: only a chosen birth date, gender or grade that does not fit.
    private func problems(_ course: ApplyCourse) -> [ApplyField: ApplyProblem] {
        form.problems(course, today: today).filter {
            switch $0.key {
            case .birthDate: showsProblems || form.birthDate != nil
            case .gender: showsProblems || form.gender != nil
            case .grade: showsProblems || form.grade != nil
            default: showsProblems
            }
        }
    }

    private func lookUp() async {
        guard !isBusy else { return }
        guard JoinCode.isPossible(code) else { codeProblem = "join.codeShape"; return }
        isBusy = true
        defer { isBusy = false }
        do {
            let id = try await appModel.api.accountId()
            let answer = try await appModel.api.send(AccountCourseJoinEndpoints.lookup(accountId: id, JoinCodeLookupRequest(code: JoinCode.normalized(code))))
            if form.guardianFirstName.isEmpty, let account = try? await appModel.api.send(AccountAPI.account(id)) {
                form.guardianFirstName = account.firstName
                form.guardianLastName = account.lastName
                form.guardianPhone = account.phone ?? ""
            }
            versions = try? await appModel.api.send(LegalAPI.versions())
            showsProblems = false
            found = answer
        } catch {
            codeProblem = text(error)
        }
    }

    private func send(_ course: ApplyCourse) async {
        guard !isBusy else { return }
        general = nil
        showsProblems = true
        guard form.problems(course, today: today).isEmpty else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let texts = if let versions { versions } else { try await appModel.api.send(LegalAPI.versions()) }
            versions = texts
            guard let request = form.joinRequest(code: JoinCode.normalized(code), course: course, versions: texts, today: today) else { return }
            let id = try await appModel.api.accountId()
            _ = try await appModel.api.send(AccountCourseJoinEndpoints.create(accountId: id, request))
            sent = true
        } catch {
            let code = (error as? APIError)?.code?.rawValue ?? ""
            if let field = form.field(forCode: code, minor: form.isMinor(on: today)) {
                answered = [field: .code(code)]
                return
            }
            if code == "LEGAL_VERSION_OUTDATED" {
                versions = try? await appModel.api.send(LegalAPI.versions())
                form.untickConsents()
            }
            general = text(error)
        }
    }

    private func text(_ error: any Error) -> LocalizedStringResource {
        guard let error = error as? APIError else { return "error.generic" }
        return error.code.flatMap { applyCodeText($0.rawValue) } ?? error.message
    }
}

struct CourseJoinsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()
    @State private var token = 0

    var body: some View {
        let api = appModel.api
        KursbulList {
            PagedRows(fetch: { page in
                let id = try await api.accountId()
                return try await api.send(AccountCourseJoinEndpoints.list(accountId: id, page: page, size: 20))
            }) { join in
                TitledRow(join.courseName ?? "", fullName(join.studentFirstName, join.studentLastName), join.rejectReason) {
                    join.status?.statusLabel
                    if join.status == .pending {
                        AsyncButton("join.withdraw", role: .destructive, confirm: "join.withdraw.confirm", runner: runner) {
                            let id = try await api.accountId()
                            _ = try await api.send(AccountCourseJoinEndpoints.withdraw(accountId: id, joinId: join.id))
                            token += 1
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .id(token)
        }
        .pageTitle("join.requests")
        .actionAlert(runner)
        .refreshable { token += 1 }
    }
}
