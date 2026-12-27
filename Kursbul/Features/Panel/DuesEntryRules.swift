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

    static func isFuture(_ period: DuesPeriod, _ today: LocalDate) -> Bool { period.start.map { $0 > today } ?? false }

    private static func isRunning(_ period: DuesPeriod, _ today: LocalDate) -> Bool {
        guard let start = period.start else { return true }
        return start <= today && (period.end ?? start) >= today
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
