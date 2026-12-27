import KursbulKit
import SwiftUI

// Kurs alanı of a member (web `MyCourseSpaceView.vue`, API doc 20): the week, attendance, dues, announcements and events.

struct UserCourseSpaceView: View {
    enum Tab: Hashable { case program, attendance, dues, announcements, events }

    let courseId: UUID
    let courseName: String
    @State var tab: Tab = .program
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let api = appModel.api
        let id = courseId
        LoadingView(fetch: {
            let account = try await api.accountId()
            let mine = try await api.send(AccountApplicationEndpoints.myCourses(accountId: account, page: 0, size: 100))
            return mine.items.filter { $0.courseId == id }
        }) { rows, _ in
            if rows.isEmpty {
                ContentUnavailableView {
                    Text("space.closed")
                } description: { Text("space.closed.text") }
                    .background(KursbulColor.background)
            } else {
                CourseSpaceContent(courseId: id, rows: rows, tab: $tab)
            }
        }
        .navigationTitle(courseName.isEmpty ? String(localized: "space.title.page") : courseName)
    }
}

private struct CourseSpaceContent: View {
    let courseId: UUID
    /// One row per person of this account in the course.
    let rows: [MyCourseResponse]
    @Binding var tab: UserCourseSpaceView.Tab
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var past = false
    @State private var messaging = false
    @State private var leaving = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulList {
            switch tab {
            case .program: WeekSection(courseId: courseId, type: rows.first?.courseType ?? .unknown)
            case .attendance: AttendanceSections(courseId: courseId)
            case .dues: DuesSections(courseId: courseId)
            case .announcements: announcements
            case .events: events
            }
            Section {
                if rows.first?.providerId != nil { MessageButton { messaging = true } }
                NavigationLink { PublicCoursePage(courseId: courseId) } label: { Text("space.coursePage") }
                if !leavable.isEmpty {
                    Button("apps.leave", role: .destructive) { leaving = true }.compactRow().disabled(runner.isBusy)
                }
                if rows.contains(where: { $0.source == .enrolment }) {
                    Text("space.leaveContact").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
            }
        }
        .bandHead {
            BandTabs(label: "space.section", options: [
                (.program, "space.program"), (.attendance, "course.attendance"), (.dues, "course.dues"),
                (.announcements, "space.announcements"), (.events, "space.events"),
            ], selection: $tab)
        }
        .navigationTitle(rows.first?.courseName ?? "")
        .actionAlert(runner)
        .confirmationDialog(leavable.count > 1 ? "space.leaveWho" : "apps.leave.confirm", isPresented: $leaving, titleVisibility: .visible) {
            ForEach(leavable, id: \.applicationId) { row in
                Button(role: .destructive) { Task { await leave(row) } } label: {
                    if leavable.count > 1 { Text(fullName(row.applicantFirstName, row.applicantLastName)) } else { Text("apps.leave") }
                }
            }
            Button("action.cancel", role: .cancel) {}
        }
        .sheet(isPresented: $messaging) {
            if let provider = rows.first?.providerId {
                NavigationStack { StartConversationView(providerId: provider, courseId: courseId) }
            }
        }
    }

    /// Only an application can be left here; the kurum ends an enrolment.
    private var leavable: [MyCourseResponse] { rows.filter { $0.source != .enrolment && $0.applicationId != nil } }

    private func leave(_ row: MyCourseResponse) async {
        guard let application = row.applicationId else { return }
        let left = await runner.run {
            let account = try await appModel.api.accountId()
            _ = try await appModel.api.send(AccountApplicationEndpoints.leave(accountId: account, applicationId: application))
        }
        if left { dismiss() }
    }

    private var announcements: some View {
        let api = appModel.api
        let id = courseId
        return Section {
            PagedRows(empty: "space.noAnnouncements", fetch: { page in
                let account = try await api.accountId()
                return try await api.send(AccountCourseSpaceEndpoints.listAnnouncements(accountId: account, courseId: id, page: page, size: 20))
            }) { item in
                AnnouncementRow(item: item)
                    .task {
                        guard let account = try? await api.accountId() else { return }
                        _ = try? await api.send(AccountCourseSpaceEndpoints.markAnnouncementRead(accountId: account, courseId: id, announcementId: item.id))
                    }
            }
        }
    }

    private var events: some View {
        let api = appModel.api
        let id = courseId
        let showPast = past
        return Section {
            Picker("space.when", selection: $past) {
                Text("space.upcoming").tag(false)
                Text("space.pastShort").tag(true)
            }
            .pickerStyle(.segmented)
            PagedRows(empty: past ? "space.noPast" : "space.noUpcoming", fetch: { page in
                let account = try await api.accountId()
                return try await api.send(AccountCourseSpaceEndpoints.listEvents(accountId: account, courseId: id, past: showPast, page: page, size: 20))
            }) { event in
                VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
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
}

// MARK: Program

/// What happens on one day of the week.
struct WeekBlock: Identifiable, Equatable {
    enum Kind: Equatable { case lesson(present: Bool?), event(String) }
    let id: String
    let kind: Kind
    let time: String
    /// "17:00", for the order.
    let start: String
}

struct WeekDay: Identifiable, Equatable {
    let day: LocalDate
    let blocks: [WeekBlock]
    var id: String { day.isoString }
}

struct CourseWeekData: Sendable {
    var schedule: [ScheduleSlotResponse]
    var startDate: LocalDate?
    var endDate: LocalDate?
    var events: [EventResponse]
    /// Days with attendance: false when any of this account's students was absent.
    var attendance: [LocalDate: Bool]

    static let istanbul = TimeZone(identifier: "Europe/Istanbul") ?? .current

    static func monday(of day: LocalDate) -> LocalDate { day.adding(days: 1 - day.isoWeekday) }

    func days(from monday: LocalDate, today: LocalDate) -> [WeekDay] {
        (0..<7).map { offset in
            let day = monday.adding(days: offset)
            let inCourse = startDate.map { day >= $0 } ?? true && endDate.map { day <= $0 } ?? true
            let lessons = inCourse ? schedule.filter { $0.dayOfWeek == offset + 1 } : []
            let blocks = lessons.map { slot in
                let start = String((slot.startTime ?? "").prefix(5)), end = String((slot.endTime ?? "").prefix(5))
                return WeekBlock(id: "l-\(start)-\(end)", kind: .lesson(present: day <= today ? attendance[day] : nil), time: "\(start)–\(end)", start: start)
            } + events.compactMap { event in
                guard let at = event.startsAt, LocalDate(at, in: Self.istanbul) == day else { return nil }
                var style = Date.FormatStyle(date: .omitted, time: .shortened).locale(Locale(identifier: "tr_TR"))
                style.timeZone = Self.istanbul
                let time = at.formatted(style)
                return WeekBlock(id: "e-\(event.id)", kind: .event(event.title ?? ""), time: time, start: time)
            }
            return WeekDay(day: day, blocks: blocks.sorted { $0.start < $1.start })
        }
    }
}

extension LocalDate {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private var utc: Date { Self.calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date() }

    /// 1 is Monday, as in the API.
    var isoWeekday: Int { (Self.calendar.component(.weekday, from: utc) + 5) % 7 + 1 }

    func adding(days: Int) -> LocalDate {
        LocalDate(Self.calendar.date(byAdding: .day, value: days, to: utc) ?? utc, in: .gmt)
    }
}

private struct WeekSection: View {
    let courseId: UUID
    let type: CourseType
    @Environment(AppModel.self) private var appModel
    @State private var monday = CourseWeekData.monday(of: .todayInIstanbul())
    @State private var data: CourseWeekData?
    @State private var failed = false

    var body: some View {
        let today = LocalDate.todayInIstanbul()
        let thisWeek = CourseWeekData.monday(of: today)
        Section {
            HStack {
                step("chevron.left", "space.week.previous", by: -7)
                Spacer()
                VStack(spacing: 0) {
                    Text(verbatim: weekText).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                    if monday != thisWeek {
                        Button("space.week.current") { monday = thisWeek }
                            .font(KursbulFont.smallStrong)
                            .buttonStyle(.borderless)
                    }
                }
                Spacer()
                step("chevron.right", "space.week.next", by: 7)
            }
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            if let data {
                if data.schedule.isEmpty { Text("space.noSchedule").foregroundStyle(KursbulColor.muted) }
                ForEach(data.days(from: monday, today: today)) { row($0, isToday: $0.day == today) }
            } else if failed {
                Text("page.failed")
                Button("action.retry") { Task { await load() } }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .task { if data == nil { await load() } }
    }

    private func step(_ symbol: String, _ label: LocalizedStringKey, by days: Int) -> some View {
        Button { monday = monday.adding(days: days) } label: {
            Image(systemName: symbol).fontWeight(.semibold).frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(label))
    }

    private var weekText: String {
        let format = Date.FormatStyle().day().month(.abbreviated)
        return "\(monday.date.formatted(format)) – \(monday.adding(days: 6).date.formatted(format))"
    }

    private func row(_ day: WeekDay, isToday: Bool) -> some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            VStack(spacing: 0) {
                Text(day.day.date.formatted(.dateTime.weekday(.abbreviated))).font(KursbulFont.label)
                Text(verbatim: "\(day.day.day)").font(KursbulFont.item)
            }
            .foregroundStyle(isToday ? KursbulColor.onPrimary : KursbulColor.ink)
            .frame(minWidth: KursbulSpacing.tapTarget, minHeight: KursbulSpacing.tapTarget)
            .background(isToday ? KursbulColor.action : .clear, in: RoundedRectangle(cornerRadius: KursbulSpacing.s3, style: .continuous))
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                if day.blocks.isEmpty {
                    Text("space.noLessons").font(KursbulFont.small).foregroundStyle(KursbulColor.muted).frame(minHeight: KursbulSpacing.tapTarget)
                }
                ForEach(day.blocks) { block($0) }
            }
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
    }

    /// Lessons in the colour of the course type, events blue (web legend: Ders, Etkinlik).
    private func block(_ block: WeekBlock) -> some View {
        var event: String?
        var present: Bool?
        switch block.kind {
        case .lesson(let mark): present = mark
        case .event(let title): event = title
        }
        return HStack(spacing: KursbulSpacing.s2) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: block.time).font(KursbulFont.smallStrong)
                Text(event ?? String(localized: "space.lesson")).font(KursbulFont.small)
            }
            Spacer(minLength: 0)
            if let present {
                Label(present ? "space.present" : "space.absent", systemImage: present ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(KursbulFont.label)
            }
        }
        .foregroundStyle(event == nil ? KursbulColor.onType : KursbulColor.onPrimary)
        .padding(.horizontal, KursbulSpacing.s3)
        .padding(.vertical, KursbulSpacing.s2)
        .background(event == nil ? type.color : KursbulColor.action, in: RoundedRectangle(cornerRadius: KursbulSpacing.s3, style: .continuous))
    }

    /// The lessons must load; events and attendance only add to them.
    private func load() async {
        failed = false
        let api = appModel.api
        let id = courseId
        do {
            let course = try await api.send(PublicCourseEndpoints.get(courseId: id))
            let account = try await api.accountId()
            async let upcoming = try? api.send(AccountCourseSpaceEndpoints.listEvents(accountId: account, courseId: id, past: false, page: 0, size: 100))
            async let earlier = try? api.send(AccountCourseSpaceEndpoints.listEvents(accountId: account, courseId: id, past: true, page: 0, size: 100))
            async let taken = try? api.send(AccountCourseSpaceDataEndpoints.attendance(accountId: account, courseId: id))
            var events: [UUID: EventResponse] = [:]
            for event in (await upcoming?.items ?? []) + (await earlier?.items ?? []) { events[event.id] = event }
            var attendance: [LocalDate: Bool] = [:]
            for session in (await taken?.students ?? []).flatMap({ $0.sessions ?? [] }) {
                if let day = session.heldDate { attendance[day] = (attendance[day] ?? true) && session.present }
            }
            data = CourseWeekData(schedule: course.card?.schedule ?? [], startDate: course.card?.startDate, endDate: course.card?.endDate,
                                  events: Array(events.values), attendance: attendance)
        } catch {
            failed = true
        }
    }
}

// MARK: Yoklama

/// One read of the course space, shown inside the list.
private struct SpaceData<Value: Sendable, Content: View>: View {
    let fetch: @Sendable () async throws -> Value
    @ViewBuilder let content: (Value) -> Content
    @State private var value: Value?
    @State private var failed = false

    var body: some View {
        Group {
            if let value {
                content(value)
            } else if failed {
                Section {
                    Text("page.failed")
                    Button("action.retry") { Task { await load() } }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .onAppear { if value == nil { Task { await load() } } }
    }

    private func load() async {
        failed = false
        do { value = try await fetch() } catch { failed = true }
    }
}

private struct NotAStudentYet: View {
    var body: some View { Section { Text("space.noStudent").foregroundStyle(KursbulColor.muted) } }
}

private struct AttendanceSections: View {
    let courseId: UUID
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let api = appModel.api
        let id = courseId
        SpaceData(fetch: { try await api.send(AccountCourseSpaceDataEndpoints.attendance(accountId: try await api.accountId(), courseId: id)) }) { answer in
            let students = answer.students ?? []
            if students.isEmpty { NotAStudentYet() }
            ForEach(Array(students.enumerated()), id: \.offset) { index, student in
                Section {
                    let sessions = student.sessions ?? []
                    if sessions.isEmpty {
                        Text("space.attendance.none").foregroundStyle(KursbulColor.muted)
                    } else {
                        if let sum = student.summary, sum.sessionCount > 0 { summary(sum) }
                        ForEach(Array(sessions.enumerated()), id: \.offset) { _, session in
                            LabeledContent {
                                StatusLabel(text: String(localized: session.present ? "space.present" : "space.absent"), tone: session.present ? .good : .bad)
                            } label: {
                                Text(verbatim: "\(dayText(session.heldDate)), \((session.heldTime ?? "").prefix(5))").foregroundStyle(KursbulColor.ink)
                            }
                        }
                    }
                } header: {
                    if students.count > 1 { SectionHeading(verbatim: fullName(student.firstName, student.lastName), isFirst: index == 0) }
                }
            }
        }
    }

    private func summary(_ sum: AttendanceCounts) -> some View {
        let share = Double(sum.presentCount) / Double(sum.sessionCount)
        return VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
            Text("space.attendance.rate \(Int((share * 100).rounded()))").font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
            ProgressView(value: share).tint(CourseType.sports.color).accessibilityHidden(true)
            Text("space.attendance.counts \(sum.presentCount) \(sum.absentCount)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
        }
        .padding(.vertical, KursbulSpacing.s1)
    }
}

// MARK: Aidat

private struct DuesSections: View {
    let courseId: UUID
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let api = appModel.api
        let id = courseId
        SpaceData(fetch: { try await api.send(AccountCourseSpaceDataEndpoints.dues(accountId: try await api.accountId(), courseId: id)) }) { dues in
            let students = dues.students ?? []
            KursbulSection("space.dues.period", isFirst: true) {
                if dues.courseFree {
                    Text("space.dues.free")
                } else if let amount = dues.priceAmount {
                    ValueRow(verbatim: firstCapital(enumText(dues.billingPeriod)), value: moneyText(amount, currency: dues.currency))
                } else {
                    Text("space.dues.noPrice").foregroundStyle(KursbulColor.muted)
                }
                if let reminder = dues.reminder, reminder.enabled, dues.billingPeriod == .monthly, let from = reminder.startDay, let to = reminder.endDay {
                    Text("space.dues.window \(from) \(to)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
            }
            if students.isEmpty { NotAStudentYet() }
            ForEach(Array(students.enumerated()), id: \.offset) { _, student in
                if students.count > 1 || student.paidUntil != nil {
                    Section {
                        if students.count > 1 { Text(fullName(student.firstName, student.lastName)).font(KursbulFont.item) }
                        if let until = student.paidUntil { Text("dues.paidUntil \(dayText(until))") }
                    }
                }
                if dues.billingPeriod != .perTerm, dues.billingPeriod != .perSession {
                    KursbulSection("space.dues.toPay") {
                        let due = student.due ?? []
                        if due.isEmpty { StatusLabel(text: String(localized: "space.dues.none"), tone: .good) }
                        ForEach(Array(due.enumerated()), id: \.offset) { _, item in
                            money(period(dues.billingPeriod, item.periodStart, item.periodEnd), item.dueDate.map { "space.dues.by \(dayText($0))" },
                                  item.amount, dues.currency) {
                                if item.overdue { StatusLabel(text: String(localized: "dues.overdue"), tone: .bad) }
                            }
                        }
                    }
                }
                KursbulSection("space.dues.history") {
                    let payments = student.payments ?? []
                    if payments.isEmpty { Text("space.dues.noHistory").foregroundStyle(KursbulColor.muted) }
                    ForEach(payments) { item in
                        money(item.periodLabel ?? period(item.billingPeriod, item.periodStart, item.periodEnd), item.paidOn.map { "space.dues.paidOn \(dayText($0))" },
                              item.amount, dues.currency) { EmptyView() }
                    }
                }
            }
            if !students.isEmpty {
                Section { Text("space.dues.note").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
            }
        }
    }

    private func money(_ title: String, _ line: LocalizedStringKey?, _ amount: Decimal?, _ currency: String?, @ViewBuilder extra: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                Text(title).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                if let line { Text(line).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                extra()
            }
            Spacer()
            Text(moneyText(amount, currency: currency)).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
        }
    }

    /// "aylık" stands after a price elsewhere; here it starts the row.
    private func firstCapital(_ text: String) -> String { text.prefix(1).uppercased(with: .current) + text.dropFirst() }

    private func period(_ billing: BillingPeriod?, _ start: LocalDate?, _ end: LocalDate?) -> String {
        guard let start else { return "" }
        switch billing {
        case .monthly: return start.date.formatted(.dateTime.month(.wide).year())
        case .yearly: return String(start.year)
        default:
            guard let end, end != start else { return dayText(start) }
            return "\(dayText(start)) – \(dayText(end))"
        }
    }
}
