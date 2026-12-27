import Foundation
import KursbulKit

/// The months a per-term payment is for (web `duesPeriod.ts`): from the 1st of a month to the last day of a month.
struct TermMonths: Equatable, Sendable {
    /// A term is at most this long; the API refuses a longer one.
    static let longest = 24

    private(set) var start: LocalDate
    private(set) var end: LocalDate

    /// The month `day` is in.
    init(monthOf day: LocalDate) {
        start = day.monthStart
        end = day.monthEnd
    }

    init(from start: LocalDate, to end: LocalDate) {
        self.start = start
        self.end = end
    }

    /// Moving the start keeps the length.
    mutating func move(to month: LocalDate) {
        let length = start.months(until: end)
        start = month.monthStart
        end = start.adding(months: max(0, length)).monthEnd
    }

    mutating func finish(in month: LocalDate) { end = month.monthEnd }

    /// The months a term can begin in, oldest first; the chosen one is always there.
    static func starts(around today: LocalDate, chosen: LocalDate) -> [LocalDate] {
        let list = (-longest...longest).map { today.adding(months: $0) }
        return list.contains(chosen.monthStart) ? list : ([chosen.monthStart] + list).sorted()
    }

    /// The months this term can end in.
    var ends: [LocalDate] { (0..<Self.longest).map { start.adding(months: $0) } }
}

extension LocalDate {
    var monthStart: LocalDate { LocalDate(year: year, month: month, day: 1) ?? self }

    var monthEnd: LocalDate {
        for last in [31, 30, 29] { if let day = LocalDate(year: year, month: month, day: last) { return day } }
        return LocalDate(year: year, month: month, day: 28) ?? self
    }

    /// The 1st of the month `months` later.
    func adding(months: Int) -> LocalDate {
        let index = year * 12 + month - 1 + months
        return LocalDate(year: index / 12, month: index % 12 + 1, day: 1) ?? self
    }

    func months(until other: LocalDate) -> Int { (other.year - year) * 12 + other.month - month }
}
