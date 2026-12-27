import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct OwnListRulesTests {
    /// Newest first, as from the API.
    private var courses: [MyCourseResponse] {
        [MyCourseResponse(courseType: .sports, courseName: "Yüzme", providerName: "Örnek Spor", applicantFirstName: "Alp", applicantLastName: "Işık"),
         MyCourseResponse(courseType: .music, courseName: "Piyano", providerName: "Müzik Evi", applicantFirstName: "Derin", applicantLastName: "Işık"),
         MyCourseResponse(courseType: .sports, courseName: "Çim Hokeyi", providerName: "Örnek Spor", applicantFirstName: "Derin", applicantLastName: "Işık")]
    }

    private func names(_ change: (inout OwnListQuery) -> Void) -> [String] {
        var query = OwnListQuery()
        change(&query)
        return query.apply(to: courses).compactMap(\.courseName)
    }

    @Test func searchReadsCourseKurumAndStudentWithoutTurkishLetters() {
        #expect(names { $0.text = "yuzme" } == ["Yüzme"])
        #expect(names { $0.text = "MÜZİK" } == ["Piyano"])
        #expect(names { $0.text = "derin isik" } == ["Piyano", "Çim Hokeyi"])
        #expect(names { $0.text = "  " }.count == 3)
        #expect(names { $0.text = "keman" }.isEmpty)
    }

    @Test func filtersWorkTogether() {
        #expect(names { $0.type = .sports; $0.student = "Derin Işık" } == ["Çim Hokeyi"])
        #expect(names { $0.provider = "Müzik Evi" } == ["Piyano"])
    }

    @Test func orders() {
        #expect(names { $0.sort = .oldest } == ["Çim Hokeyi", "Piyano", "Yüzme"])
        #expect(names { $0.sort = .nameAsc } == ["Çim Hokeyi", "Piyano", "Yüzme"])
        #expect(names { $0.sort = .nameDesc } == ["Yüzme", "Piyano", "Çim Hokeyi"])
    }

    @Test func offersOnlyWhatIsInTheList() {
        let choices = OwnListChoices(courses)
        #expect(choices.types == [.sports, .music])
        #expect(choices.students == ["Alp Işık", "Derin Işık"])
        #expect(choices.providers == ["Müzik Evi", "Örnek Spor"])
    }

    @Test func applicationsAlsoHaveAStatus() {
        let applications = [ApplicationStatus.accepted, .submitted].map { ApplicationSummaryResponse(id: UUID(), status: $0, courseName: "Yoga", applicantAge: 9) }
        var query = OwnListQuery()
        query.status = .submitted
        #expect(query.apply(to: applications).map(\.status) == [.submitted])
        #expect(OwnListChoices(applications).statuses == [.submitted, .accepted])
        query.clearFilters()
        #expect(!query.isNarrowed && query.apply(to: applications).count == 2)
    }

    @Test func readsEveryPage() async throws {
        let all = try await everyPage { page in PagedResponse(items: [page], page: page, size: 1, totalElements: 3, totalPages: 3) }
        #expect(all == [0, 1, 2])
    }
}
