import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct SearchRulesTests {
    @Test func dropsWhatTheApiRefuses() {
        var f = CourseSearchRequest()
        f.q = "  "
        f.types = [.music]
        f.gender = .female
        f.tryoutRequired = false
        f.grade = 5
        f.districtId = 3
        f.minPrice = 500
        f.maxPrice = 100
        f.sort = .distance
        f.discounted = false
        let n = f.normalized
        #expect(n == CourseSearchRequest(types: [.music], minPrice: 500))
    }

    @Test func freeHasNoPriceRange() {
        let n = CourseSearchRequest(free: true, discounted: true, minPrice: 1, maxPrice: 2).normalized
        #expect(n == CourseSearchRequest(free: true))
    }

    @Test func onePlaceAtATimeAndRounded() {
        var f = CourseSearchRequest(cityId: 6, districtId: 2)
        f.setPoint(latitude: 41.03712, longitude: 28.98519)
        #expect(f.cityId == nil && f.districtId == nil)
        #expect(f.lat == Decimal(string: "41.04") && f.lng == Decimal(string: "28.99"))
        #expect(f.effectiveSort == .distance)
        #expect(f.forList(page: 0).includeOnline == true)
        #expect(!f.forMap.hasPoint && f.forMap.includeOnline == nil)
    }

    @Test func onlineOnlyHasNoPlace() {
        #expect(CourseSearchRequest(deliveryModes: [.online], cityId: 6).normalized.cityId == nil)
    }

    @Test func filterButtonIgnoresTypeTextAndOrder() {
        #expect(!CourseSearchRequest(q: "voleybol", types: [.sports], sort: .price).hasFilters)
        #expect(CourseSearchRequest(age: 8).hasFilters)
        #expect(CourseSearchRequest().isUntouched)
    }
}

@Suite struct FinderAnswersTests {
    @Test func answersBecomeFilters() {
        var a = FinderAnswers()
        a.age = 9
        a.type = .sports
        a.branchIds = [7, 2]
        a.days = [7, 6]
        a.format = .group
        a.budget = .upTo(1000)
        let r = a.request
        #expect(r == CourseSearchRequest(types: [.sports], branchIds: [2, 7], lessonFormat: [.group], age: 9, days: [6, 7], maxPrice: 1000))
        #expect(a.extras == [.branch, .days, .budget, .format, .age])
        a.drop(.budget)
        #expect(a.request.maxPrice == nil)
    }

    @Test func ageMustFitThePerson() {
        #expect(FinderAnswers.validAge(17, for: .child) && !FinderAnswers.validAge(18, for: .child))
        #expect(FinderAnswers.validAge(18, for: .own) && !FinderAnswers.validAge(100, for: .own))
    }
}

@Suite struct CourseWeekTests {
    private func day(_ text: String) throws -> LocalDate { try #require(LocalDate(isoString: text)) }

    @Test func weekStartsOnMonday() throws {
        #expect(CourseWeekData.monday(of: try day("2026-12-27")) == (try day("2026-12-21")))
        #expect(CourseWeekData.monday(of: try day("2026-12-28")) == (try day("2026-12-28")))
        #expect(try day("2026-12-31").adding(days: 1) == (try day("2027-01-01")))
    }

    @Test func lessonsStayInsideTheCourseAndCarryAttendance() throws {
        let data = CourseWeekData(schedule: [ScheduleSlotResponse(dayOfWeek: 1, startTime: "17:00:00", endTime: "18:00:00"),
                                             ScheduleSlotResponse(dayOfWeek: 5, startTime: "10:00:00", endTime: "11:00:00")],
                                  startDate: nil, endDate: try day("2026-12-24"), events: [], attendance: [try day("2026-12-21"): false])
        let week = data.days(from: try day("2026-12-21"), today: try day("2026-12-27"))
        #expect(week.count == 7)
        #expect(week[0].blocks == [WeekBlock(id: "l-17:00-18:00", kind: .lesson(present: false), time: "17:00–18:00", start: "17:00")])
        #expect(week[4].blocks.isEmpty) // Friday is after the last day
    }
}
