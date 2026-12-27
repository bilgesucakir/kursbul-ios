import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct PanelListQueriesTests {
    @Test func newApplicationsStartWithTheOldest() {
        var query = ApplicationsQuery()
        #expect(query.sort == .newest && !query.isFiltered)
        query.status = .new
        #expect(query.sort == .oldest && query.apiStatus == nil)
        query.sort = .nameAsc
        query.status = .one(.accepted)
        #expect(query.sort == .newest && query.apiStatus == .accepted)
        query.courseId = UUID()
        query.clear()
        #expect(!query.isFiltered)
        #expect(!ApplicationsQuery.statuses.contains(.one(.courseDeleted)))
    }

    @Test func paymentDatesBelongToThePayments() throws {
        var query = DuesQuery(list: .payments, text: "Ece", courseId: UUID())
        query.paidOn = DayRange(from: try #require(LocalDate(isoString: "2026-12-01")), to: try #require(LocalDate(isoString: "2026-12-27")))
        query.list = .unpaid
        #expect(query.paidOn == nil && query.text == "Ece" && query.courseId != nil)
    }

    @Test func lateLoansAreOpenOnes() {
        var query = EquipmentQuery(text: "top")
        query.list = .loans
        #expect(query.text.isEmpty && !query.isFiltered && query.apiLoanStatus == .open)
        query.loanStatus = .late
        #expect(query.isFiltered && query.apiLoanStatus == .open)
        query.clear()
        #expect(query.loanStatus == .open)
    }

    @Test func namesInTurkishOrder() {
        let names = ["Zeynep Ak", "Işık Can", "Çiğdem Er", "Cem Oral"]
        var query = NameQuery()
        #expect(query.apply(to: names) { $0 } == ["Cem Oral", "Çiğdem Er", "Işık Can", "Zeynep Ak"])
        query.sort = .nameDesc
        #expect(query.apply(to: names) { $0 }.first == "Zeynep Ak")
        query.text = "çiğ"
        #expect(query.apply(to: names) { $0 } == ["Çiğdem Er"])
    }

    /// No sort may show its raw value.
    @Test func everySortHasAName() {
        func check<Sort: RawRepresentable>(_ sorts: [Sort]) where Sort.RawValue == String {
            for sort in sorts {
                let key = "enum.\(Sort.self).\(sort.rawValue)"
                #expect(String(localized: String.LocalizationValue(key)) != key)
            }
        }
        check(CourseSort.allCases)
        check(ApplicationSort.allCases)
        check(ConversationSort.allCases)
        check(StudentsQuery.sorts)
        check(DuesQuery.unpaidSorts)
        check(DuesQuery.paymentSorts)
        check(EquipmentQuery.itemSorts)
        check(EquipmentQuery.loanSorts)
        check(NameQuery.Order.allCases)
    }
}
