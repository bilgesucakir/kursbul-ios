import Foundation
import KursbulKit
import MapKit
import Testing
@testable import Kursbul

@Suite struct DayAndPlaceTests {
    private let turkish = Locale(identifier: "tr_TR")
    private func at(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

    @Test func daysAreTurkish() throws {
        let now = try at("2026-12-27T10:00:00Z")
        // 21:30 UTC is already the next day in Istanbul.
        #expect(DayText.clock(try at("2026-12-26T21:30:00Z"), locale: turkish) == "00:30")
        #expect(DayText.short(try at("2026-12-26T21:30:00Z"), now: now, locale: turkish) == "00:30")
        #expect(DayText.short(try at("2026-12-09T10:00:00Z"), now: now, locale: turkish) == "9 Ara")
        #expect(DayText.heading(try at("2026-12-09T10:00:00Z"), now: now, locale: turkish) == "9 Aralık")
        #expect(DayText.heading(try at("2025-12-09T10:00:00Z"), now: now, locale: turkish) == "9 Aralık 2025")
    }

    @Test func groupsKeepTheOrder() throws {
        let days = [try at("2026-12-25T10:00:00Z"), try at("2026-12-25T12:00:00Z"), try at("2026-12-26T10:00:00Z")]
        #expect(DayGroup.groups(days, date: { $0 }).map(\.items.count) == [2, 1])
        #expect(DayGroup.groups([Date](), date: { $0 }).isEmpty)
    }

    @Test func duesDays() {
        let december = LocalDate(year: 2026, month: 12, day: 1), february = LocalDate(year: 2026, month: 2, day: 1)
        #expect(DayText.duesDays(from: 1, to: 5, periodStart: december, locale: turkish) == "1-5 Aralık")
        #expect(DayText.duesDays(from: 25, to: 31, periodStart: february, locale: turkish) == "25-28 Şubat")
        #expect(DayText.duesDays(from: 30, to: 31, periodStart: february, locale: turkish) == "28 Şubat")
        #expect(DayText.duesDays(from: 1, to: 5, periodStart: nil, locale: turkish) == "1-5")
    }

    @Test func socialLinks() {
        let links = SocialLink.links(["x": "http://x.com/ornek", "instagram": "https://www.instagram.com/ornekspor/", "linkedin": "https://linkedin.com/company/ornek",
                                      "other": "https://www.ornek.test/a", "youtube": "javascript:alert(1)"])
        #expect(links.map(\.handle) == ["@ornekspor", "ornek", "ornek.test/a"])
    }

    @Test func wideViewsAskForClusters() {
        func region(_ height: Double, _ width: Double) -> MKCoordinateRegion {
            MKCoordinateRegion(center: .init(latitude: 41, longitude: 29), span: .init(latitudeDelta: height, longitudeDelta: width))
        }
        #expect(!MapArea.isTooWide(region(0.4, 0.4)))
        #expect(MapArea.isTooWide(region(1.5, 0.8)))
        #expect(MapArea.zoom(of: region(10, 16)) == 5)
        let world = MapArea.bounds(of: region(200, 400))
        #expect(world.maxLng == 180)
        #expect(MapArea.region(around: []) == nil)
    }
}
