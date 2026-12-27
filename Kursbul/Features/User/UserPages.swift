import KursbulKit
import SwiftUI

// The user side pages (web `docs/sides/user.md`, API docs 19, 20, 21, 31): apply, Başvurularım, Kurslarım,
// joining with a code, Kurs alanı and Mesajlar. Plain styling for now.

func isMinor(_ birthDate: LocalDate) -> Bool {
    let today = LocalDate.todayInIstanbul()
    var age = today.year - birthDate.year
    if (today.month, today.day) < (birthDate.month, birthDate.day) { age -= 1 }
    return age < 18
}

// MARK: Apply

/// Başvur (doc 19). Health data stays in this form's memory only and is sent with its own consent (doc 26).
struct ApplicationFormView: View {
    let courseId: UUID
    let courseName: String
    /// Only an education course asks for the grade (the API refuses it elsewhere).
    let asksGrade: Bool
    /// The course's own health warnings; the applicant confirms reading them only when there are any.
    let healthWarnings: String?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var relationship: ApplicantRelationship = .`self`
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var birthDate = LocalDate.today
    @State private var gender: APIGender = .female
    @State private var phone: String?
    @State private var grade: Int?
    @State private var guardian = GuardianRequest(firstName: "", lastName: "", phone: "", relationship: .mother)
    @State private var notes: String?
    @State private var sendsHealth = false
    @State private var health = HealthRequest(hasSupportNeeds: false)
    @State private var healthConsent = false
    @State private var warningsAcknowledged = false
    @State private var privacyAccepted = false
    @State private var guardianAccepted = false
    @State private var versions: LegalVersions?
    @State private var runner = ActionRunner()
    @State private var sent = false

    var body: some View {
        let minor = isMinor(birthDate)
        KursbulForm {
            Section { Text(courseName).font(KursbulFont.item) }
            KursbulSection("apply.who") {
                EnumPicker(title: "apply.relationship", selection: $relationship)
                TextField("social.firstName", text: $firstName)
                TextField("social.lastName", text: $lastName)
                DatePicker("social.birthDate", selection: $birthDate.asDate, in: ...Date(), displayedComponents: .date)
                EnumPicker(title: "filter.gender", selection: $gender)
                TextField("apply.phone", text: $phone.orEmpty).keyboardType(.phonePad)
                if asksGrade { LabeledField("filter.grade") { TextField("", text: $grade.asText).keyboardType(.numberPad) } }
            }
            if minor {
                KursbulSection("apply.guardian") {
                    TextField("social.firstName", text: $guardian.firstName)
                    TextField("social.lastName", text: $guardian.lastName)
                    TextField("apply.phone", text: $guardian.phone).keyboardType(.phonePad)
                    EnumPicker(title: "apply.guardianRelationship", selection: $guardian.relationship)
                }
            }
            Section {
                TextField("apply.notes", text: $notes.orEmpty, axis: .vertical).lineLimit(3...6)
            }
            Section {
                Toggle("apply.sendsHealth", isOn: $sendsHealth)
                if sendsHealth {
                    LabeledField("apply.height") { TextField("", text: $health.heightCm.asText).keyboardType(.numberPad) }
                    LabeledField("apply.weight") { TextField("", text: $health.weightKg.asText).keyboardType(.decimalPad) }
                    Toggle("apply.supportNeeds", isOn: $health.hasSupportNeeds)
                    if health.hasSupportNeeds {
                        TextField("apply.supportNeedsText", text: $health.supportNeedsText.orEmpty, axis: .vertical)
                    }
                    LegalToggle(title: "apply.healthConsent", isOn: $healthConsent, document: versions?.healthConsent)
                }
            } header: { SectionHeading("apply.health") } footer: { Text("apply.healthFooter") }
            if let warnings {
                KursbulSection("course.health") {
                    Text(warnings)
                    Toggle("apply.warningsAck", isOn: $warningsAcknowledged)
                }
            }
            Section {
                LegalToggle(title: "social.privacy", isOn: $privacyAccepted, document: versions?.privacy)
                if minor { LegalToggle(title: "apply.guardianConsent", isOn: $guardianAccepted, document: versions?.guardian) }
            }
            Section {
                AsyncButton("apply.submit", prominent: true, runner: runner) { try await submit(minor: minor) }
                    .disabled(!canSubmit(minor: minor))
            }
        }
        .navigationTitle("course.apply")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .task { versions = try? await appModel.api.send(LegalAPI.versions()) }
        .alert("apply.sent", isPresented: $sent) { Button("action.ok") { dismiss() } }
    }

    private var warnings: String? {
        let text = healthWarnings?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    private func canSubmit(minor: Bool) -> Bool {
        if warnings != nil, !warningsAcknowledged { return false }
        guard !firstName.isEmpty, !lastName.isEmpty, privacyAccepted, versions != nil else { return false }
        if minor, !guardianAccepted || guardian.firstName.isEmpty || guardian.lastName.isEmpty || guardian.phone.isEmpty { return false }
        if sendsHealth, !healthConsent { return false }
        return true
    }

    private func submit(minor: Bool) async throws {
        guard let versions else { return }
        let request = ApplicationRequest(
            courseId: courseId,
            applicant: ApplicantRequest(firstName: firstName, lastName: lastName, birthDate: birthDate, gender: gender,
                                        phone: phone, grade: grade),
            relationship: relationship,
            guardian: minor ? guardian : nil,
            notes: notes,
            health: sendsHealth ? health : nil,
            healthWarningsAcknowledged: warningsAcknowledged ? true : nil,
            consents: ConsentsRequest(
                privacyNoticeVersion: versions.privacy.version,
                guardianConsent: minor ? guardianAccepted : nil,
                healthDataConsent: sendsHealth ? healthConsent : nil,
                healthConsentVersion: sendsHealth ? versions.healthConsent.version : nil,
                guardianVersion: minor ? versions.guardian.version : nil))
        let id = try await appModel.api.accountId()
        _ = try await appModel.api.send(AccountApplicationEndpoints.submit(accountId: id, request))
        health = HealthRequest(hasSupportNeeds: false)
        sent = true
    }
}

// MARK: Başvurularım

struct ApplicationsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var status: ApplicationStatus?
    @State private var token = 0

    var body: some View {
        let api = appModel.api
        let selected = status
        KursbulList {
            Section {
                Picker("apps.status", selection: $status) {
                    Text("apps.filter.all").tag(ApplicationStatus?.none)
                    ForEach(ApplicationStatus.allCases.filter { $0 != .unknown }, id: \.self) { item in
                        Text(item.label).tag(ApplicationStatus?.some(item))
                    }
                }
            }
            Section {
                PagedRows(fetch: { page in
                    let id = try await api.accountId()
                    return try await api.send(AccountApplicationEndpoints.list(accountId: id, status: selected, page: page, size: 20))
                }) { item in
                    NavigationLink { UserApplicationPage(applicationId: item.id) } label: {
                        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
                            LogoSquare(name: item.providerName ?? "")
                            TitledRow(item.courseName ?? "", item.providerName, fullName(item.applicantFirstName, item.applicantLastName)) {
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
                .id("\(selected?.rawValue ?? "all")-\(token)")
            }
        }
        .navigationTitle("tab.myApplications")
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }
}

struct UserApplicationPage: View {
    let applicationId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()
    @State private var token = 0

    var body: some View {
        let api = appModel.api
        let id = applicationId
        LoadingView(fetch: {
            let account = try await api.accountId()
            return try await api.send(AccountApplicationEndpoints.get(accountId: account, applicationId: id))
        }) { app, reload in
            KursbulList {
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
                    InfoRow(label: "apps.submitted", value: dateTimeText(app.submittedAt))
                    InfoRow(label: "apps.accepted", value: dateTimeText(app.acceptedAt))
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
                if let applicant = app.applicant {
                    KursbulSection("apply.who") {
                        Text(fullName(applicant.firstName, applicant.lastName))
                        InfoRow(label: "social.birthDate", value: dayText(applicant.birthDate))
                        InfoRow(label: "apply.relationship", value: enumText(app.relationship))
                    }
                }
                if let guardian = app.guardian {
                    KursbulSection("apply.guardian") {
                        Text(fullName(guardian.firstName, guardian.lastName))
                        InfoRow(label: "apply.phone", value: guardian.phone)
                    }
                }
                if let notes = app.notes { KursbulSection("apply.notes") { Text(notes) } }
                Section {
                    if let conversation = app.conversationId {
                        NavigationLink { UserThreadScreen(conversationId: conversation) } label: { Label("apps.openThread", systemImage: "bubble.left") }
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
        .navigationTitle("apps.detail")
        .actionAlert(runner)
    }
}

// MARK: Kurslarım

struct MyCoursesView: View {
    @Environment(AppModel.self) private var appModel
    @State private var token = 0
    @State private var joining = false

    var body: some View {
        let api = appModel.api
        KursbulList {
            KursbulSection("myCourses.upcoming") {
                IndexedPagedRows(fetch: { page in
                    let id = try await api.accountId()
                    return try await api.send(AccountCourseSpaceEndpoints.upcomingEvents(accountId: id, page: page, size: 5))
                }) { event in
                    EventRow(event: event)
                }
                .id("events-\(token)")
            }
            KursbulSection("tab.myCourses") {
                IndexedPagedRows(fetch: { page in
                    let id = try await api.accountId()
                    return try await api.send(AccountApplicationEndpoints.myCourses(accountId: id, page: page, size: 20))
                }) { course in
                    if let courseId = course.courseId {
                        NavigationLink { UserCourseSpaceView(courseId: courseId, courseName: course.courseName ?? "") } label: {
                            HStack(alignment: .top, spacing: KursbulSpacing.s3) {
                                LogoSquare(name: course.providerName ?? course.courseName ?? "")
                                TitledRow(course.courseName ?? "", course.providerName, fullName(course.applicantFirstName, course.applicantLastName))
                            }
                            .padding(.vertical, KursbulSpacing.s1)
                        }
                    }
                }
                .id("courses-\(token)")
            }
            Section {
                NavigationLink { CourseJoinsView() } label: { Label("join.requests", systemImage: "person.badge.clock") }
            }
        }
        .navigationTitle("tab.myCourses")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { joining = true } label: { Label("join.withCode", systemImage: "number") }
            }
        }
        .sheet(isPresented: $joining) { NavigationStack { JoinWithCodeView() } }
        .refreshable { token += 1 }
    }
}

struct EventRow: View {
    let event: EventResponse

    var body: some View {
        TitledRow(event.title ?? "", event.courseName, event.place) {
            Text(dateTimeText(event.startsAt) ?? "").font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.ink)
        }
    }
}

/// Kurs alanı of a member (doc 20): announcements and events, read marks.
struct UserCourseSpaceView: View {
    let courseId: UUID
    let courseName: String
    @Environment(AppModel.self) private var appModel
    @State private var tab = 0
    @State private var past = false

    var body: some View {
        let api = appModel.api
        let id = courseId
        let showPast = past
        KursbulList {
            Section {
                Picker("space.section", selection: $tab) {
                    Text("space.announcements").tag(0)
                    Text("space.events").tag(1)
                }
                .pickerStyle(.segmented)
                if tab == 1 { Toggle("space.past", isOn: $past) }
                NavigationLink { PublicCoursePage(courseId: courseId) } label: { Text("space.coursePage") }
            }
            if tab == 0 {
                PagedRows(fetch: { page in
                    let account = try await api.accountId()
                    return try await api.send(AccountCourseSpaceEndpoints.listAnnouncements(accountId: account, courseId: id, page: page, size: 20))
                }) { item in
                    AnnouncementRow(item: item)
                        .task {
                            guard let account = try? await api.accountId() else { return }
                            _ = try? await api.send(AccountCourseSpaceEndpoints.markAnnouncementRead(accountId: account, courseId: id, announcementId: item.id))
                        }
                }
            } else {
                PagedRows(fetch: { page in
                    let account = try await api.accountId()
                    return try await api.send(AccountCourseSpaceEndpoints.listEvents(accountId: account, courseId: id, past: showPast, page: page, size: 20))
                }) { event in
                    VStack(alignment: .leading, spacing: 4) {
                        EventRow(event: event)
                        if let text = event.description { Text(text) }
                        if let url = safeURL(event.linkUrl) { Link("space.link", destination: url) }
                    }
                    .task {
                        guard let account = try? await api.accountId() else { return }
                        _ = try? await api.send(AccountCourseSpaceEndpoints.markEventRead(accountId: account, courseId: id, eventId: event.id))
                    }
                }
                .id(showPast)
            }
        }
        .navigationTitle(courseName)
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
    @State private var course: JoinCodeLookupResponse?
    @State private var student = JoinStudentRequest(firstName: "", lastName: "", birthDate: .today)
    @State private var guardian = GuardianRequest(firstName: "", lastName: "", phone: "", relationship: .mother)
    @State private var privacy = false
    @State private var guardianOK = false
    @State private var versions: LegalVersions?
    @State private var runner = ActionRunner()
    @State private var sent = false

    var body: some View {
        let minor = isMinor(student.birthDate)
        KursbulForm {
            Section {
                TextField("join.code", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                AsyncButton("join.lookup", prominent: true, runner: runner) {
                    let id = try await appModel.api.accountId()
                    course = try await appModel.api.send(AccountCourseJoinEndpoints.lookup(accountId: id, JoinCodeLookupRequest(code: code)))
                }
                .disabled(code.count < 4)
            }
            if let course {
                Section { TitledRow(course.courseName ?? "", course.providerName) }
                KursbulSection("join.student") {
                    TextField("social.firstName", text: $student.firstName)
                    TextField("social.lastName", text: $student.lastName)
                    DatePicker("social.birthDate", selection: $student.birthDate.asDate, in: ...Date(), displayedComponents: .date)
                    if course.genderRequired {
                        Picker("filter.gender", selection: $student.gender) {
                            ForEach([APIGender.female, .male], id: \.self) { Text(enumText($0)).tag(APIGender?.some($0)) }
                        }
                    }
                    if course.gradeRequired { LabeledField("filter.grade") { TextField("", text: $student.grade.asText).keyboardType(.numberPad) } }
                }
                if minor {
                    KursbulSection("apply.guardian") {
                        TextField("social.firstName", text: $guardian.firstName)
                        TextField("social.lastName", text: $guardian.lastName)
                        TextField("apply.phone", text: $guardian.phone).keyboardType(.phonePad)
                        EnumPicker(title: "apply.guardianRelationship", selection: $guardian.relationship)
                    }
                }
                Section {
                    LegalToggle(title: "social.privacy", isOn: $privacy, document: versions?.privacy)
                    if minor { LegalToggle(title: "apply.guardianConsent", isOn: $guardianOK, document: versions?.guardian) }
                    AsyncButton("join.send", prominent: true, runner: runner) {
                        guard let versions else { return }
                        let id = try await appModel.api.accountId()
                        _ = try await appModel.api.send(AccountCourseJoinEndpoints.create(accountId: id, CourseJoinRequest(
                            code: code, student: student, guardian: minor ? guardian : nil,
                            consents: ConsentsRequest(privacyNoticeVersion: versions.privacy.version,
                                                      guardianConsent: minor ? guardianOK : nil,
                                                      guardianVersion: minor ? versions.guardian.version : nil))))
                        sent = true
                    }
                    .disabled(!privacy || student.firstName.isEmpty || student.lastName.isEmpty || (minor && !guardianOK))
                }
            }
        }
        .navigationTitle("join.withCode")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .task { versions = try? await appModel.api.send(LegalAPI.versions()) }
        .alert("join.sent", isPresented: $sent) { Button("action.ok") { dismiss() } }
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
        .navigationTitle("join.requests")
        .actionAlert(runner)
        .refreshable { token += 1 }
    }
}

// MARK: Mesajlar

struct MessagesView: View {
    @Environment(AppModel.self) private var appModel
    @State private var token = 0

    var body: some View {
        let api = appModel.api
        KursbulList {
            PagedRows(fetch: { page in
                let id = try await api.accountId()
                return try await api.send(AccountChatEndpoints.list(accountId: id, page: page, size: 20))
            }) { row in
                NavigationLink { UserThreadView(conversation: row) } label: {
                    ConversationRowView(name: row.providerName ?? "", course: row.courseName, preview: row.lastMessage?.preview,
                                        date: row.lastMessageAt, unread: row.unreadCount, blocked: row.blockedByMe)
                }
            }
            .id(token)
        }
        .navigationTitle("tab.messages")
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }
}

/// Opens a thread by id (from a notification or an application).
struct UserThreadScreen: View {
    let conversationId: UUID
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let api = appModel.api
        let id = conversationId
        LoadingView(fetch: {
            let account = try await api.accountId()
            return try await api.send(AccountChatEndpoints.get(accountId: account, conversationId: id))
        }) { conversation, _ in
            UserThreadView(conversation: conversation)
        }
    }
}

struct UserThreadView: View {
    @State var conversation: ConversationResponse
    @Environment(AppModel.self) private var appModel
    @State private var messages: [ChatMessageResponse] = []
    @State private var hasOlder = false
    @State private var draft = ""
    @State private var runner = ActionRunner()
    @State private var loaded = false
    @State private var confirmBlock = false
    @State private var reportedProvider: UUID?

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: KursbulSpacing.s2) { // not lazy: a lazy stack guesses heights and opens above the last message
                        if hasOlder {
                            Button("messages.older") { Task { await loadOlder() } }
                                .font(KursbulFont.button)
                                .frame(minHeight: KursbulSpacing.tapTarget)
                        }
                        ForEach(messages) { message in
                            UserMessageBubble(message: message).id(message.id)
                        }
                        if !loaded { ProgressView().padding() }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, KursbulSpacing.s2)
                }
                .defaultScrollAnchor(.bottom)
                .onChange(of: messages.last?.id) { _, last in if let last { proxy.scrollTo(last, anchor: .bottom) } }
            }
            if conversation.canSend {
                ChatComposer(placeholder: "thread.placeholder", draft: $draft, limit: 2000, isBusy: runner.isBusy) { await send() }
            } else {
                Text(conversation.blockedByMe ? "messages.blocked" : "messages.cannotSend").foregroundStyle(KursbulColor.muted).padding()
            }
        }
        .background(KursbulColor.background)
        .navigationTitle(conversation.providerName ?? "")
        .navyBar()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if !conversation.blockedByMe {
                        Button("messages.block", role: .destructive) { confirmBlock = true }
                    }
                    if let provider = conversation.providerId {
                        Button("report.action", role: .destructive) { reportedProvider = provider }
                    }
                } label: { Image(systemName: "ellipsis").accessibilityLabel(Text("messages.more")) }
            }
        }
        // Dialogs sit outside the menu: one inside it goes away with the menu and never opens.
        .confirmationDialog("messages.block.confirm", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("messages.block", role: .destructive) { Task { await block() } }
            Button("action.cancel", role: .cancel) {}
        }
        .reportAlert($reportedProvider, type: .provider)
        .actionAlert(runner)
        .task { await loadLatest() }
    }

    private func block() async {
        await runner.run {
            let id = try await appModel.api.accountId()
            conversation = try await appModel.api.send(AccountChatEndpoints.block(accountId: id, conversationId: conversation.id))
        }
    }

    private func loadLatest() async {
        let api = appModel.api
        guard let id = try? await api.accountId(),
              let page = try? await api.send(AccountChatEndpoints.messages(accountId: id, conversationId: conversation.id, size: 30))
        else { loaded = true; return }
        messages = page.items ?? []
        hasOlder = page.hasMore
        loaded = true
        _ = try? await api.send(AccountChatEndpoints.markRead(accountId: id, conversationId: conversation.id))
    }

    private func loadOlder() async {
        guard let first = messages.first, let id = try? await appModel.api.accountId(),
              let page = try? await appModel.api.send(AccountChatEndpoints.messages(accountId: id, conversationId: conversation.id, before: first.id, size: 30))
        else { return }
        messages = (page.items ?? []) + messages
        hasOlder = page.hasMore
    }

    private func send() async {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        await runner.run {
            let id = try await appModel.api.accountId()
            let message = try await appModel.api.send(AccountChatEndpoints.send(
                accountId: id, conversationId: conversation.id, SendMessageRequest(body: body)))
            messages.append(message)
            draft = ""
        }
    }
}

struct UserMessageBubble: View {
    let message: ChatMessageResponse

    var body: some View {
        if message.kind == .applicationEvent {
            Text("thread.event \(enumText(message.event?.status ?? .unknown)) \(message.event?.courseName ?? "")")
                .multilineTextAlignment(.center)
                .font(KursbulFont.small).foregroundStyle(KursbulColor.muted).frame(maxWidth: .infinity)
        } else {
            ChatBubble(text: message.body ?? "", own: message.own, sender: message.senderName, date: message.createdAt)
        }
    }
}

/// The first message to a kurum (doc 21).
struct StartConversationView: View {
    let providerId: UUID
    let courseId: UUID?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var body_ = ""
    @State private var runner = ActionRunner()
    @State private var started: UUID?

    var body: some View {
        KursbulForm {
            TextField("thread.placeholder", text: $body_, axis: .vertical).lineLimit(4...10)
            AsyncButton("action.send", prominent: true, runner: runner) {
                let id = try await appModel.api.accountId()
                started = try await appModel.api.send(AccountChatEndpoints.start(
                    accountId: id, StartConversationRequest(providerId: providerId, courseId: courseId, body: body_))).id
            }
            .disabled(body_.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .navigationTitle("course.message")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .navigationDestination(item: $started) { id in UserThreadScreen(conversationId: id) }
    }
}
