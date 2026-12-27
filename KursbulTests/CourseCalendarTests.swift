import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct CourseCalendarTests {
    private func day(_ text: String) throws -> LocalDate { try #require(LocalDate(isoString: text)) }

    private func slots(_ json: String) throws -> [ScheduleSlot] { try JSONDecoder().decode([ScheduleSlot].self, from: Data(json.utf8)) }

    private func dues(_ reminder: DuesReminderResponse, from monday: String) throws -> [String: CalendarItem.DuesDay] {
        let days = CourseCalendar(reminder: reminder).week(from: try day(monday))
        return Dictionary(uniqueKeysWithValues: days.compactMap { entry in entry.items.first?.dues.map { (entry.day.isoString, $0) } })
    }

    @Test func lessonsStayInsideTheCourseDates() throws {
        var calendar = CourseCalendar(slots: try slots(#"[{"dayOfWeek":2,"startTime":"18:00:00","endTime":"19:30:00"}]"#))
        let monday = try day("2026-12-21")
        let week = calendar.week(from: monday)
        #expect(week.count == 7)
        #expect(week.map(\.items.count) == [0, 1, 0, 0, 0, 0, 0])
        #expect(week[1].items.first?.start == "18:00" && week[1].items.first?.end == "19:30")
        calendar.startDate = try day("2026-12-23")
        let before = calendar.week(from: monday).filter { !$0.items.isEmpty }
        #expect(before.isEmpty)
    }

    @Test func duesShowTheirFirstAndLastDay() throws {
        let off = try dues(DuesReminderResponse(enabled: false, startDay: 21, endDay: 22), from: "2026-12-21")
        #expect(off.isEmpty)
        let plain = try dues(DuesReminderResponse(enabled: true, startDay: 21, endDay: 24), from: "2026-12-21")
        #expect(plain == ["2026-12-21": .first, "2026-12-24": .last])
        // Days past the end of February are its last day; a wrapping period ends in the next month.
        let wrapping = DuesReminderResponse(enabled: true, startDay: 30, endDay: 2)
        let february = try dues(wrapping, from: "2026-02-23"), march = try dues(wrapping, from: "2026-03-02")
        #expect(february == ["2026-02-28": .first])
        #expect(march == ["2026-03-02": .last])
    }

    @Test func aDayGoesByTheTurkishClock() throws {
        let calendar = CourseCalendar(
            slots: try slots(#"[{"dayOfWeek":5,"startTime":"16:00","endTime":"17:00"}]"#),
            announcements: [AnnouncementResponse(id: UUID(), title: "Tatil", pinned: false, createdAt: try Date("2026-12-24T21:30:00Z", strategy: .iso8601))],
            events: [EventResponse(id: UUID(), title: "Turnuva", startsAt: try Date("2026-12-25T13:00:00Z", strategy: .iso8601),
                                   endsAt: try Date("2026-12-25T17:00:00Z", strategy: .iso8601), place: "Park")],
            reminder: DuesReminderResponse(enabled: true, startDay: 25, endDay: 25))
        let friday = calendar.week(from: try day("2026-12-21"))[4].items
        #expect(friday.map(\.kind) == [.dues, .announcement, .event, .lesson])
        #expect(friday.map(\.start) == [nil, "00:30", "16:00", "16:00"])
        #expect(friday[2].end == "20:00" && friday[2].place == "Park")
    }
}
