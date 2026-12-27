import KursbulKit
import SwiftUI

// The fields of a person and a guardian, the same in Başvur and "Davet kodu ile katıl". Nothing is chosen beforehand;
// every problem stands under its own field.

extension ApplyProblem {
    var text: LocalizedStringResource {
        switch self {
        case .name(let issue): issue.message
        case .birthDateRequired: "apply.err.birthDate"
        case .birthDateInvalid: "validation.birthDateInvalid"
        case .ageOutside: "apply.err.age"
        case .genderRequired: "apply.err.gender"
        case .onlyMale: "apply.err.onlyMale"
        case .onlyFemale: "apply.err.onlyFemale"
        case .gradeRequired: "apply.err.grade"
        case .gradeOutside: "apply.err.gradeOutside"
        case .guardianPhone: "apply.err.guardianPhone"
        case .guardianRelationship: "apply.err.guardianRelationship"
        case .guardianConsent: "apply.err.guardianConsent"
        case .tooLong(let limit): "apply.err.tooLong \(limit)"
        case .height: "apply.err.height"
        case .weight: "apply.err.weight"
        case .bodyBoth: "apply.err.bodyBoth"
        case .privacy: "apply.err.privacy"
        case .healthConsent: "apply.err.healthConsent"
        case .warnings: "apply.err.warnings"
        case .code(let code): applyCodeText(code) ?? "error.generic"
        }
    }
}

/// Our words for the codes these two forms expect; nil for any other.
func applyCodeText(_ code: String) -> LocalizedStringResource? {
    switch code {
    case "SELF_APPLICANT_MISMATCH": "apply.code.self"
    case "INVALID_BIRTH_DATE": "validation.birthDateInvalid"
    case "AGE_OUT_OF_RANGE": "apply.code.age"
    case "GENDER_REQUIRED": "apply.err.gender"
    case "GENDER_MISMATCH": "apply.code.gender"
    case "GRADE_REQUIRED": "apply.err.grade"
    case "GRADE_OUT_OF_RANGE": "apply.code.grade"
    case "GRADE_EDUCATION_ONLY": "apply.code.gradeOnlyEducation"
    case "GUARDIAN_REQUIRED": "apply.code.guardian"
    case "GUARDIAN_CONSENT_REQUIRED": "apply.err.guardianConsent"
    case "HEALTH_CONSENT_REQUIRED": "apply.err.healthConsent"
    case "BODY_MEASURES_SPORTS_ONLY": "apply.code.bodySports"
    case "BODY_MEASURES_BOTH_OR_NONE": "apply.err.bodyBoth"
    case "SUPPORT_NEEDS_TEXT_WITHOUT_NEEDS": "apply.code.supportText"
    case "HEALTH_WARNINGS_NOT_ACKNOWLEDGED": "apply.err.warnings"
    case "INVALID_PHONE": "acct.err.phone"
    case "LEGAL_VERSION_OUTDATED": "apply.code.legal"
    case "DUPLICATE_APPLICATION": "apply.code.duplicate"
    case "COURSE_NOT_ACCEPTING_APPLICATIONS": "courses.notAccepting"
    case "APPLICATION_LIMIT_REACHED": "apply.code.limit"
    case "JOIN_CODE_NOT_FOUND": "join.code.notFound"
    case "DUPLICATE_JOIN": "join.code.duplicate"
    case "ALREADY_ENROLLED": "join.code.enrolled"
    case "ALREADY_APPLIED": "join.code.applied"
    case "JOIN_LIMIT_REACHED": "join.code.limit"
    default: nil
    }
}

/// One field of a form with its problem and, when there is one, the course's rule under it.
struct FormField<Content: View>: View {
    var problem: ApplyProblem?
    var hint: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
            content
            if let hint, !hint.isEmpty { Text(hint).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
            if let problem { Text(problem.text).font(KursbulFont.small).foregroundStyle(KursbulColor.error).fixedSize(horizontal: false, vertical: true) }
        }
        .accessibilityElement(children: .contain)
    }
}

/// A date with nothing chosen at first. A tap opens the wheels in the row.
struct OptionalDateRow: View {
    let title: LocalizedStringKey
    @Binding var date: LocalDate?
    /// Where the wheels open.
    let start: LocalDate
    @State private var isOpen = false

    var body: some View {
        VStack(spacing: 0) {
            Button { withAnimation(.snappy(duration: 0.2)) { isOpen.toggle() } } label: {
                HStack {
                    Text(title).foregroundStyle(KursbulColor.ink)
                    Spacer(minLength: KursbulSpacing.s2)
                    Text(date.map { dayText($0) } ?? String(localized: "form.choose")).foregroundStyle(KursbulColor.primary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if isOpen {
                DatePicker(title, selection: Binding(get: { (date ?? start).date }, set: { date = LocalDate($0, in: .current) }),
                           in: (LocalDate(year: 1900, month: 1, day: 1) ?? start).date...LocalDate.todayInIstanbul().date, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// Name, birth date, gender and grade; the phone only where it is asked.
struct PersonFields: View {
    @Binding var form: ApplyForm
    let course: ApplyCourse
    let problems: [ApplyField: ApplyProblem]
    var asksPhone = false
    /// "Kendim": the names (and a known birth date) come from the account.
    var locksNames = false
    var locksBirthDate = false

    var body: some View {
        FormField(problem: problems[.firstName]) {
            TextField("social.firstName", text: $form.firstName).textContentType(.givenName).disabled(locksNames)
                .foregroundStyle(locksNames ? KursbulColor.muted : KursbulColor.ink)
        }
        FormField(problem: problems[.lastName]) {
            TextField("social.lastName", text: $form.lastName).textContentType(.familyName).disabled(locksNames)
                .foregroundStyle(locksNames ? KursbulColor.muted : KursbulColor.ink)
        }
        FormField(problem: problems[.birthDate], hint: course.asksGrade ? nil : ageRule) {
            if locksBirthDate {
                InfoRow(label: "social.birthDate", value: dayText(form.birthDate))
            } else {
                let year = LocalDate.todayInIstanbul().year
                OptionalDateRow(title: "social.birthDate", date: $form.birthDate,
                                start: LocalDate(year: year - (course.ageMin ?? 10), month: 1, day: 1) ?? .today)
            }
        }
        if course.asksGender {
            FormField(problem: problems[.gender]) {
                OptionalEnumPicker(title: "filter.gender", none: "form.choose", selection: $form.gender)
            }
        }
        if course.asksGrade {
            FormField(problem: problems[.grade], hint: gradeRule) {
                Picker("filter.grade", selection: $form.grade) {
                    Text("form.choose").tag(Int?.none)
                    ForEach(1...13, id: \.self) { Text(gradeText($0)).tag(Int?.some($0)) }
                }
            }
        }
        if asksPhone {
            FormField(problem: problems[.phone]) {
                TextField("apply.phoneOptional", text: $form.phone).keyboardType(.phonePad).textContentType(.telephoneNumber)
            }
        }
    }

    private var ageRule: String? {
        switch (course.ageMin, course.ageMax) {
        case (let min?, let max?): String(localized: "apply.rule.ages \(min) \(max)")
        case (let min?, nil): String(localized: "apply.rule.agesFrom \(min)")
        case (nil, let max?): String(localized: "apply.rule.agesTo \(max)")
        case (nil, nil): nil
        }
    }

    private var gradeRule: String? {
        if course.allGradeLevels { return nil }
        switch (course.gradeMin, course.gradeMax) {
        case (let min?, let max?): return String(localized: "apply.rule.grades \(gradeText(min)) \(gradeText(max))")
        case (let min?, nil): return String(localized: "apply.rule.gradesFrom \(gradeText(min))")
        case (nil, let max?): return String(localized: "apply.rule.gradesTo \(gradeText(max))")
        case (nil, nil): return nil
        }
    }
}

struct GuardianFields: View {
    @Binding var form: ApplyForm
    let problems: [ApplyField: ApplyProblem]

    var body: some View {
        FormField(problem: problems[.guardianFirstName]) { TextField("social.firstName", text: $form.guardianFirstName).textContentType(.givenName) }
        FormField(problem: problems[.guardianLastName]) { TextField("social.lastName", text: $form.guardianLastName).textContentType(.familyName) }
        FormField(problem: problems[.guardianPhone]) {
            TextField("apply.phone", text: $form.guardianPhone).keyboardType(.phonePad).textContentType(.telephoneNumber)
        }
        FormField(problem: problems[.guardianRelationship]) {
            OptionalEnumPicker(title: "apply.guardianRelationship", none: "form.choose", selection: $form.guardianRelationship)
        }
    }
}

/// How far along: done steps green, the current one blue, on the navy (web `CourseFinder` and Başvur).
struct StepProgress: View {
    let step: Int
    let count: Int

    var body: some View {
        HStack(spacing: KursbulSpacing.s1) {
            ForEach(1...count, id: \.self) { n in
                Capsule()
                    .fill(n < step ? CourseType.sports.color : n == step ? CourseType.education.color : .white.opacity(0.2))
                    .frame(height: 6)
            }
        }
    }
}
