import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@MainActor
@Suite struct DuesEntryRulesTests {
    private func day(_ text: String) throws -> LocalDate { try #require(LocalDate(isoString: text)) }
    private func student(_ periods: [DuesPeriod]) -> DuesStudent { DuesStudent(studentId: UUID(), firstName: "Beren", lastName: "Bulut", passive: false, amount: 1800, periods: periods) }
    private func draft(_ name: String, _ amount: String = "1.800", _ periods: [DuesPeriod] = [DuesPeriod()]) throws -> DuesDraft {
        DuesDraft(id: UUID(), name: name, periods: periods, amount: amount, paidOn: try day("2026-12-20"))
    }

    @Test func aYearIsTheStudentsOwnTwelveMonths() throws {
        let old = DuesPeriod(start: try day("2025-09-01"), end: try day("2026-08-31"))
        let running = DuesPeriod(start: try day("2026-09-01"), end: try day("2027-08-31"))
        let march = DuesPeriod(start: try day("2026-03-01"), end: try day("2027-02-28"))
        let coming = DuesPeriod(start: try day("2027-02-01"), end: try day("2028-01-31"))
        let today = try day("2026-12-27")
        let first = DuesEntryRules.period(of: student([old, running]), billing: .yearly, start: today, today: today)
        let second = DuesEntryRules.period(of: student([march]), billing: .yearly, start: today, today: today)
        let third = DuesEntryRules.period(of: student([coming]), billing: .yearly, start: today, today: today)
        #expect(first == running && second == march && third == coming)
        #expect(DuesEntryRules.isFuture(coming, today) && !DuesEntryRules.isFuture(running, today))
        let sent = try draft("Beren", "9000", [running]).request(.yearly).periods
        let own = try day("2026-09-01")
        #expect(sent == [own])
    }

    @Test func aMonthIsTheChosenOne() throws {
        let november = DuesPeriod(start: try day("2026-11-01"), end: try day("2026-11-30"))
        let december = DuesPeriod(start: try day("2026-12-01"), end: try day("2026-12-31"))
        let january = DuesPeriod(start: try day("2027-01-01"), end: try day("2027-01-31"))
        let students = [student([november, december]), student([december, january])]
        let months = DuesEntryRules.months(students)
        #expect(months == [november.start, december.start, january.start])
        #expect(DuesEntryRules.openingMonth(months, today: try day("2026-12-27")) == december.start)
        #expect(DuesEntryRules.period(of: students[1], billing: .monthly, start: november.start, today: try day("2026-12-27")) == nil)
    }

    @Test func whatIsOwedFromBeforeIsCounted() throws {
        let october = DuesPeriod(start: try day("2026-10-01"), end: try day("2026-10-31"))
        let november = DuesPeriod(start: try day("2026-11-01"), end: try day("2026-11-30"))
        let december = DuesPeriod(start: try day("2026-12-01"), end: try day("2026-12-31"))
        let students = [student([october, november, december]), student([december])]
        let today = try day("2026-12-27")
        #expect(DuesEntryRules.earlierUnpaid(students, billing: .monthly, start: december.start, today: today) == 2)
        #expect(DuesEntryRules.earlierUnpaid(students, billing: .monthly, start: october.start, today: today) == 0)
    }

    @Test func anUnpaidRowSaysTheLessonsAndTheWholeDebt() throws {
        var row = DuesStatusResponse(overdue: true, late: true)
        row.billingPeriod = .perSession
        row.amount = 20
        row.unpaidSince = try day("2026-12-06")
        row.unpaidLessons = 3
        row.openAmount = 60
        #expect(row.unpaidText.contains("06.12.2026") && row.unpaidText.contains("2"))
        #expect(row.debtText == "\(moneyText(60)) (3 × \(moneyText(20)))")
        row.unpaidLessons = 1
        row.openAmount = 20
        #expect(row.debtText == moneyText(20) && !row.unpaidText.contains("ders daha"))
    }

    @Test func aTermSendsItsLastDay() throws {
        let term = DuesPeriod(start: try day("2026-10-01"), end: try day("2026-12-31"))
        let one = try draft("Beren", "1.800", [term])
        let last = try day("2026-12-31")
        #expect(one.request(.perTerm).periodEnds == [last] && one.request(.monthly).periodEnds == nil)
        #expect(one.request(.perTerm).amount == 1800)
    }

    @Test func everyStudentKeepsTheirOwnDateAndAmount() async throws {
        var late = try draft("Can", "950,50")
        late.paidOn = try day("2026-12-05")
        late.note = "  elden  "
        let model = DuesEntryModel(drafts: [try draft("Beren"), late])
        #expect(model.isReady && model.total == Decimal(string: "2750.5"))
        var sent: [DuesRecordRequest] = []
        #expect(await model.save { sent.append($0.record()) })
        #expect(sent.map(\.amount) == [1800, Decimal(string: "950.5")] && sent.map(\.note) == [nil, "elden"])
        #expect(sent[1].paidOn == late.paidOn)
    }

    @Test func aRefusedStudentStaysTheOthersAreSaved() async throws {
        let model = DuesEntryModel(drafts: [try draft("Beren"), try draft("Can"), try draft("Deniz")])
        let done = await model.save { if $0.name == "Can" { throw APIError.server(ServerError(status: 409, code: "DUES_ALREADY_RECORDED")) } }
        #expect(!done && model.savedSome && model.drafts.map(\.name) == ["Can"] && model.drafts[0].failure != nil && model.failure == nil)
    }

    @Test func aLostConnectionStopsAtOnce() async throws {
        let model = DuesEntryModel(drafts: [try draft("Beren"), try draft("Can")])
        var tries = 0
        #expect(await model.save { _ in tries += 1; throw APIError.server(ServerError(status: 503, code: .serverBusy)) } == false)
        #expect(tries == 1 && model.drafts.count == 2 && model.failure != nil)
    }

    @Test func nothingIsSavedWithoutAnAmount() throws {
        #expect(!DuesEntryModel(drafts: [try draft("Beren", "")]).isReady)
        #expect(!DuesEntryModel(drafts: [try draft("Beren", "1,8,0")]).isReady)
    }
}
