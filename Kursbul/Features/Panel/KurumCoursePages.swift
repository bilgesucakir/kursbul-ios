import KursbulKit
import SwiftUI

// Kurum paneli, one course: the course form (doc 16; no photos, owner 2026-12-27), Üyeler with the join code and join
// requests (doc 31), Kurs alanı for staff (doc 20), Yoklama (doc 32) and Aidat (doc 33).

/// Exports carry personal data: the person confirms the KVKK note first (doc 24), then the file opens in the
/// share sheet.
struct KvkkExportButton: View {
    let title: LocalizedStringKey
    let runner: ActionRunner
    let fetch: @MainActor () async throws -> DownloadedFile
    @State private var asking = false
    @State private var confirmed = false

    var body: some View {
        Group {
            if confirmed {
                DownloadButton(title: title, runner: runner, fetch: fetch)
            } else {
                Button { asking = true } label: { Label(title, systemImage: "square.and.arrow.down") }
            }
        }
        .confirmationDialog("export.kvkk.title", isPresented: $asking, titleVisibility: .visible) {
            Button("export.kvkk.accept") { confirmed = true }
            Button("action.cancel", role: .cancel) {}
        } message: {
            Text("export.kvkk.message")
        }
    }
}

/// The links of a course page that lead to its other pages, in the order of the web tabs. New applications and join requests are counted.
struct CourseToolsSection: View {
    let provider: ProviderSummary
    let course: CourseDetail
    @Environment(AppModel.self) private var appModel
    @Environment(PanelPlan.self) private var plan
    @State private var newApplications = 0
    @State private var pendingJoins = 0

    var body: some View {
        let c = course.id
        KursbulSection("course.tools") {
            NavigationLink { CourseFormView(provider: provider, courseId: c) } label: { Label("course.edit", systemImage: "pencil") }
            NavigationLink { CourseCalendarPage(provider: provider, course: course) } label: { Label("course.calendar", systemImage: "calendar") }
            NavigationLink(value: PanelRoute.courseApplications(c)) { Label("course.applications", systemImage: "tray.full").rowCount(newApplications) }
            if !plan.hides("STUDENT_MANAGEMENT") {
                NavigationLink { CourseMembersView(provider: provider, courseId: c, isArchived: course.isArchived) } label: { Label("course.members", systemImage: "person.2").rowCount(pendingJoins) }
            }
            if !plan.hides("ATTENDANCE") {
                NavigationLink { AttendanceListView(provider: provider, courseId: c) } label: { Label("course.attendance", systemImage: "checklist") }
            }
            if !plan.hides("DUES") {
                NavigationLink { CourseDuesView(provider: provider, courseId: c) } label: { Label("course.dues", systemImage: "turkishlirasign.circle") }
            }
            NavigationLink { StaffCourseSpaceView(provider: provider, courseId: c, isArchived: course.isArchived) } label: { Label("course.space", systemImage: "megaphone") }
        }
        // Also after coming back from one of these pages.
        .onAppear { Task { await count() } }
    }

    private func count() async {
        let api = appModel.api, p = provider.id, c = course.id
        async let applications = try? api.send(ProviderPagesAPI.applications(p, courseId: c, status: nil, unseenOnly: true, page: 0, size: 1)).totalElements
        async let joins = try? api.send(ProviderCourseJoinEndpoints.count(providerId: p, courseId: c)).pending
        let (new, waiting) = await (applications, joins)
        newApplications = new ?? newApplications
        pendingJoins = waiting ?? pendingJoins
    }
}

// MARK: Kurs alanı (staff)

struct StaffCourseSpaceView: View {
    let provider: ProviderSummary
    let courseId: UUID
    var isArchived = false
    @Environment(AppModel.self) private var appModel
    @Environment(PanelPlan.self) private var plan
    @State private var tab = 0
    @State private var token = 0
    @State private var runner = ActionRunner()
    @State private var editingAnnouncement: AnnouncementEdit?
    @State private var editingEvent: EventEdit?
    /// Seen by everybody in the course, or not yet.
    @State private var seen: Bool?
    @State private var past: Bool?
    @State private var hasNoAnnouncements = false
    @State private var hasNoUpcoming = false
    @State private var hasNoPast = false

    private var isBlank: Bool { tab == 0 ? hasNoAnnouncements : hasNoUpcoming && hasNoPast }

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        KursbulList {
            if isArchived { Section { Text("space.archived").foregroundStyle(KursbulColor.muted) } }
            if !plan.hides("COURSE_SPACE_EVENTS") {
                Picker("space.section", selection: $tab) {
                    Text("space.announcements").tag(0)
                    Text("space.events").tag(1)
                }
                .pickerStyle(.segmented)
            }
            if isBlank {
                Section { if tab == 0 { BlankText("space.empty.title", "space.empty.text") } else { BlankText("space.noEvents", "space.eventsEmpty.text") } }
            } else if tab == 0 {
                Section { announcements.id("a\(token)\(seen.map(String.init) ?? "")") }
            } else {
                if past != true { KursbulSection("space.upcoming") { events(past: false).id("e\(token)") } }
                if past != false { KursbulSection("space.pastShort") { events(past: true).id("p\(token)") } }
            }
        }
        .onChange(of: token) { (hasNoAnnouncements, hasNoUpcoming, hasNoPast) = (false, false, false) }
        .pageTitle("course.space")
        .toolbar {
            if !isBlank {
                ToolbarItem(placement: .topBarLeading) {
                    if tab == 0 {
                        ListFilterMenu(isFiltered: seen != nil, clear: { seen = nil }) {
                            FilterPicker(title: "space.seen", selection: $seen, options: [(true, String(localized: "space.seen.yes")), (false, String(localized: "space.seen.no"))])
                        }
                    } else {
                        ListFilterMenu(isFiltered: past != nil, clear: { past = nil }) {
                            FilterPicker(title: "space.when", selection: $past, options: [(false, String(localized: "space.upcoming")), (true, String(localized: "space.pastShort"))])
                        }
                    }
                }
            }
            if !isArchived {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        if tab == 0 {
                            editingAnnouncement = AnnouncementEdit(id: nil, request: AnnouncementRequest(title: "", body: ""))
                        } else {
                            editingEvent = EventEdit(id: nil, request: EventRequest(title: "", startsAt: Date()))
                        }
                    } label: { Label("action.add", systemImage: "plus") }
                }
            }
        }
        .refreshable { token += 1 }
        .sheet(item: $editingAnnouncement) { edit in
            NavigationStack {
                AnnouncementForm(edit: edit) { request in
                    if let id = edit.id {
                        _ = try await api.send(ProviderCourseSpaceEndpoints.updateAnnouncement(providerId: p, courseId: c, announcementId: id, request))
                    } else {
                        _ = try await api.send(ProviderCourseSpaceEndpoints.createAnnouncement(providerId: p, courseId: c, request))
                    }
                    token += 1
                }
            }
        }
        .sheet(item: $editingEvent) { edit in
            NavigationStack {
                EventForm(edit: edit) { request in
                    if let id = edit.id {
                        _ = try await api.send(ProviderCourseSpaceEndpoints.updateEvent(providerId: p, courseId: c, eventId: id, request))
                    } else {
                        _ = try await api.send(ProviderCourseSpaceEndpoints.createEvent(providerId: p, courseId: c, request))
                    }
                    token += 1
                }
            }
        }
        .actionAlert(runner)
    }

    private var announcements: some View {
        let api = appModel.api, p = provider.id, c = courseId, wanted = seen
        return PagedRows(empty: wanted == nil ? "page.empty" : "space.seen.none", action: wanted == nil ? nil : ("search.clearAll", { seen = nil }),
                         isBlank: wanted == nil ? $hasNoAnnouncements : nil, fetch: { page in
            guard let wanted else { return try await api.send(ProviderCourseSpaceEndpoints.listAnnouncements(providerId: p, courseId: c, page: page, size: 20)) }
            // The API has no such filter, so every page is read and the filter runs here.
            var all: [AnnouncementResponse] = []
            var next = 0
            while true {
                let answer = try await api.send(ProviderCourseSpaceEndpoints.listAnnouncements(providerId: p, courseId: c, page: next, size: 100))
                all += answer.items
                next += 1
                if next >= answer.totalPages { break }
            }
            let found = all.filter { $0.isSeenByAll == wanted }
            return PagedResponse(items: found, page: 0, size: max(found.count, 1), totalElements: found.count, totalPages: 1)
        }) { item in
            VStack(alignment: .leading) {
                AnnouncementRow(item: item)
                reads(item.readCount, item.audienceCount)
                actions {
                    editingAnnouncement = AnnouncementEdit(id: item.id, request: AnnouncementRequest(title: item.title ?? "", body: item.body ?? "", pinned: item.pinned))
                } delete: {
                    _ = try await api.send(ProviderCourseSpaceEndpoints.deleteAnnouncement(providerId: p, courseId: c, announcementId: item.id))
                }
            }
        }
    }

    /// Upcoming ones soonest first, past ones newest first.
    private func events(past: Bool) -> some View {
        let api = appModel.api, p = provider.id, c = courseId
        return PagedRows(empty: past ? "space.noPast" : "space.noUpcoming", isBlank: past ? $hasNoPast : $hasNoUpcoming, fetch: { page in
            try await api.send(ProviderCourseSpaceEndpoints.listEvents(providerId: p, courseId: c, past: past, page: page, size: 20))
        }) { event in
            VStack(alignment: .leading) {
                EventRow(event: event)
                reads(event.readCount, event.audienceCount)
                actions {
                    editingEvent = EventEdit(id: event.id, request: EventRequest(
                        title: event.title ?? "", startsAt: event.startsAt ?? Date(), endsAt: event.endsAt,
                        place: event.place, description: event.description, linkUrl: event.linkUrl))
                } delete: {
                    _ = try await api.send(ProviderCourseSpaceEndpoints.deleteEvent(providerId: p, courseId: c, eventId: event.id))
                }
            }
        }
    }

    @ViewBuilder private func reads(_ read: Int?, _ all: Int?) -> some View {
        if let read, let all { Text("space.reads \(read) \(all)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
    }

    @ViewBuilder private func actions(edit: @escaping () -> Void, delete: @escaping @MainActor () async throws -> Void) -> some View {
        if !isArchived {
            HStack {
                Button("action.edit", action: edit)
                Spacer()
                AsyncButton("action.delete", role: .destructive, confirm: "space.delete.confirm", runner: runner) {
                    try await delete()
                    token += 1
                }
            }
            .buttonStyle(.borderless)
        }
    }
}

extension AnnouncementResponse {
    /// Everybody in the course has read it.
    var isSeenByAll: Bool { (audienceCount ?? 0) > 0 && (readCount ?? 0) >= (audienceCount ?? 0) }
}

struct AnnouncementEdit: Identifiable {
    let id: UUID?
    var request: AnnouncementRequest
    var key: String { id?.uuidString ?? "new" }
}

struct EventEdit: Identifiable {
    let id: UUID?
    var request: EventRequest
}

private struct AnnouncementForm: View {
    @State var edit: AnnouncementEdit
    let save: @MainActor (AnnouncementRequest) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            TextField("space.title", text: $edit.request.title)
            TextField("space.body", text: $edit.request.body, axis: .vertical).lineLimit(4...12)
            Toggle("space.pinned", isOn: $edit.request.pinned.orFalse)
        }
        .pageTitle("space.announcement")
        .toolbar {
            CloseToolbarItem()
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { if await runner.run({ try await save(edit.request) }) { dismiss() } } }
                    .disabled(edit.request.title.isEmpty || edit.request.body.isEmpty || runner.isBusy)
            }
        }
        .actionAlert(runner)
    }
}

private struct EventForm: View {
    @State var edit: EventEdit
    let save: @MainActor (EventRequest) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            TextField("space.title", text: $edit.request.title)
            DatePicker("space.startsAt", selection: $edit.request.startsAt)
            Toggle("space.hasEnd", isOn: Binding(get: { edit.request.endsAt != nil },
                                                 set: { edit.request.endsAt = $0 ? edit.request.startsAt.addingTimeInterval(3600) : nil }))
            if edit.request.endsAt != nil {
                DatePicker("space.endsAt", selection: Binding(get: { edit.request.endsAt ?? Date() }, set: { edit.request.endsAt = $0 }))
            }
            TextField("space.place", text: $edit.request.place.orEmpty)
            TextField("space.body", text: $edit.request.description.orEmpty, axis: .vertical).lineLimit(3...8)
            TextField("space.linkUrl", text: $edit.request.linkUrl.orEmpty).keyboardType(.URL).textInputAutocapitalization(.never)
        }
        .pageTitle("space.event")
        .toolbar {
            CloseToolbarItem()
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { if await runner.run({ try await save(edit.request) }) { dismiss() } } }
                    .disabled(edit.request.title.isEmpty || runner.isBusy)
            }
        }
        .actionAlert(runner)
    }
}

// MARK: Yoklama

struct AttendanceListView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var token = 0
    @State private var students: [StudentSummaryResponse] = []
    @State private var studentId: UUID?
    @State private var range: DayRange?
    @State private var choosesDays = false
    @State private var isBlank = false
    @State private var runner = ActionRunner()

    var body: some View {
        BlankOr(isBlank: $isBlank, reload: $token) {
            BlankList("att.empty.title", "att.empty.text") { takeLink }
        } content: { list }
            .pageTitle("course.attendance")
            .actionAlert(runner)
    }

    private var takeLink: some View {
        NavigationLink { AttendanceSessionView(provider: provider, courseId: courseId, sessionId: nil) } label: {
            Label("att.take", systemImage: "checklist")
        }
    }

    private var list: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        let student = studentId
        let days = range
        let isFiltered = student != nil || days != nil
        return KursbulList {
            ResourceSection(fetch: { try await api.send(AttendanceEndpoints.summary(providerId: p, courseId: c, studentId: student, from: days?.from, to: days?.to)) }) { counts in
                if let days { ValueRow(label: "att.range", value: days.text) }
                ValueRow(label: "att.sessions", value: "\(counts.sessionCount)")
                ValueRow(label: "att.present", value: "\(counts.presentCount)")
                ValueRow(label: "att.absent", value: "\(counts.absentCount)")
            }
            Section {
                takeLink
                RangeExportButton(title: "att.export") { days, _ in
                    try await api.send(AttendanceExportEndpoints.export(providerId: p, courseId: c, from: days.from, to: days.to, acknowledgeKvkk: true))
                }
            }
            KursbulSection("att.sessions") {
                PagedRows(empty: isFiltered ? "att.empty.filter" : "page.empty", action: isFiltered ? ("search.clearAll", { studentId = nil; range = nil }) : nil,
                          isBlank: isFiltered ? nil : $isBlank,
                          fetch: { page in try await api.send(AttendanceEndpoints.list(providerId: p, courseId: c, studentId: student, from: days?.from, to: days?.to, page: page, size: 20)) }) { session in
                    NavigationLink { AttendanceSessionView(provider: provider, courseId: courseId, sessionId: session.id) } label: {
                        TitledRow(dateTimeText(session.heldAt) ?? dayText(session.heldDate),
                                  session.studentPresent.map { String(localized: $0 ? "att.present" : "att.absent") }
                                      ?? String(localized: "att.counts \(session.presentCount) \(session.absentCount)"),
                                  session.createdByName.map { String(localized: "att.by \($0)") }, session.updatedByName.map { String(localized: "att.editedBy \($0)") })
                    }
                }
            }
        }
        .id("\(token)\(student?.uuidString ?? "")\(days?.text ?? "")")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                ListFilterMenu(isFiltered: isFiltered, clear: { studentId = nil; range = nil }) {
                    FilterPicker(title: "att.student", all: "att.allStudents", selection: $studentId,
                                 options: students.map { ($0.id, fullName($0.firstName, $0.lastName)) })
                    Button("att.range", systemImage: "calendar") { choosesDays = true }
                }
            }
        }
        .sheet(isPresented: $choosesDays) { DayRangeSheet(title: "att.range", range: $range) }
        .task { students = (try? await api.send(StudentEndpoints.list(providerId: p, courseId: c, sort: .nameAsc, size: 100)).items) ?? [] }
    }
}

// MARK: Aidat

struct DuesRecordView: View {
    let provider: ProviderSummary
    let courseId: UUID
    let record: DuesRecordResponse
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Decimal?
    @State private var paidOn = LocalDate.today
    @State private var note: String?
    @State private var reason = ""
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                Text(fullName(record.firstName, record.lastName)).font(KursbulFont.item)
                InfoRow(label: "dues.period", value: periodText(record.billingPeriod, record.periodStart, record.periodEnd, label: record.periodLabel))
                InfoRow(label: "dues.recordedBy", value: record.recordedByName)
                Text(enumText(record.status)).foregroundStyle(KursbulColor.muted)
            }
            if record.status != .cancelled {
                KursbulSection("dues.correct") {
                    DecimalField("dues.amount", amount: $amount)
                    DatePicker("dues.paidOn", selection: $paidOn.asDate, in: ...LocalDate.today.date, displayedComponents: .date)
                    TextField("dues.note", text: $note.orEmpty)
                    AsyncButton("action.save", prominent: true, runner: runner) {
                        guard let amount else { return }
                        _ = try await appModel.api.send(DuesEndpoints.correct(providerId: provider.id, courseId: courseId, duesId: record.id,
                            DuesCorrectRequest(version: record.version, amount: amount, paidOn: paidOn, note: note)))
                        dismiss()
                    }
                    .disabled(amount == nil)
                }
                KursbulSection("dues.cancel") {
                    TextField("dues.cancelReason", text: $reason)
                    AsyncButton("dues.cancel", role: .destructive, confirm: "dues.cancel.confirm", runner: runner) {
                        _ = try await appModel.api.send(DuesEndpoints.cancel(providerId: provider.id, courseId: courseId, duesId: record.id,
                            DuesCancelRequest(version: record.version, reason: reason)))
                        dismiss()
                    }
                    .disabled(reason.isEmpty)
                }
            } else if let reason = record.cancelReason {
                KursbulSection("dues.cancelReason") { Text(reason) }
            }
        }
        .pageTitle("dues.record")
        .actionAlert(runner)
        .onAppear {
            amount = record.amount
            paidOn = record.paidOn ?? .today
            note = record.note
        }
    }
}

struct DuesReminderView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var start = 1
    @State private var end = 10
    @State private var enabled = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                Text(enabled ? "dues.reminder.on" : "dues.reminder.off").foregroundStyle(KursbulColor.muted)
                Stepper("dues.reminder.start \(start)", value: $start, in: 1...28)
                Stepper("dues.reminder.end \(end)", value: $end, in: start...28)
                AsyncButton("action.save", prominent: true, runner: runner) {
                    let answer = try await appModel.api.send(DuesReminderEndpoints.put(providerId: provider.id, courseId: courseId,
                                                                                       DuesReminderRequest(startDay: start, endDay: end)))
                    enabled = answer.enabled
                }
                if enabled {
                    AsyncButton("dues.reminder.turnOff", role: .destructive, runner: runner) {
                        _ = try await appModel.api.send(DuesReminderEndpoints.delete(providerId: provider.id, courseId: courseId))
                        enabled = false
                    }
                }
            } footer: { Text("dues.reminder.footer") }
        }
        .pageTitle("dues.reminder")
        .actionAlert(runner)
        .task {
            guard let answer = try? await appModel.api.send(DuesReminderEndpoints.get(providerId: provider.id, courseId: courseId)) else { return }
            enabled = answer.enabled
            start = answer.startDay ?? 1
            end = answer.endDay ?? 10
        }
    }
}

/// Aidat for the whole kurum: who has not paid the period of today, and every payment.
struct KurumDuesPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var query = DuesQuery()
    @State private var courses: [CourseRow] = []
    @State private var sum: Sum?
    @State private var choosesDays = false
    @State private var token = 0
    @State private var runner = ActionRunner()
    @State private var isBlank = false
    @State private var choosesCourse = false
    @State private var entersFor: UUID?

    /// Over every match, not only what is on screen.
    private struct Sum {
        let count: Int
        let amount: Decimal?
        let currency: String?
    }

    var body: some View {
        BlankOr(isBlank: $isBlank, reload: $token) {
            KursbulList {
                listChoice
                Section {
                    Text(emptyText).foregroundStyle(KursbulColor.muted)
                    enterButton
                }
                export
            }
        } content: { list }
            .onChange(of: query.list) { isBlank = false }
            .pageTitle("kurum.dues")
            .navigationDestination(item: $entersFor) { CourseDuesView(provider: provider, courseId: $0) }
            .confirmationDialog("dues.chooseCourse", isPresented: $choosesCourse, titleVisibility: .visible) {
                ForEach(courses.filter { $0.status != .archived }) { course in Button(course.name) { entersFor = course.id } }
            }
            // Free courses have no aidat.
            .task {
                let all = (try? await appModel.api.send(ProviderPagesAPI.courses(provider.id, status: nil, sort: .nameAsc, page: 0, size: 100)).items) ?? []
                courses = all.filter { $0.free != true && $0.billingPeriod != nil }
            }
            .actionAlert(runner)
    }

    private var listChoice: some View {
        Section {
            Picker("dues.lists", selection: $query.list) {
                Text("dues.unpaid").tag(DuesQuery.List.unpaid)
                Text("dues.payments").tag(DuesQuery.List.payments)
            }
            .pickerStyle(.segmented)
            .listSwitch()
        }
        .listSectionSpacing(.compact)
    }

    /// Payments are entered on the Aidat page of a course.
    @ViewBuilder private var enterButton: some View {
        if courses.contains(where: { $0.status != .archived }) {
            Button("dues.enter", systemImage: "plus") { choosesCourse = true }
        }
    }

    private var export: some View {
        let api = appModel.api, p = provider.id
        return Section {
            RangeExportButton(title: "dues.export", hasAny: { try await api.send(DuesProviderEndpoints.records(providerId: p, page: 0, size: 1)).totalElements > 0 }) { days, _ in
                try await api.send(DuesExportEndpoints.exportProvider(providerId: p, from: days.from, to: days.to, acknowledgeKvkk: true))
            }
        }
    }

    private var list: some View {
        let isUnpaid = query.list == .unpaid
        return KursbulList {
            listChoice
            Section { enterButton }
            if let sum, sum.count > 0 {
                Section {
                    if let days = query.paidOn { ValueRow(label: "dues.paidOn", value: days.text) }
                    ValueRow(label: isUnpaid ? "att.student" : "dues.paymentCount", value: sum.count.formatted(.number.locale(.app)))
                    ValueRow(label: isUnpaid ? "dues.unpaidTotal" : "equip.total", value: moneyText(sum.amount, currency: sum.currency))
                }
            }
            Section { if isUnpaid { unpaidRows } else { paymentRows } }
            export
        }
        .listSearch($query.text, prompt: "dues.search")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                ListFilterMenu(isFiltered: query.isFiltered, clear: { query.clear() }) {
                    FilterPicker(title: "students.course", all: "stats.allCourses", selection: $query.courseId, options: courses.map { ($0.id, $0.name) })
                    if !isUnpaid { Button("dues.paidRange", systemImage: "calendar") { choosesDays = true } }
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                if isUnpaid {
                    ListSortMenu(sort: $query.unpaidSort, sorts: DuesQuery.unpaidSorts)
                } else {
                    ListSortMenu(sort: $query.paymentSort, sorts: DuesQuery.paymentSorts)
                }
            }
        }
        .sheet(isPresented: $choosesDays) { DayRangeSheet(title: "dues.paidRange", range: $query.paidOn) }
    }

    private var emptyText: LocalizedStringKey {
        if query.isNarrowed { return "list.noMatch" }
        return query.list == .unpaid ? "dues.noUnpaid" : "dues.noPayments"
    }

    private var emptyAction: (LocalizedStringKey, () -> Void)? {
        query.isNarrowed ? ("search.clearAll", { query.clear(); query.text = "" }) : nil
    }

    private var unpaidRows: some View {
        let api = appModel.api, p = provider.id, q = query
        return IndexedPagedRows(empty: emptyText, action: emptyAction, isBlank: q.isNarrowed ? nil : $isBlank, fetch: { page in
            let answer = try await api.send(DuesProviderEndpoints.status(providerId: p, courseId: q.courseId, q: q.text.isEmpty ? nil : q.text, overdueOnly: true,
                                                                         sort: q.unpaidSort, page: page, size: 30))
            await show(Sum(count: answer.overdueStudentCount, amount: answer.overdueAmount, currency: answer.currency), for: q)
            return PagedResponse(items: answer.items ?? [], page: answer.page, size: answer.size, totalElements: answer.totalElements, totalPages: answer.totalPages)
        }) { row in
            if let course = row.courseId, let student = row.studentId {
                NavigationLink {
                    DuesStudentView(provider: provider, courseId: course, studentId: student, start: row.currentPeriodStart, end: row.billingPeriod == .perTerm ? row.currentPeriodEnd : nil)
                } label: {
                    TitledRow(fullName(row.firstName, row.lastName), row.courseName,
                              [row.unpaidText, row.debtText].filter { !$0.isEmpty }.joined(separator: ", "), row.lastPaidText) {
                        Text("dues.enter").font(KursbulFont.button).foregroundStyle(KursbulColor.primary)
                    }
                }
            }
        }
        .id(ListKey(q, token))
    }

    private var paymentRows: some View {
        let api = appModel.api, p = provider.id, q = query
        return PagedRows(empty: emptyText, action: emptyAction, isBlank: q.isNarrowed ? nil : $isBlank, fetch: { page in
            let answer = try await api.send(DuesProviderEndpoints.records(providerId: p, courseId: q.courseId, q: q.text.isEmpty ? nil : q.text, from: q.paidOn?.from,
                                                                          to: q.paidOn?.to, sort: q.paymentSort, page: page, size: 30))
            await show(Sum(count: answer.totalElements, amount: answer.totalAmount, currency: answer.currency), for: q)
            return PagedResponse(items: answer.items ?? [], page: answer.page, size: answer.size, totalElements: answer.totalElements, totalPages: answer.totalPages)
        }) { record in
            if let course = record.courseId {
                NavigationLink { DuesRecordView(provider: provider, courseId: course, record: record) } label: {
                    TitledRow(fullName(record.firstName, record.lastName), record.courseName,
                              "\(periodText(record.billingPeriod, record.periodStart, record.periodEnd, label: record.periodLabel)), \(moneyText(record.amount))") {
                        HStack {
                            Text(verbatim: dayText(record.paidOn)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                            // Nil: the last day to pay is not known.
                            if let late = record.paidLate { StatusLabel(text: String(localized: late ? "dues.paidLate" : "dues.onTime"), tone: late ? .bad : .good) }
                        }
                    }
                }
            }
        }
        .id(ListKey(q, token))
    }

    private func show(_ new: Sum, for asked: DuesQuery) {
        if asked == query { sum = new }
    }
}
