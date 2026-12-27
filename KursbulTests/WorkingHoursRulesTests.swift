import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct WorkingHoursRulesTests {
    private func saved(_ hours: [String?]) -> WorkingHoursResponse {
        WorkingHoursResponse(days: zip(WorkingHoursForm.week, hours).map { day, text in
            let parts = text?.split(separator: "-").map(String.init)
            return WorkingHoursResponseDay(day: day, open: parts != nil, opensAt: parts?[0], closesAt: parts?[1])
        }, publicHolidaysClosed: false)
    }

    @Test func readsTheChoiceOfDays() throws {
        let week = "08:00-17:00"
        #expect(WorkingHoursForm(saved([week, week, week, week, week, nil, nil]))?.choice == .weekdays)
        #expect(WorkingHoursForm(saved([nil, nil, nil, nil, nil, week, week]))?.choice == .weekend)
        #expect(WorkingHoursForm(saved(Array(repeating: week, count: 7)))?.choice == .everyDay)
        #expect(WorkingHoursForm(saved([week, week, week, week, week, "10:00-14:00", nil]))?.choice == .custom)
        #expect(WorkingHoursForm(saved(Array(repeating: nil, count: 7)))?.choice == .custom)
        #expect(WorkingHoursForm(nil) == nil)
    }

    @Test func sendsBackWhatWasSaved() throws {
        let form = try #require(WorkingHoursForm(saved(["08:00:00-17:30:00", nil, "09:00-12:00", nil, nil, nil, nil])))
        let days = try #require(form.request.days)
        #expect(days.count == 7 && days.map(\.day) == WorkingHoursForm.week)
        #expect(days[0].opensAt == "08:00" && days[0].closesAt == "17:30" && days[2].closesAt == "12:00")
        #expect(days[1].open == false && days[1].opensAt == nil && form.request.publicHolidaysClosed == false)
    }

    @Test func changingTheChoiceKeepsTheHours() {
        var form = WorkingHoursForm()
        form.range = .init(opens: 600, closes: 1200)
        form.choose(.custom)
        #expect(form.days.filter(\.isOpen).map(\.id) == [0, 1, 2, 3, 4] && form.days[0].hours.opens == 600)
        form.days[0].hours.opens = 480
        form.choose(.everyDay)
        #expect(form.range.opens == 480 && form.request.days?.allSatisfy { $0.open == true } == true)
    }

    @Test func daysWithTheSameHoursAreOneLine() {
        let week = "08:00-17:00"
        let lines = WorkingHoursForm.lines(saved([week, week, week, week, week, "10:00-14:00", nil]))
        #expect(lines.map(\.days) == [0...4, 5...5, 6...6] && lines.map { $0.hours?.text } == ["08:00–17:00", "10:00–14:00", nil])
    }

    @Test func aDayClosesAfterItOpens() {
        var form = WorkingHoursForm()
        form.range = .init(opens: 1080, closes: 540)
        #expect(!form.isValid)
        form.choose(.custom)
        for i in form.days.indices { form.days[i].isOpen = false }
        #expect(form.isValid)
    }
}
