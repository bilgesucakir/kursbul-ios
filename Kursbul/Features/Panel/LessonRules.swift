import Foundation
import KursbulKit

/// A lesson of the course's schedule on a day (web `attendanceTime.ts`). Times are on the Turkish clock.
struct Lesson: Equatable, Identifiable {
    let day: LocalDate
    /// "18:00"
    let start: String
    let end: String
    let startsAt: Date
    var id: Date { startsAt }

    /// A lesson still ahead has no yoklama yet.
    func hasStarted(_ now: Date = Date()) -> Bool { startsAt <= now }
}

enum LessonRules {
    private static let turkish: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = DayText.istanbul
        return calendar
    }()

    static func instant(_ day: LocalDate, _ clock: String) -> Date? {
        guard let minutes = WorkingHoursForm.Hours.minutes(clock) else { return nil }
        return turkish.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: minutes / 60, minute: minutes % 60))
    }

    /// The lessons of the week that starts on `monday`, earliest first, only on days the course runs.
    static func week(_ slots: [ScheduleSlotResponse], from monday: LocalDate, start: LocalDate?, end: LocalDate?) -> [Lesson] {
        var lessons: [Date: Lesson] = [:]
        for slot in slots {
            let day = monday.adding(days: slot.dayOfWeek - 1)
            if let start, day < start { continue }
            if let end, day > end { continue }
            guard let from = slot.startTime, let at = instant(day, from) else { continue }
            lessons[at] = Lesson(day: day, start: String(from.prefix(5)), end: String((slot.endTime ?? "").prefix(5)), startsAt: at)
        }
        return lessons.values.sorted { $0.startsAt < $1.startsAt }
    }

    /// The week to open: the one of the last lesson that has started, else this week.
    static func firstWeek(_ slots: [ScheduleSlotResponse], start: LocalDate?, end: LocalDate?, today: LocalDate, now: Date = Date()) -> LocalDate {
        let last = CourseWeekData.monday(of: end.map { min($0, today) } ?? today)
        return [last, last.adding(days: -7)].first { week(slots, from: $0, start: start, end: end).contains { $0.hasStarted(now) } } ?? last
    }
}

/// One student of a yoklama. A new one starts with nobody ticked.
struct AttendanceRowState: Identifiable, Equatable {
    static let longestNote = 500

    let id: UUID
    let name: String
    var present = false
    var note = ""

    /// The students of another day; the ticks and notes of those already on the list stay.
    static func merge(_ current: [AttendanceRowState], with students: [RosterStudentResponse]) -> [AttendanceRowState] {
        students.map { student in
            current.first { $0.id == student.id } ?? AttendanceRowState(id: student.id, name: fullName(student.firstName, student.lastName))
        }
    }

    init(id: UUID, name: String, present: Bool = false, note: String = "") {
        self.id = id
        self.name = name
        self.present = present
        self.note = note
    }

    init?(_ entry: AttendanceEntryResponse) {
        guard let id = entry.studentId else { return nil }
        self.init(id: id, name: fullName(entry.firstName, entry.lastName), present: entry.present, note: entry.note ?? "")
    }

    var entry: AttendanceEntryRequest {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return AttendanceEntryRequest(studentId: id, present: present, note: text.isEmpty ? nil : text)
    }
}
