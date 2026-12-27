import Foundation
import KursbulKit
import Testing
@testable import Kursbul

/// The same rules as the web `applications/applyForm.test.ts`. Made-up names only.
@Suite struct ApplyRulesTests {
    private let today = LocalDate(year: 2026, month: 12, day: 27)!
    private let sports = ApplyCourse(type: .sports, ageMin: 7, ageMax: 12)

    private func child(_ change: (inout ApplyForm) -> Void = { _ in }) -> ApplyForm {
        var form = ApplyForm()
        (form.firstName, form.lastName, form.birthDate, form.gender) = ("Derin", "Örnek", LocalDate(year: 2016, month: 12, day: 27), .female)
        (form.guardianFirstName, form.guardianLastName, form.guardianPhone, form.guardianRelationship) = ("Umut", "Örnek", "5550000000", .mother)
        (form.privacy, form.guardianConsent) = (true, true)
        change(&form)
        return form
    }

    private func problems(_ course: ApplyCourse, _ change: (inout ApplyForm) -> Void) -> [ApplyField: ApplyProblem] {
        child(change).problems(course, today: today)
    }

    @Test func nothingIsChosenBeforehand() {
        let empty = ApplyForm()
        #expect(empty.birthDate == nil && empty.gender == nil && empty.guardianRelationship == nil && !empty.privacy)
        let found = empty.problems(sports, today: today)
        #expect(found[.birthDate] == .birthDateRequired)
        #expect(found[.gender] == .genderRequired)
        #expect(found[.firstName] == .name(.nameRequired))
        #expect(found[.privacy] == .privacy)
        #expect(child().problems(sports, today: today).isEmpty)
    }

    @Test func ageIsCountedOnTheDay() {
        #expect(ApplyForm.age(LocalDate(year: 2016, month: 12, day: 27), on: today) == 10)
        #expect(ApplyForm.age(LocalDate(year: 2016, month: 12, day: 28), on: today) == 9)
        #expect(ApplyForm.age(LocalDate(year: 2027, month: 1, day: 1), on: today) == nil)
        #expect(problems(sports) { $0.birthDate = LocalDate(year: 2020, month: 1, day: 1) }[.birthDate] == .ageOutside)
        #expect(problems(sports) { $0.birthDate = LocalDate(year: 1899, month: 1, day: 1) }[.birthDate] == .birthDateInvalid)
    }

    @Test func educationAsksTheGradeNotTheAge() {
        let course = ApplyCourse(type: .education, ageMin: 15, gradeMin: 3, gradeMax: 5, asksGrade: true)
        #expect(problems(course) { _ in } == [.grade: .gradeRequired])
        #expect(problems(course) { $0.grade = 8 } == [.grade: .gradeOutside])
        #expect(problems(course) { $0.grade = 4 }.isEmpty)
        var every = course
        every.allGradeLevels = true
        #expect(problems(every) { $0.grade = 13 }.isEmpty)
    }

    @Test func genderRule() {
        var course = sports
        course.gender = .male
        #expect(problems(course) { _ in } == [.gender: .onlyMale])
        course.asksGender = false
        #expect(problems(course) { $0.gender = nil }.isEmpty)
    }

    @Test func guardianOnlyUnder18() {
        #expect(problems(sports) { $0.guardianPhone = " "; $0.guardianRelationship = nil; $0.guardianConsent = false }
            == [.guardianPhone: .guardianPhone, .guardianRelationship: .guardianRelationship, .guardianConsent: .guardianConsent])
        let adult = child { $0.birthDate = LocalDate(year: 1990, month: 1, day: 1); $0.guardianPhone = ""; $0.guardianConsent = false }
        #expect(adult.problems(ApplyCourse(type: .music), today: today).isEmpty)
        #expect(adult.guardian(on: today) == nil)
    }

    @Test func healthNeedsBothMeasuresAndTheConsent() {
        #expect(problems(sports) { $0.height = "140" } == [.weight: .bodyBoth, .healthConsent: .healthConsent])
        #expect(problems(sports) { $0.height = "14"; $0.weight = "35,55"; $0.healthConsent = true } == [.height: .height, .weight: .weight])
        #expect(problems(sports) { $0.height = "140"; $0.weight = "35,5"; $0.healthConsent = true }.isEmpty)
        #expect(ApplyForm.weightValue("35,5") == Decimal(string: "35.5"))
        #expect(problems(sports) { $0.hasSupportNeeds = true } == [.healthConsent: .healthConsent])
        // Outside sports the measures are not asked, so they count for nothing.
        #expect(problems(ApplyCourse(type: .music)) { $0.height = "140" }.isEmpty)
    }

    @Test func warningsNeedATick() {
        var course = sports
        course.healthWarnings = "  "
        #expect(course.warnings == nil)
        course.healthWarnings = "Kalp"
        #expect(problems(course) { _ in } == [.warningsAck: .warnings])
    }

    @Test func steps() {
        var form = ApplyForm()
        #expect(ApplyStep.steps(for: form, today: today).count == 5)
        form.setRelationship(.`self`, firstName: "Umut", lastName: "Örnek", birthDate: LocalDate(year: 1990, month: 1, day: 1), phone: nil)
        #expect(form.firstName == "Umut" && form.gender == nil)
        #expect(ApplyStep.steps(for: form, today: today) == [.who, .person, .health, .consent])
        form.setRelationship(.child, firstName: "Umut", lastName: "Örnek", birthDate: nil, phone: nil)
        #expect(form.firstName.isEmpty && form.birthDate == nil)
        // Every field stands on exactly one step.
        #expect(ApplyStep.allCases.flatMap(\.fields).count == ApplyField.allCases.count)
    }

    @Test func requestHoldsOnlyWhatApplies() throws {
        let json = Data(#"{"terms":{"version":"1","urlTr":"","urlEn":""},"privacy":{"version":"2","urlTr":"","urlEn":""},"healthConsent":{"version":"3","urlTr":"","urlEn":""},"guardian":{"version":"4","urlTr":"","urlEn":""},"cookies":{"version":"5","urlTr":"","urlEn":""}}"#.utf8)
        let versions = try JSONDecoder().decode(LegalVersions.self, from: json)
        let plain = try #require(child { $0.firstName = " Derin " }.request(courseId: UUID(), course: sports, versions: versions, today: today))
        #expect(plain.applicant.firstName == "Derin")
        #expect(plain.health == nil && plain.consents.healthDataConsent == nil && plain.consents.healthConsentVersion == nil)
        #expect(plain.healthWarningsAcknowledged == nil && plain.applicant.grade == nil && plain.notes == nil)
        #expect(plain.guardian?.relationship == .mother && plain.consents.guardianVersion == "4")
        let measured = try #require(child { $0.height = "140"; $0.weight = "35"; $0.healthConsent = true }
            .request(courseId: UUID(), course: sports, versions: versions, today: today))
        #expect(measured.health?.heightCm == 140 && measured.consents.healthConsentVersion == "3")
        #expect(child { $0.gender = nil }.request(courseId: UUID(), course: sports, versions: versions, today: today) == nil)
    }

    @Test func apiCodesFindTheirField() {
        #expect(child().field(forCode: "AGE_OUT_OF_RANGE", minor: true) == .birthDate)
        #expect(child { $0.phone = "123" }.field(forCode: "INVALID_PHONE", minor: true) == .phone)
        #expect(child().field(forCode: "INVALID_PHONE", minor: true) == .guardianPhone)
        #expect(child().field(forCode: "DUPLICATE_APPLICATION", minor: true) == nil)
    }

    @Test func joinCode() {
        #expect(JoinCode.normalized(" abcd-ef23 ") == "ABCDEF23")
        #expect(JoinCode.isPossible("abcd ef23"))
        #expect(!JoinCode.isPossible("ABCDEF2"))
        #expect(!JoinCode.isPossible("ABCDEF01"))
    }
}
