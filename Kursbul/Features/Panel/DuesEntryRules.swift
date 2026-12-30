import Foundation
import KursbulKit
import Observation

typealias DuesStudent = DuesStudentsResponseStudent
typealias DuesPeriod = DuesStudentsResponsePeriod

/// Which period of a student is meant (web `duesEntry.ts`). Every student has their own periods: a year begins in the month they joined.
enum DuesEntryRules {
    /// The API takes at most this many periods in one save.
    static let mostPeriods = 36
    static let longestNote = 500

    /// The months of the picker, oldest first.
    static func months(_ students: [DuesStudent]) -> [LocalDate] {
        Array(Set(students.flatMap { ($0.periods ?? []).compactMap(\.start) })).sorted()
    }

    static let monthsOnScreen = 6

    /// Fixed groups of six from the oldest month, as on the web.
    static func monthGroups(_ students: [DuesStudent]) -> [[LocalDate]] {
        let all = months(students)
        return stride(from: 0, to: all.count, by: monthsOnScreen).map { Array(all[$0..<min($0 + monthsOnScreen, all.count)]) }
    }

    /// The month the page opens on: this month, else the last one before it, else the first.
    static func openingMonth(_ months: [LocalDate], today: LocalDate) -> LocalDate? {
        months.last { $0 <= today } ?? months.first
    }

    /// The period of a student the page is about: `start` for a month, a term or a lesson; the running one for a year.
    static func period(of student: DuesStudent, billing: BillingPeriod?, start: LocalDate?, today: LocalDate) -> DuesPeriod? {
        let all = student.periods ?? []
        switch billing {
        case .oneTime: return all.first
        case .yearly: return all.first { isRunning($0, today) } ?? all.first { isFuture($0, today) } ?? all.last
        default: return all.first { $0.start == start }
        }
    }

    /// Unpaid periods before the one on the page, over all students: a student who owes last month must not look fine this month.
    static func earlierUnpaid(_ students: [DuesStudent], billing: BillingPeriod?, start: LocalDate?, today: LocalDate) -> Int {
        students.reduce(0) { sum, student in
            guard let edge = period(of: student, billing: billing, start: start, today: today)?.start ?? start else { return sum }
            return sum + (student.periods ?? []).filter { $0.paid == nil && !isFuture($0, today) && ($0.start.map { $0 < edge } ?? false) }.count
        }
    }

    static func isFuture(_ period: DuesPeriod, _ today: LocalDate) -> Bool { period.start.map { $0 > today } ?? false }

    private static func isRunning(_ period: DuesPeriod, _ today: LocalDate) -> Bool {
        guard let start = period.start else { return true }
        return start <= today && (period.end ?? start) >= today
    }
}

/// The words of one row under Ödenmeyenler.
extension DuesStatusResponse {
    /// "06.12.2026 dersi ve 2 ders daha", or the period that is not paid.
    var unpaidText: String {
        guard let since = unpaidSince else { return periodText(billingPeriod, currentPeriodStart, currentPeriodEnd) }
        let first = String(localized: "dues.lessonOf \(numericDay(since))")
        let more = (unpaidLessons ?? 1) - 1
        return more > 0 ? "\(first) \(String(localized: "dues.moreLessons \(more)"))" : first
    }

    /// The whole debt; with the price of one lesson when it is for more than one: "₺60 (3 × ₺20)".
    var debtText: String {
        guard let open = openAmount, let count = unpaidLessons, count > 1 else { return moneyText(openAmount ?? amount) }
        return amount == nil ? moneyText(open) : "\(moneyText(open)) (\(count) × \(moneyText(amount)))"
    }

    var lastPaidText: String {
        guard let start = lastPaidPeriodStart else { return String(localized: "dues.neverPaid") }
        return String(localized: "dues.lastPaid \(periodText(billingPeriod, start, paidUntil))")
    }
}

/// What is typed for one student and not saved yet.
struct DuesDraft: Identifiable, Equatable {
    let id: UUID
    let name: String
    /// Oldest first. A one-time fee has one without days.
    let periods: [DuesPeriod]
    var amount: String
    var paidOn: LocalDate
    var note = ""
    /// Why the last save of this student failed.
    var failure: APIError?

    var value: Decimal? { try? AmountInput.read(amount).get() }

    func record() -> DuesRecordRequest { DuesRecordRequest(studentId: id, amount: value, paidOn: paidOn, note: cleanNote) }

    func request(_ billing: BillingPeriod?) -> DuesMultiPeriodRequest {
        DuesMultiPeriodRequest(studentId: id, periods: periods.compactMap(\.start), periodEnds: billing == .perTerm ? periods.compactMap(\.end) : nil,
                               amount: value, paidOn: paidOn, note: cleanNote)
    }

    private var cleanNote: String? {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

/// Saves the payments one student after the other. A student who was saved leaves the list, so nobody is saved twice.
@MainActor
@Observable
final class DuesEntryModel {
    var drafts: [DuesDraft]
    private(set) var isSaving = false
    private(set) var savedSome = false
    /// A problem that would stop every student (connection, sign-in, plan).
    var failure: APIError?

    init(drafts: [DuesDraft]) { self.drafts = drafts }

    var isReady: Bool {
        !isSaving && !drafts.isEmpty && drafts.allSatisfy {
            $0.value != nil && $0.note.count <= DuesEntryRules.longestNote && (1...DuesEntryRules.mostPeriods).contains($0.periods.count)
        }
    }

    var total: Decimal { drafts.reduce(0) { $0 + ($1.value ?? 0) * Decimal($1.periods.count) } }

    /// True when every student was saved.
    func save(_ send: (DuesDraft) async throws -> Void) async -> Bool {
        guard isReady else { return false }
        isSaving = true
        defer { isSaving = false }
        for draft in drafts {
            do {
                try await send(draft)
                savedSome = true
                drafts.removeAll { $0.id == draft.id }
            } catch {
                let problem = error as? APIError ?? .invalidResponse
                if Self.stopsAll(problem) { failure = problem; return false }
                if let i = drafts.firstIndex(where: { $0.id == draft.id }) { drafts[i].failure = problem }
            }
        }
        return drafts.isEmpty
    }

    static func stopsAll(_ error: APIError) -> Bool {
        guard case .server(let answer) = error else { return true }
        return [401, 403, 429].contains(answer.status) || answer.status >= 500
    }
}
