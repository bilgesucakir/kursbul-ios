import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct StatsRulesTests {
    private let turkish = Locale(identifier: "tr_TR")

    private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value { try JSONDecoder().decode(type, from: Data(json.utf8)) }

    @Test func periodsEndToday() throws {
        let today = try #require(LocalDate(isoString: "2026-12-27"))
        #expect(StatsSpan.week.range(today: today).from.isoString == "2026-12-21")
        #expect(StatsSpan.month.range(today: today).from.isoString == "2026-11-28")
        #expect(StatsSpan.allCases.filter(\.isByMonth) == [.year])
    }

    @Test func changes() {
        #expect(StatsChange.percent(118, 100, locale: turkish) == StatsChange(text: "+%18", isDown: false))
        #expect(StatsChange.percent(97, 100, locale: turkish)?.isDown == true)
        #expect(StatsChange.percent(5, 0) == nil)
        #expect(StatsChange.count(7, 3, locale: turkish).text == "+4")
        #expect(StatsChange.count(3, 3, locale: turkish) == StatsChange(text: "0", isDown: false))
    }

    @Test func steps() throws {
        let numbers = try decode(FunnelNumbers.self, #"{"impressions":1000,"pageViews":250,"contactTaps":0,"applyStarts":0,"applications":0}"#)
        let steps = StatsStep.steps(numbers, accepted: 0)
        #expect(steps.map(\.kind) == [.impressions, .pageViews, .applications, .accepted])
        #expect(steps.map(\.width) == [1, 0.25, 0, 0])
        #expect(steps.map(\.rate) == [nil, 0.25, 0, nil])
        #expect(StatsStep.steps(numbers, accepted: nil).count == 3)
        #expect(StatsBar.width(1, of: 1000) == 0.02)
    }

    @Test func smallGroupsStayHidden() throws {
        let ages = try decode(WhoApplies.Distribution.self, #"""
        {"total":{"count":20,"suppressed":false},"buckets":[{"from":6,"to":9,"count":14,"suppressed":false},{"from":10,"to":10,"count":null,"suppressed":true},{"from":18,"to":null,"count":6,"suppressed":false}]}
        """#)
        let bars = StatsBar.buckets(ages) { $0 }
        #expect(bars.map(\.label) == ["6–9", "10", "18+"])
        #expect(bars.map(\.value) == [14, nil, 6])
        #expect(StatsBar.compares(bars))
        #expect(!StatsBar.compares(Array(bars.prefix(1))))
        #expect(StatsBar.buckets(nil) { $0 }.isEmpty)
    }

    /// A kurum without sports or Eğitim courses gets null for those parts.
    @Test func partsThatDoNotApplyAreNull() throws {
        let who = try decode(WhoApplies.self, #"""
        {"period":{"from":"2026-12-01","to":"2026-12-27"},"ageDistribution":null,"gradeDistribution":null,"genderSplit":null,"supportNeeds":{"applicants":{"count":null,"suppressed":true},"withSupportNeeds":{"count":null,"suppressed":true}}}
        """#)
        #expect(who.genderSplit == nil && who.ageDistribution == nil)
    }

    @Test func coursesMostViewedFirst() throws {
        let a = UUID(), b = UUID(), c = UUID()
        func row(_ id: UUID, _ name: String, _ applications: Int) -> OverviewResponseCourseRow {
            OverviewResponseCourseRow(courseId: id, name: name, acceptedViaApp: 1, applications: applications, submitted: 0, inReview: 0, leftOrRemoved: 0, saveCount: 0, popularityRank: 0)
        }
        let overview = [row(a, "Yoga", 2), row(b, "Çim Hokeyi", 2), row(c, "Boş", 0)]
        #expect(StatsCourse.rows(funnel: nil, overview: overview).map(\.name) == ["Çim Hokeyi", "Yoga"])
        let funnel = try decode([FunnelStats.Course].self, #"""
        [{"courseId":"\#(a.uuidString)","name":"Yoga","current":{"impressions":9,"pageViews":8,"contactTaps":0,"applyStarts":0,"applications":2}}]
        """#)
        let rows = StatsCourse.rows(funnel: funnel, overview: overview)
        #expect(rows.map(\.name) == ["Yoga", "Çim Hokeyi"])
        #expect(rows[0].rate == 0.25 && rows[1].rate == nil)
    }

    @Test func otherStatusesAreOneSlice() {
        let slices = StatsStatus.slices(["SUBMITTED": 3, "ACCEPTED": 2, "WITHDRAWN": 1, "LEFT": 1, "REJECTED": 0])
        #expect(slices.map(\.status) == [.submitted, .accepted, nil])
        #expect(slices.map(\.count) == [3, 2, 2])
    }

    @Test func plans() throws {
        func membership(_ plan: String, enforce: Bool, on: Bool) throws -> MembershipDetail {
            try decode(MembershipDetail.self, #"{"state":"ACTIVE","planCode":"\#(plan)","entitlements":[{"key":"DUES","enabled":\#(on)}],"enforce":\#(enforce)}"#)
        }
        let starter = try membership("STARTER", enforce: false, on: true)
        #expect(PlanRules.hides("DUES", in: starter))
        #expect(!PlanRules.hides("EXPORT_EXCEL", in: starter))
        let open = try membership("PRO", enforce: false, on: false), enforced = try membership("PRO", enforce: true, on: false)
        #expect(!PlanRules.hides("DUES", in: open))
        #expect(PlanRules.hides("DUES", in: enforced))
        #expect(!PlanRules.hides("DUES", in: nil))
    }
}
