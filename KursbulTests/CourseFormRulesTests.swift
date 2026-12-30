import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@MainActor
@Suite struct CourseFormRulesTests {
    /// A draft every rule accepts.
    private func filled() -> CourseDraft {
        var r = CourseRequest.blank
        r.type = .sports
        r.name = "Voleybol"
        r.branchId = 4
        r.locationMode = .online
        r.ageMin = 8
        r.ageMax = 12
        r.periodType = .allYear
        r.free = false
        r.priceAmount = 500
        r.billingPeriod = .monthly
        r.scheduleSlots = [ScheduleSlotRequest(dayOfWeek: 1, startTime: "17:00", endTime: "18:00")]
        r.equipmentNeeded = false
        r.hasOtherFees = false
        r.otherFees = []
        r.disabilityApproach = .standard
        return CourseDraft(request: r)
    }

    @Test func aNewCourseHasNoAnswerByItself() {
        let problems = CourseFormRules.problems(.new)
        for field: CourseField in [.type, .lessonFormat, .name, .place, .period, .slots, .free, .equipment, .otherFees, .approach] {
            #expect(problems[field] != nil, "\(field)")
        }
        #expect(CourseFormRules.first(problems) == .type)
    }

    @Test func aFilledCourseHasNoProblem() {
        #expect(CourseFormRules.problems(filled()).isEmpty)
    }

    @Test func thePriceIsAboveZeroAndAtMostAMillion() {
        var draft = filled()
        draft.request.priceAmount = 0
        #expect(CourseFormRules.problems(draft)[.price]?.key == "amount.zero")
        draft.request.priceAmount = 1_000_001
        #expect(CourseFormRules.problems(draft)[.price]?.key == "amount.tooLarge")
        draft.request.priceAmount = 1_000_000
        #expect(CourseFormRules.problems(draft)[.price] == nil)
    }

    @Test func countsHaveTheirLimits() {
        var draft = filled()
        draft.request.instructorCount = 201
        draft.request.capacity = 100_001
        let problems = CourseFormRules.problems(draft)
        #expect(problems[.instructorCount] != nil && problems[.capacity] != nil)
        draft.request.instructorCount = 200
        draft.request.capacity = 1
        #expect(CourseFormRules.problems(draft).isEmpty)
    }

    @Test func aDiscountStaysBelowThePriceAndIsShown() {
        var draft = filled()
        draft.request.discountType = .percent
        draft.request.discountValue = 25
        #expect(CourseFormRules.discountedPrice(draft.request) == 375)
        draft.request.discountValue = 100
        #expect(CourseFormRules.problems(draft)[.discount] != nil && CourseFormRules.discountedPrice(draft.request) == nil)
        draft.request.discountType = .amount
        draft.request.discountValue = 500
        #expect(CourseFormRules.problems(draft)[.discount]?.key == "form.err.discountBelow")
    }

    @Test func aNumberInTheCostTextIsChecked() {
        #expect(CourseFormRules.costProblem("Satın almak için yaklaşık 3000 TL") == nil)
        #expect(CourseFormRules.costProblem("Kulüp verir") == nil)
        #expect(CourseFormRules.costProblem("0")?.key == "amount.zero")
        #expect(CourseFormRules.costProblem("Yaklaşık 3.000.000 TL")?.key == "amount.tooLarge")
    }

    @Test func lessonsOfOneDayDoNotOverlap() {
        var draft = filled()
        draft.request.scheduleSlots.append(ScheduleSlotRequest(dayOfWeek: 1, startTime: "17:30", endTime: "18:30"))
        #expect(CourseFormRules.problems(draft)[.slot(1)] != nil)
        draft.request.scheduleSlots[1].dayOfWeek = 2
        #expect(CourseFormRules.problems(draft).isEmpty)
    }

    @Test func anotherTypeAsksForTheBranchAgain() {
        var draft = filled()
        draft.choose(type: .education)
        #expect(draft.branch == .none && draft.request.branchId == nil)
        #expect(CourseFormRules.problems(draft)[.grades] != nil && CourseFormRules.problems(draft)[.age] == nil)
    }
}
