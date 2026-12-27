import Foundation
import KursbulKit

// The rules of Başvur and "Davet kodu ile katıl" (web `applications/applyForm.ts` and `join/joinForm.ts`, API docs 19, 26, 31).
// Nothing here stores or logs: health and children's data stay in the open form only.

/// What the course asks of the person.
struct ApplyCourse: Equatable {
    var type: CourseType = .unknown
    var ageMin: Int?
    var ageMax: Int?
    var gradeMin: Int?
    var gradeMax: Int?
    var allGradeLevels = false
    var gender: CourseGender?
    /// Education asks the grade and never looks at the age.
    var asksGrade = false
    var asksGender = true
    var healthWarnings: String?
    var healthReportRequired = false
    var hasTryout = false

    /// Height and weight are asked for sports only.
    var asksBody: Bool { type == .sports }

    var warnings: String? {
        let text = healthWarnings?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    func fits(age: Int) -> Bool { (ageMin.map { age >= $0 } ?? true) && (ageMax.map { age <= $0 } ?? true) }

    func fits(grade: Int) -> Bool {
        allGradeLevels || ((gradeMin.map { grade >= $0 } ?? true) && (gradeMax.map { grade <= $0 } ?? true))
    }
}

extension ApplyCourse {
    init(_ course: PublicCourseResponse) {
        let card = course.card
        let type = card?.type ?? .unknown
        self.init(type: type, ageMin: card?.ageMin, ageMax: card?.ageMax, gradeMin: card?.gradeMin, gradeMax: card?.gradeMax,
                  allGradeLevels: card?.allGradeLevels ?? false, gender: type == .sports ? card?.gender : nil,
                  asksGrade: type == .education, healthWarnings: course.healthWarnings,
                  healthReportRequired: course.healthReportRequired, hasTryout: card?.badges?.tryoutRequired == true)
    }

    init(_ course: JoinCodeLookupResponse) {
        self.init(type: course.courseType ?? .unknown, ageMin: course.ageMin, ageMax: course.ageMax, gradeMin: course.gradeMin,
                  gradeMax: course.gradeMax, allGradeLevels: course.allGradeLevels, gender: course.gender,
                  asksGrade: course.gradeRequired, asksGender: course.genderRequired)
    }
}

enum ApplyField: CaseIterable, Hashable {
    case relationship, firstName, lastName, birthDate, gender, grade, phone
    case guardianFirstName, guardianLastName, guardianPhone, guardianRelationship
    case warningsAck, height, weight, supportText, healthConsent
    case notes, privacy, guardianConsent
}

enum ApplyProblem: Equatable {
    case name(ValidationIssue)
    case birthDateRequired, birthDateInvalid, ageOutside
    case genderRequired, onlyMale, onlyFemale
    case gradeRequired, gradeOutside
    case guardianPhone, guardianRelationship, guardianConsent
    case tooLong(Int)
    case height, weight, bodyBoth
    case privacy, healthConsent, warnings
    /// What the API answered (`apply.code.<CODE>`).
    case code(String)
}

struct ApplyForm: Equatable {
    static let phoneLimit = 30, notesLimit = 2000, supportLimit = 1000

    var relationship: ApplicantRelationship = .child
    var firstName = ""
    var lastName = ""
    var birthDate: LocalDate?
    var gender: APIGender?
    var grade: Int?
    var phone = ""
    var guardianFirstName = ""
    var guardianLastName = ""
    var guardianPhone = ""
    var guardianRelationship: GuardianRelationship?
    var height = ""
    var weight = ""
    var hasSupportNeeds = false
    var supportText = ""
    var warningsAck = false
    var healthConsent = false
    var notes = ""
    var privacy = false
    var guardianConsent = false

    // MARK: Filling

    /// "Kendim" takes the account's own details (the API checks that they match); anyone else starts empty.
    mutating func setRelationship(_ value: ApplicantRelationship, firstName: String, lastName: String, birthDate: LocalDate?, phone: String?) {
        relationship = value
        (self.firstName, self.lastName, self.birthDate, self.phone, gender, grade) = ("", "", nil, "", nil, nil)
        if value == .`self` {
            (self.firstName, self.lastName, self.birthDate, self.phone) = (firstName, lastName, birthDate, phone ?? "")
        }
    }

    /// The consents belong to a version of the texts.
    mutating func untickConsents() { (privacy, guardianConsent, healthConsent) = (false, false, false) }

    // MARK: Age

    static func age(_ birthDate: LocalDate?, on today: LocalDate) -> Int? {
        guard let birthDate, birthDate <= today else { return nil }
        let before = (today.month, today.day) < (birthDate.month, birthDate.day)
        return today.year - birthDate.year - (before ? 1 : 0)
    }

    func isMinor(on today: LocalDate) -> Bool { Self.age(birthDate, on: today).map { $0 < 18 } ?? false }

    // MARK: Health

    static func heightValue(_ text: String) -> Int? {
        guard let value = Int(text.trimmingCharacters(in: .whitespaces)), (50...250).contains(value) else { return nil }
        return value
    }

    /// "35", "35,5" and "35.5", at most one decimal.
    static func weightValue(_ text: String) -> Decimal? {
        let clean = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard clean.wholeMatch(of: /[0-9]{1,3}(\.[0-9])?/) != nil, let value = Decimal(string: clean, locale: Locale(identifier: "en_US_POSIX")),
              value >= 10, value <= 300 else { return nil }
        return value
    }

    func hasHealthData(_ course: ApplyCourse) -> Bool {
        hasSupportNeeds || (course.asksBody && !(height.isBlank && weight.isBlank))
    }

    // MARK: Checks

    func problems(_ course: ApplyCourse, today: LocalDate) -> [ApplyField: ApplyProblem] {
        var found: [ApplyField: ApplyProblem] = [:]
        found[.firstName] = FormValidation.checkName(firstName).map(ApplyProblem.name)
        found[.lastName] = FormValidation.checkName(lastName).map(ApplyProblem.name)

        let age = Self.age(birthDate, on: today)
        if birthDate == nil {
            found[.birthDate] = .birthDateRequired
        } else if let age, let birthDate, birthDate.year >= 1900 {
            if !course.asksGrade, !course.fits(age: age) { found[.birthDate] = .ageOutside }
        } else {
            found[.birthDate] = .birthDateInvalid
        }

        if course.asksGrade {
            if let grade, (1...13).contains(grade) {
                if !course.fits(grade: grade) { found[.grade] = .gradeOutside }
            } else {
                found[.grade] = .gradeRequired
            }
        }

        if course.asksGender {
            if gender == nil {
                found[.gender] = .genderRequired
            } else if course.gender == .male, gender != .male {
                found[.gender] = .onlyMale
            } else if course.gender == .female, gender != .female {
                found[.gender] = .onlyFemale
            }
        }
        if phone.count > Self.phoneLimit { found[.phone] = .tooLong(Self.phoneLimit) }

        if let age, age < 18 {
            found[.guardianFirstName] = FormValidation.checkName(guardianFirstName).map(ApplyProblem.name)
            found[.guardianLastName] = FormValidation.checkName(guardianLastName).map(ApplyProblem.name)
            if guardianPhone.isBlank { found[.guardianPhone] = .guardianPhone }
            if guardianPhone.count > Self.phoneLimit { found[.guardianPhone] = .tooLong(Self.phoneLimit) }
            if guardianRelationship == nil { found[.guardianRelationship] = .guardianRelationship }
            if !guardianConsent { found[.guardianConsent] = .guardianConsent }
        }

        if course.asksBody {
            if !height.isBlank, Self.heightValue(height) == nil { found[.height] = .height }
            if !weight.isBlank, Self.weightValue(weight) == nil { found[.weight] = .weight }
            if height.isBlank, !weight.isBlank { found[.height] = .bodyBoth }
            if weight.isBlank, !height.isBlank { found[.weight] = .bodyBoth }
        }
        if hasSupportNeeds, supportText.count > Self.supportLimit { found[.supportText] = .tooLong(Self.supportLimit) }
        if hasHealthData(course), !healthConsent { found[.healthConsent] = .healthConsent }
        if course.warnings != nil, !warningsAck { found[.warningsAck] = .warnings }
        if notes.count > Self.notesLimit { found[.notes] = .tooLong(Self.notesLimit) }
        if !privacy { found[.privacy] = .privacy }
        return found
    }

    // MARK: Requests (only what applies is sent)

    func guardian(on today: LocalDate) -> GuardianRequest? {
        guard isMinor(on: today), let relationship = guardianRelationship else { return nil }
        return GuardianRequest(firstName: FormValidation.normalizeName(guardianFirstName), lastName: FormValidation.normalizeName(guardianLastName),
                               phone: guardianPhone.trimmingCharacters(in: .whitespaces), relationship: relationship)
    }

    func request(courseId: UUID, course: ApplyCourse, versions: LegalVersions, today: LocalDate) -> ApplicationRequest? {
        guard let birthDate, let gender else { return nil }
        let guardian = guardian(on: today)
        var health: HealthRequest?
        if hasHealthData(course) {
            health = HealthRequest(heightCm: course.asksBody ? Self.heightValue(height) : nil,
                                   weightKg: course.asksBody ? Self.weightValue(weight) : nil,
                                   hasSupportNeeds: hasSupportNeeds, supportNeedsText: hasSupportNeeds ? supportText.trimmedOrNil : nil)
        }
        return ApplicationRequest(
            courseId: courseId,
            applicant: ApplicantRequest(firstName: FormValidation.normalizeName(firstName), lastName: FormValidation.normalizeName(lastName),
                                        birthDate: birthDate, gender: gender, phone: phone.trimmedOrNil, grade: course.asksGrade ? grade : nil),
            relationship: relationship, guardian: guardian, notes: notes.trimmedOrNil, health: health,
            healthWarningsAcknowledged: course.warnings == nil ? nil : warningsAck,
            consents: ConsentsRequest(
                privacyNoticeVersion: versions.privacy.version,
                guardianConsent: guardian == nil ? nil : guardianConsent,
                healthDataConsent: health == nil ? nil : healthConsent,
                healthConsentVersion: health == nil ? nil : versions.healthConsent.version,
                guardianVersion: guardian == nil ? nil : versions.guardian.version))
    }

    func joinRequest(code: String, course: ApplyCourse, versions: LegalVersions, today: LocalDate) -> CourseJoinRequest? {
        guard let birthDate else { return nil }
        let guardian = guardian(on: today)
        return CourseJoinRequest(
            code: code,
            student: JoinStudentRequest(firstName: FormValidation.normalizeName(firstName), lastName: FormValidation.normalizeName(lastName),
                                        birthDate: birthDate, gender: course.asksGender ? gender : nil, grade: course.asksGrade ? grade : nil),
            guardian: guardian,
            consents: ConsentsRequest(privacyNoticeVersion: versions.privacy.version,
                                      guardianConsent: guardian == nil ? nil : guardianConsent,
                                      guardianVersion: guardian == nil ? nil : versions.guardian.version))
    }

    // MARK: API answers

    /// The field an API code speaks of; nil when it is about the whole form.
    func field(forCode code: String, minor: Bool) -> ApplyField? {
        switch code {
        case "SELF_APPLICANT_MISMATCH": .relationship
        case "INVALID_BIRTH_DATE", "AGE_OUT_OF_RANGE": .birthDate
        case "GENDER_REQUIRED", "GENDER_MISMATCH": .gender
        case "GRADE_REQUIRED", "GRADE_OUT_OF_RANGE", "GRADE_EDUCATION_ONLY": .grade
        case "GUARDIAN_REQUIRED": .guardianFirstName
        case "GUARDIAN_CONSENT_REQUIRED": .guardianConsent
        case "HEALTH_CONSENT_REQUIRED": .healthConsent
        case "BODY_MEASURES_SPORTS_ONLY", "BODY_MEASURES_BOTH_OR_NONE": height.isBlank ? .height : .weight
        case "SUPPORT_NEEDS_TEXT_WITHOUT_NEEDS": .supportText
        case "HEALTH_WARNINGS_NOT_ACKNOWLEDGED": .warningsAck
        // Two phone fields: the one that does not look like a Turkish number.
        case "INVALID_PHONE": Self.looksWrong(phone) ? .phone : minor ? .guardianPhone : .phone
        default: nil
        }
    }

    private static func looksWrong(_ phone: String) -> Bool {
        let digits = phone.filter { !" ().-".contains($0) }
        return !digits.isEmpty && digits.wholeMatch(of: /(\+?90|0)?[0-9]{10}/) == nil
    }
}

/// The steps of Başvur, in order.
enum ApplyStep: Hashable, CaseIterable {
    case who, person, guardian, health, consent

    var fields: [ApplyField] {
        switch self {
        case .who: [.relationship]
        case .person: [.firstName, .lastName, .birthDate, .gender, .grade, .phone]
        case .guardian: [.guardianFirstName, .guardianLastName, .guardianPhone, .guardianRelationship]
        case .health: [.warningsAck, .height, .weight, .supportText, .healthConsent]
        case .consent: [.notes, .privacy, .guardianConsent]
        }
    }

    /// Veli only under 18. Before the age is known it is counted for a child or someone else, so the number of steps does not jump.
    static func steps(for form: ApplyForm, today: LocalDate) -> [ApplyStep] {
        let guardian = form.birthDate == nil ? form.relationship != .`self` : form.isMinor(on: today)
        return allCases.filter { $0 != .guardian || guardian }
    }
}

/// A join code as the API reads it: without spaces and dashes, in capitals, 8 characters (no 0, O, 1, I, L).
enum JoinCode {
    static func normalized(_ text: String) -> String {
        text.filter { !$0.isWhitespace && $0 != "-" }.uppercased(with: Locale(identifier: "en_US_POSIX"))
    }

    static func isPossible(_ text: String) -> Bool {
        normalized(text).wholeMatch(of: /[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}/) != nil
    }
}

private extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }

    var trimmedOrNil: String? {
        let text = trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
