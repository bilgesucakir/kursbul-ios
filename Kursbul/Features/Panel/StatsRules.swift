import Foundation
import KursbulKit

// The numbers behind the cards of İstatistikler (web `src/stats/`), without any view.

enum StatsSpan: Int, CaseIterable, Identifiable {
    case week = 7, month = 30, quarter = 90, year = 365

    var id: Int { rawValue }
    /// A year is summed by month, the rest by week.
    var isByMonth: Bool { self == .year }

    /// The last days, today included.
    func range(today: LocalDate) -> (from: LocalDate, to: LocalDate) { (today.adding(days: 1 - rawValue), today) }
}

/// Against the period of the same length before.
struct StatsChange: Equatable {
    let text: String
    let isDown: Bool

    /// Nil when the period before had nothing: a rise from 0 has no percent.
    static func percent(_ now: Int, _ before: Int, locale: Locale = .current) -> StatsChange? {
        guard before > 0 else { return nil }
        let share = (Double(now - before) / Double(before) * 100).rounded() / 100
        let style = FloatingPointFormatStyle<Double>.Percent(locale: locale).precision(.fractionLength(0)).sign(strategy: .always(includingZero: false))
        return StatsChange(text: share.formatted(style), isDown: share < 0)
    }

    static func count(_ now: Int, _ before: Int, locale: Locale = .current) -> StatsChange {
        let style = IntegerFormatStyle<Int>(locale: locale).sign(strategy: .always(includingZero: false))
        return StatsChange(text: (now - before).formatted(style), isDown: now < before)
    }
}

/// Seen in search, page opened, applied, accepted.
struct StatsStep: Equatable, Identifiable {
    enum Kind: String { case impressions, pageViews, applications, accepted }

    let kind: Kind
    let count: Int
    /// Against the first step, 0 to 1.
    let width: Double
    /// Share of the step before; nil on the first step or after an empty one.
    let rate: Double?
    var id: Kind { kind }

    static func steps(_ numbers: FunnelNumbers, accepted: Int?) -> [StatsStep] {
        var counts: [(Kind, Int)] = [(.impressions, numbers.impressions), (.pageViews, numbers.pageViews), (.applications, numbers.applications)]
        if let accepted { counts.append((.accepted, accepted)) }
        let first = counts[0].1
        return counts.enumerated().map { index, step in
            let before = index > 0 ? counts[index - 1].1 : 0
            return StatsStep(kind: step.0, count: step.1, width: StatsBar.width(step.1, of: first), rate: before > 0 ? Double(step.1) / Double(before) : nil)
        }
    }
}

struct StatsBar: Equatable, Identifiable {
    let id: String
    let label: String
    /// Nil when the API hid it (fewer than 5 people).
    let value: Int?

    /// 0 to 1; a small number still shows.
    static func width(_ value: Int, of most: Int) -> Double {
        value > 0 && most > 0 ? min(1, max(0.02, Double(value) / Double(most))) : 0
    }

    static func buckets(_ distribution: WhoApplies.Distribution?, label: (String) -> String) -> [StatsBar] {
        (distribution?.buckets ?? []).map { bucket in
            let range = bucket.to.map { $0 == bucket.from ? "\($0)" : "\(bucket.from)–\($0)" } ?? "\(bucket.from)+"
            return StatsBar(id: range, label: label(range), value: PrivateCount(count: bucket.count, suppressed: bucket.suppressed).shown)
        }
    }

    static func hasNumbers(_ bars: [StatsBar]) -> Bool { bars.contains { ($0.value ?? 0) > 0 } }
    /// The API merges small groups; one group says nothing about age.
    static func compares(_ bars: [StatsBar]) -> Bool { bars.count > 1 && hasNumbers(bars) }
}

extension PrivateCount {
    var shown: Int? { suppressed ? nil : count }
}

/// One course of the period, the most viewed first.
struct StatsCourse: Equatable, Identifiable {
    let id: UUID
    let name: String
    /// Nil when the plan has no view numbers.
    var views: Int?
    var applications: Int
    var accepted: Int?
    var rate: Double? { views.flatMap { $0 > 0 ? Double(applications) / Double($0) : nil } }

    static func rows(funnel: [FunnelStats.Course]?, overview: [OverviewResponseCourseRow]) -> [StatsCourse] {
        var rows: [UUID: StatsCourse] = [:]
        for course in overview {
            guard let id = course.courseId else { continue }
            rows[id] = StatsCourse(id: id, name: course.name ?? "", applications: course.applications, accepted: course.acceptedViaApp)
        }
        for course in funnel ?? [] {
            rows[course.courseId, default: StatsCourse(id: course.courseId, name: course.name, applications: course.current.applications)].views = course.current.pageViews
        }
        return rows.values.filter { ($0.views ?? 0) > 0 || $0.applications > 0 }.sorted {
            if ($0.views ?? 0) != ($1.views ?? 0) { return ($0.views ?? 0) > ($1.views ?? 0) }
            if $0.applications != $1.applications { return $0.applications > $1.applications }
            return $0.name.compare($1.name, locale: Locale(identifier: "tr_TR")) == .orderedAscending
        }
    }
}

/// The statuses with a slice of their own; the rest is "Diğer" (nil).
struct StatsStatus: Equatable, Identifiable {
    let status: ApplicationStatus?
    let count: Int
    var id: String { status?.rawValue ?? "" }

    static func slices(_ byStatus: [String: Int]) -> [StatsStatus] {
        let own: [ApplicationStatus] = [.submitted, .inReview, .tryoutPending, .accepted, .rejected]
        let named = own.map { StatsStatus(status: $0, count: byStatus[$0.rawValue] ?? 0) }
        let rest = byStatus.values.reduce(0, +) - named.reduce(0) { $0 + $1.count }
        return (named + [StatsStatus(status: nil, count: rest)]).filter { $0.count > 0 }
    }
}
