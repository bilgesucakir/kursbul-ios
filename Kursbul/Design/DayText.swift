import Foundation
import KursbulKit

/// Days and times of messages and notifications, on the Turkish clock.
enum DayText {
    static let istanbul = TimeZone(identifier: "Europe/Istanbul") ?? .current

    private static func style(_ locale: Locale) -> Date.FormatStyle { Date.FormatStyle(locale: locale, timeZone: istanbul) }

    private static func isYesterday(_ day: LocalDate, now: Date) -> Bool {
        day == LocalDate(now.addingTimeInterval(-86_400), in: istanbul)
    }

    /// "14:05"
    static func clock(_ date: Date, locale: Locale = .current) -> String {
        date.formatted(style(locale).hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits))
    }

    /// "Bugün", "Dün", "9 Aralık", with the year when it is another one.
    static func heading(_ date: Date, now: Date = Date(), locale: Locale = .current) -> String {
        let day = LocalDate(date, in: istanbul), today = LocalDate(now, in: istanbul)
        if day == today { return String(localized: "day.today") }
        if isYesterday(day, now: now) { return String(localized: "day.yesterday") }
        let plain = style(locale).day().month(.wide)
        return date.formatted(day.year == today.year ? plain : plain.year())
    }

    /// The time of a list row: the clock today, "Dün", then "9 Ara".
    static func short(_ date: Date, now: Date = Date(), locale: Locale = .current) -> String {
        let day = LocalDate(date, in: istanbul)
        if day == LocalDate(now, in: istanbul) { return clock(date, locale: locale) }
        if isYesterday(day, now: now) { return String(localized: "day.yesterday") }
        return date.formatted(style(locale).day().month(.abbreviated))
    }

    /// "12 Aralık 17:00"
    static func dayAndClock(_ date: Date, locale: Locale = .current) -> String {
        date.formatted(style(locale).day().month(.wide)) + " " + clock(date, locale: locale)
    }

    /// The payment days of a dues reminder in its month: "1-5 Aralık". An end after the month's last day is that day.
    static func duesDays(from start: Int, to end: Int, periodStart: LocalDate?, locale: Locale = .current) -> String {
        guard let period = periodStart else { return start == end ? "\(start)" : "\(start)-\(end)" }
        let last = (28...31).last { LocalDate(year: period.year, month: period.month, day: $0) != nil } ?? 28
        let to = min(end, last), from = min(start, to)
        let month = period.date.formatted(Date.FormatStyle(locale: locale).month(.wide))
        return "\(from == to ? "\(from)" : "\(from)-\(to)") \(month)"
    }
}

/// What came on one day, in the order of the list.
struct DayGroup<Item>: Identifiable {
    let id: String
    let title: String
    var items: [Item]

    static func groups(_ items: [Item], now: Date = Date(), date: (Item) -> Date?) -> [DayGroup] {
        var groups: [DayGroup] = []
        for item in items {
            guard let at = date(item) else {
                if groups.isEmpty { groups.append(DayGroup(id: "", title: "", items: [])) }
                groups[groups.count - 1].items.append(item)
                continue
            }
            let day = LocalDate(at, in: DayText.istanbul).isoString
            if groups.last?.id != day { groups.append(DayGroup(id: day, title: DayText.heading(at, now: now), items: [])) }
            groups[groups.count - 1].items.append(item)
        }
        return groups
    }
}
