import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct TermRulesTests {
    private func day(_ text: String) throws -> LocalDate { try #require(LocalDate(isoString: text)) }

    @Test func aTermIsWholeMonthsAndKeepsItsLength() throws {
        var term = TermMonths(monthOf: try day("2026-12-27"))
        let december = TermMonths(from: try day("2026-12-01"), to: try day("2026-12-31"))
        #expect(term == december)
        term.finish(in: try day("2027-02-01"))
        let february = try day("2027-02-28")
        #expect(term.end == february)
        term.move(to: try day("2026-03-01"))
        let spring = TermMonths(from: try day("2026-03-01"), to: try day("2026-05-31"))
        #expect(term == spring)
        let last = try day("2028-02-01")
        #expect(term.ends.count == 24 && term.ends.last == last)
    }

    @Test func anOldTermStaysInTheList() throws {
        let old = try day("2020-09-01"), today = try day("2026-12-27")
        let months = TermMonths.starts(around: today, chosen: old)
        #expect(months.first == old && months.count == 50)
        #expect(TermMonths.starts(around: today, chosen: today).count == 49)
    }

    @Test func aTermReadsAsItsMonths() throws {
        let tr = Locale(identifier: "tr_TR")
        #expect(termText(try day("2026-03-01"), try day("2026-05-31"), locale: tr) == "Mart – Mayıs 2026")
        #expect(termText(try day("2026-09-01"), try day("2027-01-31"), locale: tr) == "Eylül 2026 – Ocak 2027")
        #expect(termText(try day("2026-03-01"), try day("2026-03-31"), locale: tr) == "Mart 2026")
        #expect(termText(try day("2026-03-10"), try day("2026-05-31"), locale: tr) == nil)
    }
}
