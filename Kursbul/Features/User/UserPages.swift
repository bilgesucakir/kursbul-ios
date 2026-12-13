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
        Form {
            Section { Text(courseName).bold() }
            Section("apply.who") {
                EnumPicker(title: "apply.relationship", selection: $relationship)
                TextField("social.firstName", text: $firstName)
                TextField("social.lastName", text: $lastName)
                DatePicker("social.birthDate", selection: $birthDate.asDate, in: ...Date(), displayedComponents: .date)
                EnumPicker(title: "filter.gender", selection: $gender)
                TextField("apply.phone", text: $phone.orEmpty).keyboardType(.phonePad)
                TextField("filter.grade", text: $grade.asText).keyboardType(.numberPad)
            }
            if minor {
                Section("apply.guardian") {
                    TextField("social.firstName", text: $guardian.firstName)
                    TextField("social.lastName", text: $guardian.lastName)
                    TextField("apply.phone", text: $guardian.phone).keyboardType(.phonePad)
                    EnumPicker(title: "apply.guardianRelationship", selection: $guardian.relationship)
                }
            }
            Section("apply.notes") {
                TextField("apply.notes", text: $notes.orEmpty, axis: .vertical).lineLimit(3...6)
            }
            Section {
                Toggle("apply.sendsHealth", isOn: $sendsHealth)
                if sendsHealth {
                    TextField("apply.height", text: $health.heightCm.asText).keyboardType(.numberPad)
                    TextField("apply.weight", text: $health.weightKg.asText).keyboardType(.decimalPad)
                    Toggle("apply.supportNeeds", isOn: $health.hasSupportNeeds)
                    if health.hasSupportNeeds {
                        TextField("apply.supportNeedsText", text: $health.supportNeedsText.orEmpty, axis: .vertical)
                    }
                    LegalToggle(title: "apply.healthConsent", isOn: $healthConsent, document: versions?.healthConsent)
                }
            } header: { Text("apply.health") } footer: { Text("apply.healthFooter") }
            Section {
                Toggle("apply.warningsAck", isOn: $warningsAcknowledged)
                LegalToggle(title: "social.privacy", isOn: $privacyAccepted, document: versions?.privacy)
                if minor { LegalToggle(title: "apply.guardianConsent", isOn: $guardianAccepted, document: versions?.guardian) }
            }
            Section {
                AsyncButton("apply.submit", runner: runner) { try await submit(minor: minor) }
                    .disabled(!canSubmit(minor: minor))
            }
        }
        .navigationTitle("course.apply")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .task { versions = try? await appModel.api.send(LegalAPI.versions()) }
        .alert("apply.sent", isPresented: $sent) { Button("action.ok") { dismiss() } }
    }

    private func canSubmit(minor: Bool) -> Bool {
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
        List {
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
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.courseName ?? "").bold()
                            if let provider = item.providerName { Text(provider).foregroundStyle(.secondary) }
                            Text(fullName(item.applicantFirstName, item.applicantLastName))
                            HStack {
                                if let status = item.status { Text(status.label) }
                                Text(shortDate(item.submittedAt))
                            }
                            .font(.subheadline).foregroundStyle(.secondary)
                        }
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
            List {
                Section {
                    Text(app.courseName ?? "").bold()
                    if let provider = app.providerId {
                        NavigationLink { PublicProviderPage(providerId: provider) } label: { Text(app.providerName ?? "") }
                    }
                    if let status = app.status { LabeledContent("apps.status") { Text(status.label) } }
                    InfoRow(label: "apps.submitted", value: dateTimeText(app.submittedAt))
                    InfoRow(label: "apps.accepted", value: dateTimeText(app.acceptedAt))
                }
                if let reason = app.rejectionReason {
                    Section("apps.rejection") {
                        Text(enumText(reason))
                        if let note = app.rejectionNote { Text(note) }
                    }
                }
                if let note = app.removalNote { Section("apps.removal") { Text(note) } }
                if let tryout = app.tryout {
                    Section("apps.tryout") {
                        InfoRow(label: "apps.tryoutAt", value: dateTimeText(tryout.at))
                        InfoRow(label: "apps.tryoutPlace", value: tryout.place)
                        if let notes = tryout.notes { Text(notes) }
                    }
                }
                if let applicant = app.applicant {
                    Section("apply.who") {
                        Text(fullName(applicant.firstName, applicant.lastName))
                        InfoRow(label: "social.birthDate", value: dayText(applicant.birthDate))
                        InfoRow(label: "apply.relationship", value: enumText(app.relationship))
                    }
                }
                if let guardian = app.guardian {
                    Section("apply.guardian") {
                        Text(fullName(guardian.firstName, guardian.lastName))
                        InfoRow(label: "apply.phone", value: guardian.phone)
                    }
                }
                if let notes = app.notes { Section("apply.notes") { Text(notes) } }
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
        .navigationBarTitleDisplayMode(.inline)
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
        List {
            Section("myCourses.upcoming") {
                IndexedPagedRows(fetch: { page in
                    let id = try await api.accountId()
                    return try await api.send(AccountCourseSpaceEndpoints.upcomingEvents(accountId: id, page: page, size: 5))
                }) { event in
                    EventRow(event: event)
                }
                .id("events-\(token)")
            }
            Section("tab.myCourses") {
                IndexedPagedRows(fetch: { page in
                    let id = try await api.accountId()
                    return try await api.send(AccountApplicationEndpoints.myCourses(accountId: id, page: page, size: 20))
                }) { course in
                    if let courseId = course.courseId {
                        NavigationLink { UserCourseSpaceView(courseId: courseId, courseName: course.courseName ?? "") } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(course.courseName ?? "").bold()
                                if let provider = course.providerName { Text(provider).foregroundStyle(.secondary) }
                                Text(fullName(course.applicantFirstName, course.applicantLastName)).font(.subheadline)
                            }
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
        VStack(alignment: .leading, spacing: 4) {
            Text(event.title ?? "").bold()
            if let course = event.courseName { Text(course).foregroundStyle(.secondary) }
            Text(dateTimeText(event.startsAt) ?? "").font(.subheadline)
            if let place = event.place { Text(place).font(.subheadline).foregroundStyle(.secondary) }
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
        List {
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
                if item.pinned { Image(systemName: "pin.fill").accessibilityLabel(Text("space.pinned")) }
                Text(item.title ?? "").bold()
            }
            Text(item.body ?? "")
            Text(dateTimeText(item.createdAt) ?? "").font(.caption).foregroundStyle(.secondary)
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
        Form {
            Section {
                TextField("join.code", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                AsyncButton("join.lookup", runner: runner) {
                    let id = try await appModel.api.accountId()
                    course = try await appModel.api.send(AccountCourseJoinEndpoints.lookup(accountId: id, JoinCodeLookupRequest(code: code)))
                }
                .disabled(code.count < 4)
            }
            if let course {
                Section {
                    Text(course.courseName ?? "").bold()
                    if let provider = course.providerName { Text(provider).foregroundStyle(.secondary) }
                }
                Section("join.student") {
                    TextField("social.firstName", text: $student.firstName)
                    TextField("social.lastName", text: $student.lastName)
                    DatePicker("social.birthDate", selection: $student.birthDate.asDate, in: ...Date(), displayedComponents: .date)
                    if course.genderRequired {
                        Picker("filter.gender", selection: $student.gender) {
                            ForEach([APIGender.female, .male], id: \.self) { Text(enumText($0)).tag(APIGender?.some($0)) }
                        }
                    }
                    if course.gradeRequired { TextField("filter.grade", text: $student.grade.asText).keyboardType(.numberPad) }
                }
                if minor {
                    Section("apply.guardian") {
                        TextField("social.firstName", text: $guardian.firstName)
                        TextField("social.lastName", text: $guardian.lastName)
                        TextField("apply.phone", text: $guardian.phone).keyboardType(.phonePad)
                        EnumPicker(title: "apply.guardianRelationship", selection: $guardian.relationship)
                    }
                }
                Section {
                    LegalToggle(title: "social.privacy", isOn: $privacy, document: versions?.privacy)
                    if minor { LegalToggle(title: "apply.guardianConsent", isOn: $guardianOK, document: versions?.guardian) }
                    AsyncButton("join.send", runner: runner) {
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
        List {
            PagedRows(fetch: { page in
                let id = try await api.accountId()
                return try await api.send(AccountCourseJoinEndpoints.list(accountId: id, page: page, size: 20))
            }) { join in
                VStack(alignment: .leading, spacing: 4) {
                    Text(join.courseName ?? "").bold()
                    Text(fullName(join.studentFirstName, join.studentLastName))
                    Text(enumText(join.status)).foregroundStyle(.secondary)
                    if let reason = join.rejectReason { Text(reason).font(.subheadline) }
                    if join.status == .pending {
                        AsyncButton("join.withdraw", role: .destructive, confirm: "join.withdraw.confirm", runner: runner) {
                            let id = try await api.accountId()
                            _ = try await api.send(AccountCourseJoinEndpoints.withdraw(accountId: id, joinId: join.id))
                            token += 1
                        }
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
        List {
            PagedRows(fetch: { page in
                let id = try await api.accountId()
                return try await api.send(AccountChatEndpoints.list(accountId: id, page: page, size: 20))
            }) { row in
                NavigationLink { UserThreadView(conversation: row) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.providerName ?? "").bold()
                        if let course = row.courseName { Text(course).foregroundStyle(.secondary) }
                        if let preview = row.lastMessage?.preview { Text(preview).lineLimit(2) }
                        HStack {
                            if row.unreadCount > 0 { Text("messages.unread \(row.unreadCount)").foregroundStyle(.tint) }
                            if row.blockedByMe { Text("messages.blocked") }
                            Text(shortDate(row.lastMessageAt))
                        }
                        .font(.subheadline).foregroundStyle(.secondary)
                    }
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

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List {
                    if hasOlder { Button("messages.older") { Task { await loadOlder() } } }
                    ForEach(messages) { message in
                        UserMessageBubble(message: message).id(message.id)
                    }
                    if !loaded { ProgressView().frame(maxWidth: .infinity) }
                }
                .listStyle(.plain)
                .onChange(of: messages.last?.id) { _, last in if let last { proxy.scrollTo(last, anchor: .bottom) } }
            }
            Divider()
            if conversation.canSend {
                HStack {
                    TextField("messages.placeholder", text: $draft, axis: .vertical).lineLimit(1...4)
                    Button("action.send") { Task { await send() } }
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || runner.isBusy)
                }
                .padding()
            } else {
                Text(conversation.blockedByMe ? "messages.blocked" : "messages.cannotSend").foregroundStyle(.secondary).padding()
            }
        }
        .navigationTitle(conversation.providerName ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if !conversation.blockedByMe {
                        AsyncButton("messages.block", role: .destructive, confirm: "messages.block.confirm", runner: runner) {
                            let id = try await appModel.api.accountId()
                            conversation = try await appModel.api.send(AccountChatEndpoints.block(accountId: id, conversationId: conversation.id))
                        }
                    }
                    if let provider = conversation.providerId {
                        ReportButton(targetType: .provider, targetId: provider)
                    }
                } label: { Image(systemName: "ellipsis.circle").accessibilityLabel(Text("messages.more")) }
            }
        }
        .actionAlert(runner)
        .task { await loadLatest() }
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
            Text(enumText(message.event?.status ?? .unknown))
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        } else {
            VStack(alignment: message.own ? .trailing : .leading, spacing: 2) {
                if !message.own, let name = message.senderName { Text(name).font(.caption).foregroundStyle(.secondary) }
                Text(message.body ?? "")
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 4).fill(message.own ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.12)))
                Text(dateTimeText(message.createdAt) ?? "").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: message.own ? .trailing : .leading)
            .listRowSeparator(.hidden)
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
        Form {
            TextField("messages.placeholder", text: $body_, axis: .vertical).lineLimit(4...10)
            AsyncButton("action.send", runner: runner) {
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
