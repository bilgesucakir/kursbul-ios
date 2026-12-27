import Foundation
import KursbulKit

/// The opening hours of a kurum in the form (web `workingHours.ts`, API doc 15). The API only knows seven days; the choice of days
/// is read from them and never stored.
struct WorkingHoursForm: Equatable {
    enum Days: String, CaseIterable {
        case weekdays = "WEEKDAYS", weekend = "WEEKEND", everyDay = "EVERY_DAY", custom = "CUSTOM"

        /// 0 is Monday.
        var covered: ClosedRange<Int>? {
            switch self {
            case .weekdays: 0...4
            case .weekend: 5...6
            case .everyDay: 0...6
            case .custom: nil
            }
        }
    }

    /// Minutes after midnight.
    struct Hours: Equatable {
        var opens = 9 * 60
        var closes = 18 * 60
        var isInOrder: Bool { closes > opens }
        var text: String { "\(Self.text(opens))–\(Self.text(closes))" }

        static func text(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

        /// "08:00" or "08:00:00".
        static func minutes(_ text: String?) -> Int? {
            let parts = (text ?? "").split(separator: ":").compactMap { Int($0) }
            guard parts.count >= 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
            return parts[0] * 60 + parts[1]
        }
    }

    struct Day: Equatable, Identifiable {
        let id: Int
        var isOpen: Bool
        /// A closed day keeps its hours, so opening it again brings them back; they are not sent.
        var hours: Hours
    }

    static let week: [DayOfWeek] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]

    private(set) var choice = Days.weekdays
    /// The one range of Hafta içi, Hafta sonu and Her gün.
    var range = Hours()
    /// Used by Özel seçim.
    var days = Self.days(.weekdays, Hours())
    var closedOnHolidays = true

    init() {}

    init?(_ saved: WorkingHoursResponse?) {
        guard let saved else { return nil }
        let own = Self.week.map { day -> Hours? in
            guard let d = saved.days?.first(where: { $0.day == day }), d.open, let opens = Hours.minutes(d.opensAt), let closes = Hours.minutes(d.closesAt) else { return nil }
            return Hours(opens: opens, closes: closes)
        }
        range = own.compactMap { $0 }.first ?? Hours()
        choice = Days.allCases.first { choice in
            guard let covered = choice.covered else { return false }
            return own.indices.allSatisfy { covered.contains($0) ? own[$0] == range : own[$0] == nil }
        } ?? .custom
        days = own.enumerated().map { Day(id: $0.offset, isOpen: $0.element != nil, hours: $0.element ?? range) }
        closedOnHolidays = saved.publicHolidaysClosed
    }

    /// Özel seçim starts from what was shown; the others take the first open day's hours.
    mutating func choose(_ next: Days) {
        guard next != choice else { return }
        if next == .custom { days = Self.days(choice, range) } else if choice == .custom { range = days.first(where: \.isOpen)?.hours ?? Hours() }
        choice = next
    }

    var isValid: Bool { choice == .custom ? days.allSatisfy { !$0.isOpen || $0.hours.isInOrder } : range.isInOrder }

    var request: WorkingHoursRequest {
        let rows = choice == .custom ? days : Self.days(choice, range)
        return WorkingHoursRequest(days: rows.map { row in
            WorkingHoursRequestDay(day: Self.week[row.id], open: row.isOpen, opensAt: row.isOpen ? Hours.text(row.hours.opens) : nil,
                                   closesAt: row.isOpen ? Hours.text(row.hours.closes) : nil)
        }, publicHolidaysClosed: closedOnHolidays)
    }

    /// "Hafta içi: 08:00–17:00", "Cumartesi: Kapalı": one line for each run of days with the same hours.
    static func lines(_ saved: WorkingHoursResponse) -> [(days: ClosedRange<Int>, hours: Hours?)] {
        guard let form = WorkingHoursForm(saved) else { return [] }
        var out: [(days: ClosedRange<Int>, hours: Hours?)] = []
        for day in form.days {
            let hours = day.isOpen ? day.hours : nil
            if let last = out.last, last.hours == hours { out[out.count - 1].days = last.days.lowerBound...day.id } else { out.append((day.id...day.id, hours)) }
        }
        return out
    }

    private static func days(_ choice: Days, _ hours: Hours) -> [Day] {
        week.indices.map { Day(id: $0, isOpen: choice.covered?.contains($0) ?? false, hours: hours) }
    }
}
