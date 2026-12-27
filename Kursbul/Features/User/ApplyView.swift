import KursbulKit
import SwiftUI

// Başvur in steps (web `ApplyView.vue`, docs/tabs/my-applications.md section 3): Kim için, Kursiyer, Veli, Sağlık, Onay.
// Health data stays in this form's memory only and is sent with its own consent (doc 26).

struct ApplicationFormView: View {
    let courseId: UUID
    let courseName: String
    let course: ApplyCourse
    @Environment(AppModel.self) private var appModel
    @State private var form = ApplyForm()
    @State private var step: ApplyStep = .who
    @State private var account: AccountResponse?
    @State private var versions: LegalVersions?
    @State private var failed = false
    /// "Devam" was pressed on this step: its problems show and follow the typing.
    @State private var showsProblems = false
    /// What the API said about a field, until that field's form changes.
    @State private var answered: [ApplyField: ApplyProblem] = [:]
    @State private var general: LocalizedStringResource?
    @State private var isDuplicate = false
    /// The form was changed by the app, not by the person: the message stays.
    @State private var keepsMessage = false
    @State private var isBusy = false
    @State private var sentId: UUID?

    private let today = LocalDate.todayInIstanbul()

    var body: some View {
        Group {
            if let sentId {
                UserApplicationPage(applicationId: sentId, justSent: true)
            } else if let account {
                page(account)
            } else if failed {
                ContentUnavailableView {
                    Text("page.failed")
                } actions: { Button("action.retry") { Task { await load() } } }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(KursbulColor.background)
            }
        }
        .navyBar()
        .toolbar {
            if sentId == nil, step != .who {
                ToolbarItem(placement: .topBarLeading) { Button("finder.back") { go(steps[max(0, index - 1)]) }.disabled(isBusy) }
            }
            CloseToolbarItem(placement: .topBarTrailing)
        }
        // A swipe must not throw away what was typed.
        .interactiveDismissDisabled(sentId == nil && step != .who)
        .task { if account == nil { await load() } }
    }

    // MARK: Steps

    private var steps: [ApplyStep] { ApplyStep.steps(for: form, today: today) }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }

    private func go(_ to: ApplyStep) {
        showsProblems = false
        general = nil
        withAnimation(.snappy(duration: 0.2)) { step = to }
    }

    private func found(on step: ApplyStep) -> [ApplyField: ApplyProblem] {
        let fields = step.fields
        return form.problems(course, today: today).filter { fields.contains($0.key) }
    }

    /// Before "Devam": only a chosen birth date, gender or grade that does not fit the course.
    private var shown: [ApplyField: ApplyProblem] {
        var problems = found(on: step)
        if !showsProblems {
            problems = problems.filter {
                switch $0.key {
                case .birthDate: form.birthDate != nil
                case .gender: form.gender != nil
                case .grade: form.grade != nil
                default: false
                }
            }
        }
        return problems.merging(answered) { own, _ in own }
    }

    private func page(_ account: AccountResponse) -> some View {
        KursbulForm {
            switch step {
            case .who: who(account)
            case .person: person(account)
            case .guardian: guardian
            case .health: health
            case .consent: consent
            }
            Section {
                if let general {
                    Text(general).font(KursbulFont.small).foregroundStyle(KursbulColor.error)
                    if isDuplicate { NavigationLink("apply.toApplications") { ApplicationsView() } }
                }
                if step != .who {
                    FilledButton(step == steps.last ? "apply.submit" : "apply.next", isBusy: isBusy) { next() }
                }
            }
        }
        .id(step)
        .disabled(isBusy)
        .bandHead {
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                Text(courseName).font(KursbulFont.item).foregroundStyle(.white).lineLimit(2)
                StepProgress(step: index + 1, count: steps.count)
                Text("apply.progress \(index + 1) \(steps.count) \(String(localized: step.name))")
                    .font(KursbulFont.small).foregroundStyle(.white.opacity(0.85))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .accessibilityElement(children: .combine)
        }
        .navigationTitle("course.apply")
        .onChange(of: form) {
            if keepsMessage { keepsMessage = false; return }
            answered = [:]
            general = nil
            isDuplicate = false
        }
    }

    private func next() {
        // The number pad has no "Return": the keyboard goes with the button.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        general = nil
        let last = step == steps.last
        guard found(on: step).isEmpty else { showsProblems = true; return }
        if last { Task { await submit() } } else { go(steps[index + 1]) }
    }

    // MARK: Pages

    @ViewBuilder private func who(_ account: AccountResponse) -> some View {
        KursbulSection("apply.whoTitle", isFirst: true) {
            choice(.child, "apply.who.child.text", symbol: "figure.and.child.holdinghands", color: CourseType.craftsHobbies.color, account)
            choice(.`self`, "apply.who.self.text", symbol: "person", color: CourseType.education.color, account)
            choice(.other, "apply.who.other.text", symbol: "person.2", color: CourseType.sports.color, account)
            if let problem = answered[.relationship] { Text(problem.text).font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
        }
        if course.hasTryout { Section { Text("apply.tryout").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) } }
    }

    private func choice(_ value: ApplicantRelationship, _ text: LocalizedStringKey, symbol: String, color: Color, _ account: AccountResponse) -> some View {
        Button {
            // The same answer again keeps what was typed.
            if form.relationship != value || form.firstName.isEmpty {
                form.setRelationship(value, firstName: account.firstName, lastName: account.lastName, birthDate: account.birthDate, phone: account.phone)
            }
            go(.person)
        } label: {
            HStack(spacing: KursbulSpacing.s3) {
                ColorSymbol(symbol: symbol, color: color, size: KursbulSpacing.tapTarget)
                VStack(alignment: .leading, spacing: 2) {
                    Text(enumText(value)).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                    Text(text).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(KursbulColor.faint).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func person(_ account: AccountResponse) -> some View {
        KursbulSection("apply.step.person", isFirst: true) {
            let own = form.relationship == .`self`
            PersonFields(form: $form, course: course, problems: shown, asksPhone: true,
                         locksNames: own, locksBirthDate: own && account.birthDate != nil)
        }
    }

    private var guardian: some View {
        KursbulSection("apply.guardian", isFirst: true) { GuardianFields(form: $form, problems: shown) }
    }

    @ViewBuilder private var health: some View {
        if let warnings = course.warnings {
            KursbulSection("course.health", isFirst: true) {
                Text(warnings)
                if course.healthReportRequired { reportNote }
                FormField(problem: shown[.warningsAck]) { Toggle("apply.warningsAck", isOn: $form.warningsAck) }
            }
        } else if course.healthReportRequired {
            Section { reportNote }
        }
        Section {
            if course.asksBody {
                FormField(problem: shown[.height]) { LabeledField("apply.height") { TextField("", text: $form.height).keyboardType(.numberPad) } }
                FormField(problem: shown[.weight]) { LabeledField("apply.weight") { TextField("", text: $form.weight).keyboardType(.decimalPad) } }
            }
            Toggle("apply.supportNeeds", isOn: $form.hasSupportNeeds)
            if form.hasSupportNeeds {
                FormField(problem: shown[.supportText]) {
                    TextField("apply.supportNeedsText", text: $form.supportText, axis: .vertical).lineLimit(2...6)
                }
            }
            if form.hasHealthData(course) {
                FormField(problem: shown[.healthConsent]) {
                    LegalToggle(title: "apply.healthConsent", isOn: $form.healthConsent, document: versions?.healthConsent)
                }
            }
        } header: {
            SectionHeading("apply.health", isFirst: course.warnings == nil && !course.healthReportRequired)
        } footer: { Text("apply.healthFooter") }
    }

    private var reportNote: some View {
        Text("apply.healthReport").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
    }

    @ViewBuilder private var consent: some View {
        KursbulSection("apply.review", isFirst: true) {
            review(.person, title: fullName(form.firstName, form.lastName),
                   [dayText(form.birthDate), enumText(form.gender), course.asksGrade ? form.grade.map(gradeText) : nil, form.phone])
            if steps.contains(.guardian) {
                review(.guardian, title: fullName(form.guardianFirstName, form.guardianLastName), [enumText(form.guardianRelationship), form.guardianPhone])
            }
            review(.health, title: String(localized: form.hasHealthData(course) ? "apply.review.healthGiven" : "apply.review.healthNone"), [])
        }
        Section {
            FormField(problem: shown[.notes]) { TextField("apply.notesToKurum", text: $form.notes, axis: .vertical).lineLimit(3...6) }
        }
        Section {
            FormField(problem: shown[.privacy]) { LegalToggle(title: "social.privacy", isOn: $form.privacy, document: versions?.privacy) }
            if steps.contains(.guardian) {
                FormField(problem: shown[.guardianConsent]) {
                    LegalToggle(title: "apply.guardianConsent", isOn: $form.guardianConsent, document: versions?.guardian)
                }
            }
        }
    }

    private func review(_ target: ApplyStep, title: String, _ facts: [String?]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(target.name).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                Text(title)
                let line = facts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                if !line.isEmpty { Text(line).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
            }
            Spacer(minLength: KursbulSpacing.s2)
            Button("action.edit") { go(target) }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("apply.review.edit \(String(localized: target.name))"))
        }
    }

    // MARK: Loading and sending

    private func load() async {
        failed = false
        do {
            let id = try await appModel.api.accountId()
            let account = try await appModel.api.send(AccountAPI.account(id))
            form.guardianFirstName = account.firstName
            form.guardianLastName = account.lastName
            form.guardianPhone = account.phone ?? ""
            versions = try? await appModel.api.send(LegalAPI.versions())
            self.account = account
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private func submit() async {
        guard !isBusy else { return }
        // An earlier answer may have stopped fitting after a change.
        if let bad = steps.first(where: { !found(on: $0).isEmpty }) {
            if bad != step { go(bad) }
            showsProblems = true
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let texts = if let versions { versions } else { try await appModel.api.send(LegalAPI.versions()) }
            versions = texts
            guard let request = form.request(courseId: courseId, course: course, versions: texts, today: today) else { return }
            let id = try await appModel.api.accountId()
            let created = try await appModel.api.send(AccountApplicationEndpoints.submit(accountId: id, request))
            form = ApplyForm()
            sentId = created.id
        } catch let error as APIError {
            await show(error)
        } catch {
            general = "error.generic"
        }
    }

    private func show(_ error: APIError) async {
        let code = error.code?.rawValue ?? ""
        if let field = form.field(forCode: code, minor: form.isMinor(on: today)), let target = steps.first(where: { $0.fields.contains(field) }) {
            if target != step { go(target) }
            answered = [field: .code(code)]
            return
        }
        if code == "LEGAL_VERSION_OUTDATED" {
            versions = try? await appModel.api.send(LegalAPI.versions())
            keepsMessage = true
            form.untickConsents()
        }
        isDuplicate = code == "DUPLICATE_APPLICATION"
        general = applyCodeText(code) ?? error.message
    }
}

private extension ApplyStep {
    var name: LocalizedStringResource {
        switch self {
        case .who: "apply.step.who"
        case .person: "apply.step.person"
        case .guardian: "apply.guardian"
        case .health: "apply.step.health"
        case .consent: "apply.step.consent"
        }
    }
}
