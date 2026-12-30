import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct SearchTagTests {
    @Test func everyFilterGetsAPillThatTakesOnlyItselfAway() {
        var f = CourseSearchRequest(types: [.sports])
        f.age = 9
        f.days = [6, 7]
        f.lessonFormat = [.group, .oneToOne]
        f.freeTrial = true
        f.minPrice = 100
        f.maxPrice = 500
        let tags = f.tags(place: nil)
        #expect(tags.map(\.id) == ["age", "days", "freeTrial", "minPrice", "maxPrice", "format-group", "format-oneToOne"])
        for tag in tags {
            var left = f
            tag.remove(&left)
            #expect(left.tags(place: nil).map(\.id) == tags.map(\.id).filter { $0 != tag.id })
        }
    }

    @Test func everyFilterOffMeansNoFilter() {
        var f = CourseSearchRequest(cityId: 16)
        f.equipment = knownCases(EquipmentFilter.self).first
        f.accessibilityFeatures = Array(knownCases(AccessibilityFeature.self).prefix(2))
        f.minSessionsPerWeek = 2
        f.dateFrom = LocalDate(isoString: "2026-10-01")
        for tag in f.tags(place: "Bursa") { tag.remove(&f) }
        #expect(!f.hasFilters)
    }

    /// The types stand on the page itself.
    @Test func typesHaveNoPill() { #expect(CourseSearchRequest(types: [.music]).tags(place: nil).isEmpty) }

    @Test func theDistanceGrowsUntilTheWidest() {
        var f = CourseSearchRequest()
        #expect(f.widerRadius == nil)
        f.setPoint(latitude: 41, longitude: 29)
        #expect(f.widerRadius == 20)
        f.radiusKm = 50
        #expect(f.widerRadius == nil)
    }
}

@Suite struct ProviderDraftTests {
    @Test func nothingIsSentWithoutItsQuestion() {
        var draft = ProviderDraft()
        draft.request.name = "  Örnek Kulüp "
        draft.request.disabilityTypes = [.other]
        draft.request.disabilityOtherText = "Not"
        draft.request.monthlySummaryEmail = true
        draft.setSocial("instagram", " https://instagram.com/ornek ")
        draft.setSocial("x", "  ")
        draft.people = [.init(value: KeyPersonRequest(name: " Ada Örnek ", title: "")), .init(value: KeyPersonRequest(name: ""))]
        let body = draft.cleaned(decidesEmail: false)
        #expect(body.name == "Örnek Kulüp")
        #expect(body.disabilityTypes == [] && body.disabilityOtherText == nil)
        #expect(body.monthlySummaryEmail == nil)
        #expect(body.socialLinks == ["instagram": "https://instagram.com/ornek"])
        #expect(body.keyPeople == [KeyPersonRequest(name: "Ada Örnek")])
    }

    @Test func onlyClubsAndSchoolsHaveKeyPeople() {
        var draft = ProviderDraft()
        draft.request.providerType = .individual
        draft.people = [.init(value: KeyPersonRequest(name: "Ada Örnek"))]
        #expect(draft.cleaned(decidesEmail: true).keyPeople == [])
    }

    /// Typing in an empty field and clearing it again is no change.
    @Test func aClearedLinkIsNoChange() {
        var draft = ProviderDraft()
        draft.setSocial("x", "a")
        draft.setSocial("x", "")
        #expect(draft == ProviderDraft())
    }
}

@Suite struct JoinCodeDaysTests {
    @Test func theLastDayRunsToItsEndInTurkey() throws {
        let day = try #require(LocalDate(isoString: "2027-01-15"))
        #expect(JoinCodeDays.day(JoinCodeDays.instant(day)) == day)
        #expect(JoinCodeDays.instant(day).ISO8601Format() == "2027-01-15T20:59:00Z")
        #expect(JoinCodeDays.last(day) == day.adding(days: 179))
    }
}
