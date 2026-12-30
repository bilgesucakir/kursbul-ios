import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct PanelRulesTests {
    private func day(_ text: String) throws -> LocalDate { try #require(LocalDate(isoString: text)) }
    private func at(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

    private func membership(_ plan: String, state: String = "ACTIVE", enforce: Bool = false) throws -> MembershipDetail {
        try JSONDecoder().decode(MembershipDetail.self, from: Data(#"{"state":"\#(state)","planCode":"\#(plan)","entitlements":[{"key":"MAX_COURSES","enabled":true,"limit":50}],"enforce":\#(enforce)}"#.utf8))
    }

    // MARK: Pages by plan and role

    @Test func theStarterPlanHidesTheProfessionalPages() throws {
        let starter = try membership("STARTER"), pro = try membership("PRO")
        let shown = PanelPageID.allCases.filter { PlanRules.shows($0, role: .owner, in: starter) }
        #expect(Set(shown) == [.courses, .applications, .messages, .info, .locations, .membership, .stats, .settings, .help])
        #expect(PanelPageID.allCases.allSatisfy { PlanRules.shows($0, role: .owner, in: pro) })
        #expect(PanelPageID.allCases.allSatisfy { PlanRules.shows($0, role: .owner, in: nil) })
    }

    @Test func onlyTheManagerSeesTheSettings() throws {
        let pro = try membership("PRO")
        #expect(!PlanRules.shows(.settings, role: .staff, in: pro) && !PlanRules.shows(.settings, role: nil, in: pro))
        #expect(PlanRules.shows(.team, role: .staff, in: pro))
    }

    @Test func limitsComeFromTheComparisonOnStarter() throws {
        #expect(PlanRules.limit("MAX_COURSES", in: try membership("STARTER")) == 10)
        #expect(PlanRules.limit("MAX_MANAGERS", in: try membership("STARTER")) == 1)
        #expect(PlanRules.limit("MAX_LOCATIONS", in: try membership("PRO", state: "NONE")) == 2)
        #expect(PlanRules.limit("MAX_COURSES", in: try membership("PRO")) == nil)
        #expect(PlanRules.limit("MAX_COURSES", in: try membership("PRO", enforce: true)) == 50)
    }

    // MARK: Lessons

    private let slots = [ScheduleSlotResponse(dayOfWeek: 3, startTime: "18:00:00", endTime: "19:00:00"),
                         ScheduleSlotResponse(dayOfWeek: 1, startTime: "09:30:00", endTime: "10:30:00")]

    @Test func lessonsAreOnTheTurkishClockAndInsideTheCourse() throws {
        let monday = try day("2026-12-21")
        let week = LessonRules.week(slots, from: monday, start: nil, end: nil)
        #expect(week.map(\.start) == ["09:30", "18:00"])
        #expect(week.first?.startsAt == (try at("2026-12-21T06:30:00Z")))
        let late = LessonRules.week(slots, from: monday, start: try day("2026-12-22"), end: nil)
        #expect(late.map(\.day) == [try day("2026-12-23")])
        let now = try at("2026-12-22T10:00:00Z")
        #expect(week.map { $0.hasStarted(now) } == [true, false])
    }

    @Test func thePickerOpensOnTheLastLessonThatStarted() throws {
        let onlyWednesday = [slots[0]]
        let tuesday = try day("2026-12-22"), now = try at("2026-12-22T10:00:00Z")
        #expect(LessonRules.firstWeek(onlyWednesday, start: nil, end: nil, today: tuesday, now: now) == (try day("2026-12-14")))
        #expect(LessonRules.firstWeek(slots, start: nil, end: nil, today: tuesday, now: now) == (try day("2026-12-21")))
        #expect(LessonRules.firstWeek(slots, start: nil, end: try day("2026-06-17"), today: tuesday, now: now) == (try day("2026-06-15")))
    }

    @Test func aNewDayKeepsTicksAndNotes() {
        let stays = UUID(), leaves = UUID(), new = UUID()
        let old = [AttendanceRowState(id: stays, name: "Deniz Örnek", present: true, note: " geç geldi "), AttendanceRowState(id: leaves, name: "Ada Örnek")]
        let rows = AttendanceRowState.merge(old, with: [RosterStudentResponse(id: stays, firstName: "Deniz", lastName: "Örnek", passive: false),
                                                        RosterStudentResponse(id: new, firstName: "Can", lastName: "Örnek", passive: false)])
        #expect(rows.map(\.id) == [stays, new] && rows.map(\.present) == [true, false])
        #expect(rows[0].entry.note == "geç geldi" && rows[1].entry.note == nil)
    }

    // MARK: The course that is sent

    @Test func everyApproachKeepsAdaptationsAndCompanion() {
        var form = CourseRequest.blank
        form.adaptationsText = " İşaret dili "
        form.companionAllowed = true
        form.disabilityTypes = [.hearing]
        let sent = form.sendable
        #expect(sent.adaptationsText == "İşaret dili" && sent.companionAllowed == true && sent.disabilityTypes == [])
    }

    @Test func whatTheTypeDoesNotHaveIsLeftOut() {
        var form = CourseRequest.blank
        form.type = .education
        (form.ageMin, form.gradeMin, form.gradeMax, form.para, form.tryoutRequired, form.gender) = (6, 1, 4, true, true, .female)
        let school = form.sendable
        #expect(school.ageMin == nil && school.gradeMin == 1 && school.para == false && school.tryoutRequired == false && school.gender == .all)
        form.type = .sports
        let sport = form.sendable
        #expect(sport.ageMin == 6 && sport.gradeMin == nil && sport.para == true && sport.gender == .female)
        form.free = true
        (form.priceAmount, form.discountType, form.discountValue) = (100, .percent, 10)
        #expect(form.sendable.priceAmount == nil && form.sendable.discountType == nil && form.sendable.discountValue == nil)
    }

    // MARK: Texts and links

    @Test func apiCodesHaveTheirOwnWords() {
        func key(_ code: String) -> String { panelErrorText(.server(ServerError(status: 409, code: ErrorCode(rawValue: code)))).key }
        #expect(key("LOCATION_IN_USE") == "err.LOCATION_IN_USE" && key("LAST_OWNER") == "err.LAST_OWNER")
        #expect(key("SOMETHING_NEW") == "error.generic")
    }

    @Test func theWeeklyListOpensTheSearch() {
        func target(_ query: String) -> NotificationTarget? {
            NotificationResponse(id: UUID(), type: .newCourseMatch, payload: ["searchQuery": .string(query)], read: false).target
        }
        #expect(target("branchIds=3,7&districtId=12&cityId=34") == .search(branchIds: [3, 7], cityId: 34, districtId: 12))
        #expect(target("branchIds=3%2C7") == .search(branchIds: [3, 7], cityId: nil, districtId: nil))
        #expect(target("") == nil)
    }

    @Test func anExportIsAtMostAYear() throws {
        let range = DayRange(from: try day("2026-01-01"), to: try day("2026-01-31"))
        #expect(range.latestExportEnd == (try day("2027-01-01")))
    }
}
