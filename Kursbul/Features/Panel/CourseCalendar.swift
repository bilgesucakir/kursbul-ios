import KursbulKit
import SwiftUI

// Course › Takvim: one week with the lessons, the dues period, announcements and events. Read only (web
// `CourseCalendarTab.vue` shows a month; phones show a week, as Android does).

struct CalendarItem: Equatable {
    enum Kind: Int { case dues, event, lesson, announcement }
    enum DuesDay { case first, last }

    var kind: Kind
    var day: LocalDate
    /// "17:00"
    var start: String?
    var end: String?
    var title = ""
    var place: String?
    var dues: DuesDay?
}

struct CourseCalendar: Sendable {
    var slots: [ScheduleSlot] = []
    var startDate: LocalDate?
    var endDate: LocalDate?
    var announcements: [AnnouncementResponse] = []
    var events: [EventResponse] = []
    var reminder: DuesReminderResponse?

    private static let turkish = Locale(identifier: "tr_TR")

    /// Seven days from a Monday; a day has its dues line first, then goes by the clock.
    func week(from monday: LocalDate) -> [(day: LocalDate, items: [CalendarItem])] {
        (0..<7).map { offset in
            let day = monday.adding(days: offset)
            let items = (duesItem(day).map { [$0] } ?? []) + (lessons(day) + eventItems(day) + announcementItems(day)).sorted {
                ($0.start ?? "", $0.kind.rawValue) < ($1.start ?? "", $1.kind.rawValue)
            }
            return (day, items)
        }
    }

    private func lessons(_ day: LocalDate) -> [CalendarItem] {
        if let startDate, day < startDate { return [] }
        if let endDate, day > endDate { return [] }
        return slots.filter { $0.dayOfWeek == day.isoWeekday }.map {
            CalendarItem(kind: .lesson, day: day, start: String($0.startTime.prefix(5)), end: String($0.endTime.prefix(5)))
        }
    }

    /// Only the first and the last day; a day past the month's end is its last day.
    private func duesItem(_ day: LocalDate) -> CalendarItem? {
        guard let reminder, reminder.enabled, let from = reminder.startDay, let to = reminder.endDay else { return nil }
        let length = (28...31).last { LocalDate(year: day.year, month: day.month, day: $0) != nil } ?? 28
        if day.day == min(from, length) { return CalendarItem(kind: .dues, day: day, dues: .first) }
        if day.day == min(to, length) { return CalendarItem(kind: .dues, day: day, dues: .last) }
        return nil
    }

    private func eventItems(_ day: LocalDate) -> [CalendarItem] {
        events.compactMap { event in
            guard let at = event.startsAt, LocalDate(at, in: DayText.istanbul) == day else { return nil }
            let end = event.endsAt.flatMap { LocalDate($0, in: DayText.istanbul) == day ? DayText.clock($0, locale: Self.turkish) : nil }
            return CalendarItem(kind: .event, day: day, start: DayText.clock(at, locale: Self.turkish), end: end, title: event.title ?? "", place: event.place)
        }
    }

    private func announcementItems(_ day: LocalDate) -> [CalendarItem] {
        announcements.compactMap { item in
            guard let at = item.createdAt, LocalDate(at, in: DayText.istanbul) == day else { return nil }
            return CalendarItem(kind: .announcement, day: day, start: DayText.clock(at, locale: Self.turkish), title: item.title ?? "")
        }
    }
}

struct CourseCalendarPage: View {
    let provider: ProviderSummary
    let course: CourseDetail
    @Environment(AppModel.self) private var appModel
    @State private var monday = CourseWeekData.monday(of: .todayInIstanbul())
    @State private var data: CourseCalendar?
    @State private var failed = false

    var body: some View {
        let today = LocalDate.todayInIstanbul()
        KursbulList {
            Section {
                WeekSwitch(monday: $monday)
                if let data {
                    ForEach(data.week(from: monday), id: \.day) { row($0.day, $0.items, isToday: $0.day == today) }
                } else if failed {
                    Text("page.failed")
                    Button("action.retry") { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("course.calendar")
        .task { if data == nil { await load() } }
        .refreshable { await load() }
    }

    private func row(_ day: LocalDate, _ items: [CalendarItem], isToday: Bool) -> some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            WeekDayTile(day: day, isToday: isToday)
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                if items.isEmpty {
                    Text("calendar.nothing").font(KursbulFont.small).foregroundStyle(KursbulColor.muted).frame(minHeight: KursbulSpacing.tapTarget)
                }
                ForEach(Array(items.enumerated()), id: \.offset) { block($0.element) }
            }
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
    }

    private func block(_ item: CalendarItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: item.title.isEmpty ? item.kind.name : "\(item.kind.name), \(item.title)").font(KursbulFont.smallStrong)
            if let detail = detail(item) { Text(verbatim: detail).font(KursbulFont.small) }
        }
        .foregroundStyle(KursbulColor.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, KursbulSpacing.s3)
        .padding(.vertical, KursbulSpacing.s2)
        .background(item.kind.color.opacity(0.22), in: RoundedRectangle(cornerRadius: KursbulSpacing.s3, style: .continuous))
    }

    private func detail(_ item: CalendarItem) -> String? {
        switch item.dues {
        case .first: return String(localized: "calendar.dues.first")
        case .last: return String(localized: "calendar.dues.last")
        case nil: break
        }
        let time = [item.start, item.end].compactMap { $0 }.joined(separator: " – ")
        return [time, item.place ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The announcements must load; what the plan leaves out is not asked for.
    private func load() async {
        failed = false
        let api = appModel.api
        let p = provider.id, c = course.id
        let membership = try? await api.send(ProviderPagesAPI.membership(p))
        let hasEvents = !PlanRules.hides("COURSE_SPACE_EVENTS", in: membership)
        let hasDues = !PlanRules.hides("DUES", in: membership) && !course.free && course.billingPeriod == BillingPeriod.monthly.rawValue
        do {
            async let posted = api.send(ProviderCourseSpaceEndpoints.listAnnouncements(providerId: p, courseId: c, page: 0, size: 100))
            async let upcoming = hasEvents ? api.send(ProviderCourseSpaceEndpoints.listEvents(providerId: p, courseId: c, past: false, page: 0, size: 100)).items : []
            async let earlier = hasEvents ? api.send(ProviderCourseSpaceEndpoints.listEvents(providerId: p, courseId: c, past: true, page: 0, size: 100)).items : []
            async let reminder = hasDues ? try? api.send(DuesReminderEndpoints.get(providerId: p, courseId: c)) : nil
            var events: [UUID: EventResponse] = [:]
            for event in try await upcoming + earlier { events[event.id] = event }
            data = CourseCalendar(
                slots: course.scheduleSlots ?? [], startDate: course.startDate.flatMap(LocalDate.init(isoString:)),
                endDate: course.endDate.flatMap(LocalDate.init(isoString:)), announcements: try await posted.items,
                events: Array(events.values), reminder: await reminder)
        } catch is CancellationError {
        } catch {
            if data == nil { failed = true }
        }
    }
}

private extension CalendarItem.Kind {
    var name: String {
        switch self {
        case .lesson: String(localized: "space.lesson")
        case .dues: String(localized: "calendar.dues")
        case .announcement: String(localized: "space.announcement")
        case .event: String(localized: "space.event")
        }
    }

    /// The same colours as on the web and Android; the name is always written too.
    var color: Color {
        switch self {
        case .lesson: CourseType.education.color
        case .dues: CourseType.craftsHobbies.color
        case .announcement: CourseType.music.color
        case .event: CourseType.sports.color
        }
    }
}
