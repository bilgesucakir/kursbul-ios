import KursbulKit
import SwiftUI

// Course and application details behind the Kurum paneli lists (web `CourseInfoTab`, `ApplicationView`).

/// A text for the errors a panel action can answer; anything else falls back to the general text.
func panelErrorText(_ error: APIError) -> LocalizedStringResource {
    switch error.code?.rawValue {
    case "STALE_VERSION": "act.err.stale"
    case "INVALID_STATUS_TRANSITION", "INVALID_COURSE_STATE": "act.err.state"
    case "PROVIDER_INCOMPLETE": "act.err.providerIncomplete"
    case "COURSE_ON_ADMIN_HOLD": "act.err.hold"
    case "MEMBERSHIP_REQUIRED": "act.err.membership"
    case "PLAN_LIMIT_REACHED": "act.err.planLimit"
    case "COURSE_HAS_APPLICATIONS": "act.err.hasApplications"
    case "COURSE_ARCHIVED": "act.err.archived"
    case "BLOCKED": "act.err.blocked"
    case "ALREADY_REPORTED": "act.err.alreadyReported"
    case "MESSAGE_NOT_FOUND": "act.err.messageGone"
    case "UNKNOWN_DISTRICT", "UNKNOWN_CITY": "act.err.unknownPlace"
    case "PLAN_FEATURE_NOT_INCLUDED": "page.forbidden.plan"
    case "EQUIPMENT_NOT_AVAILABLE", "EQUIPMENT_STOCK_CHANGED", "EQUIPMENT_BELOW_OUT": "equip.err.stock"
    case "EQUIPMENT_ALREADY_EXISTS": "equip.err.exists"
    case "EQUIPMENT_HAS_LOANS", "EQUIPMENT_OUT": "equip.err.hasLoans"
    case "EQUIPMENT_LOAN_ALREADY_RETURNED", "EQUIPMENT_RETURN_TOO_MANY": "equip.err.returned"
    case "EQUIPMENT_COURSE_HAS_NO_STUDENTS": "equip.err.noStudents"
    case "DUES_ALREADY_RECORDED": "dues.err.already"
    case "DUES_PAID_ON_INVALID": "dues.err.paidOn"
    case "DUES_PERIOD_INVALID", "DUES_PERIOD_REQUIRED", "DUES_DUPLICATE_PERIOD": "dues.err.period"
    case "DUES_COURSE_FREE": "dues.free"
    case "COORDINATES_OUTSIDE_DISTRICT", "LOCATION_OUTSIDE_TURKEY": "loc.err.outside"
    case "GEOCODER_BUSY", "GEOCODER_UNAVAILABLE": "loc.err.geocoder"
    default: codeText(error) ?? error.message
    }
}

/// The catalog's own text of an API code ("err.LOCATION_IN_USE"); nil when it has none.
private func codeText(_ error: APIError) -> LocalizedStringResource? {
    guard let code = error.code?.rawValue else { return nil }
    let key = "err." + code
    return catalogText(key, fallback: "").isEmpty ? nil : LocalizedStringResource(String.LocalizationValue(key))
}

func dateTimeText(_ date: Date?) -> String? {
    date?.appText(date: .abbreviated, time: .shortened)
}

private struct OptionalRow: View {
    let label: LocalizedStringKey
    let value: String?

    var body: some View {
        if let value, !value.isEmpty { ValueRow(label: label, value: value) }
    }
}

/// One alert for the last failed action.
private struct ActionErrorAlert: ViewModifier {
    let error: APIError?
    let dismiss: () -> Void

    func body(content: Content) -> some View {
        content.alert("act.err.title", isPresented: Binding(get: { error != nil }, set: { if !$0 { dismiss() } })) {
            Button("action.ok", role: .cancel) {}
        } message: {
            if let error { Text(panelErrorText(error)) }
        }
    }
}

extension View {
    fileprivate func actionErrorAlert(_ error: APIError?, dismiss: @escaping () -> Void) -> some View {
        modifier(ActionErrorAlert(error: error, dismiss: dismiss))
    }
}

// MARK: Kurs

struct CourseDetailPage: View {
    let provider: ProviderSummary
    @State private var model: CourseDetailModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var confirmArchive = false

    init(provider: ProviderSummary, courseId: UUID, api: APIClient) {
        self.provider = provider
        _model = State(initialValue: CourseDetailModel(api: api, providerId: provider.id, courseId: courseId))
    }

    var body: some View {
        KursbulList {
            switch model.state {
            case .loading:
                Section { ProgressView().frame(maxWidth: .infinity) }
            case .forbidden(let code):
                Section { Text(forbiddenText(code)).font(KursbulFont.body).foregroundStyle(KursbulColor.muted) }
            case .failed:
                Section {
                    Text("page.failed").font(KursbulFont.body)
                    Button("action.retry") { Task { await model.load() } }
                }
            case .loaded(let course):
                content(course)
            }
        }
        .pageTitle("students.course")
        .toolbar {
            if let course = model.course {
                ToolbarItem(placement: .primaryAction) { menu(course) }
            }
        }
        .task { await model.loadIfNeeded() }
        .refreshable { await model.load() }
        .actionErrorAlert(model.actionError) { model.clearActionError() }
        .onChange(of: model.isDeleted) { _, deleted in if deleted { dismiss() } }
        .alert("course.duplicated", isPresented: Binding(get: { model.duplicated != nil }, set: { _ in })) {
            Button("action.ok", role: .cancel) { dismiss() }
        } message: {
            Text("course.duplicated.message \(model.duplicated?.name ?? "")")
        }
        .confirmationDialog("course.delete.title", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("course.delete", role: .destructive) { Task { await model.delete() } }
        } message: {
            Text("course.delete.message")
        }
        .confirmationDialog("course.archive.title", isPresented: $confirmArchive, titleVisibility: .visible) {
            Button("course.archive") { Task { await model.archive() } }
        } message: {
            Text("course.archive.message")
        }
    }

    /// What a kurum does now and then with a course.
    private func menu(_ course: CourseDetail) -> some View {
        Menu {
            Button("course.duplicate", systemImage: "plus.square.on.square") { Task { await model.duplicate() } }
            if course.status == .published {
                Button("course.unpublish", systemImage: "eye.slash") { Task { await model.unpublish() } }
            }
            if !course.isArchived {
                Button("course.archive", systemImage: "archivebox") { confirmArchive = true }
            }
            Button("course.delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: {
            Label("detail.actions", systemImage: "ellipsis")
        }
        .disabled(model.isBusy)
    }

    @ViewBuilder private func content(_ course: CourseDetail) -> some View {
        Section {
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                Text(course.name).font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                course.status.statusLabel
            }
            if course.onAdminHold {
                Text("courses.hold").font(KursbulFont.body).foregroundStyle(KursbulColor.error)
                if let note = course.adminHoldNote, !note.isEmpty { Text(note).font(KursbulFont.body) }
            }
            if !course.isArchived {
                Toggle("course.acceptToggle", isOn: Binding(
                    get: { course.acceptingApplications },
                    set: { value in Task { await model.setAccepting(value) } }))
                    .disabled(model.isBusy)
            }
            if course.status == .draft {
                FilledButton("course.publish") { Task { await model.publish() } }.disabled(model.isBusy)
            }
        }

        CourseToolsSection(provider: provider, course: course)

        if let text = course.description, !text.isEmpty { KursbulSection("course.about") { Text(text) } }

        KursbulSection("detail.about") {
            ValueRow(label: "detail.type", value: localizedValue("courseType." + course.type))
            ValueRow(label: "detail.format", value: localizedValue("lessonFormat." + course.lessonFormat))
            OptionalRow(label: "detail.branch", value: branchText(course))
            OptionalRow(label: "detail.location", value: course.locationMode.map { localizedValue("locationMode." + $0) })
            OptionalRow(label: "detail.gender", value: course.gender.map { localizedValue("gender." + $0) })
            OptionalRow(label: "detail.age", value: rangeText(course.ageMin, course.ageMax))
            if course.allGradeLevels == true {
                ValueRow(label: "detail.grade", value: String(localized: "detail.allGrades"))
            } else {
                OptionalRow(label: "detail.grade", value: rangeText(course.gradeMin, course.gradeMax))
            }
            OptionalRow(label: "detail.level", value: course.level.map { localizedValue("level." + $0) })
            ValueRow(label: "detail.tryout", value: String(localized: course.tryoutRequired ? "detail.yes" : "detail.no"))
            OptionalRow(label: "detail.disability", value: course.disabilityApproach.map { localizedValue("disability." + $0) })
            OptionalRow(label: "detail.health", value: course.healthWarnings)
        }
        .font(KursbulFont.body)

        if let slots = course.scheduleSlots, !slots.isEmpty {
            KursbulSection("detail.schedule") {
                OptionalRow(label: "detail.period", value: course.periodType.map { localizedValue("period." + $0) })
                OptionalRow(label: "detail.starts", value: dayText(iso: course.startDate))
                OptionalRow(label: "detail.ends", value: dayText(iso: course.endDate))
                ForEach(slots) { slot in
                    ValueRow(label: weekdayKey(slot.dayOfWeek), value: "\(slot.startTime.prefix(5)) – \(slot.endTime.prefix(5))")
                }
            }
        }

        KursbulSection("detail.price") {
            if course.free {
                Text("courses.free").font(KursbulFont.body)
            } else if let amount = course.priceAmount {
                ValueRow(label: "detail.price", value: priceText(amount, course.currency, course.billingPeriod))
                if course.hasActiveDiscount == true, let discounted = course.discountedPriceAmount {
                    ValueRow(label: "detail.discounted", value: priceText(discounted, course.currency, course.billingPeriod))
                }
            }
            OptionalRow(label: "detail.priceNotes", value: course.priceNotes)
        }

        if course.capacity != nil || course.instructorNames?.isEmpty == false {
            KursbulSection("detail.people") {
                OptionalRow(label: "detail.capacity", value: course.capacity.map(String.init))
                OptionalRow(label: "detail.instructors", value: course.instructorNames)
            }
        }

        Section {
            OptionalRow(label: "detail.published", value: dateTimeText(course.publishedAt))
            OptionalRow(label: "detail.updated", value: dateTimeText(course.updatedAt))
        }
        .font(KursbulFont.body)
    }

    private func branchText(_ course: CourseDetail) -> String? {
        let names = [course.branch].compactMap { $0 } + (course.subBranches ?? [])
        let local = names.map { Locale.app.isTurkish ? $0.nameTr : $0.nameEn }
        let joined = (local + [course.customBranchName].compactMap { $0 }).joined(separator: ", ")
        return joined.isEmpty ? nil : joined
    }

    private func rangeText(_ min: Int?, _ max: Int?) -> String? {
        switch (min, max) {
        case let (min?, max?): "\(min) – \(max)"
        case let (min?, nil): "\(min)+"
        case let (nil, max?): "– \(max)"
        default: nil
        }
    }

    private func priceText(_ amount: Double, _ currency: String?, _ period: String?) -> String {
        let money = shortMoney(amount, currency)
        guard let period else { return money }
        return "\(money), \(localizedValue("billing." + period))"
    }

    private func weekdayKey(_ day: Int) -> LocalizedStringKey {
        let names = ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"]
        return LocalizedStringKey("weekday." + names[min(max(day, 1), 7) - 1])
    }
}

// MARK: Başvuru

struct ApplicationDetailPage: View {
    let provider: ProviderSummary
    @State private var model: ApplicationDetailModel
    @State private var form: ActionForm?
    @State private var confirmAccept = false

    enum ActionForm: String, Identifiable {
        case tryout, reject, remove, message
        var id: String { rawValue }
    }

    init(provider: ProviderSummary, applicationId: UUID, api: APIClient) {
        self.provider = provider
        _model = State(initialValue: ApplicationDetailModel(api: api, providerId: provider.id, applicationId: applicationId))
    }

    var body: some View {
        KursbulList {
            switch model.state {
            case .loading:
                Section { ProgressView().frame(maxWidth: .infinity) }
            case .forbidden(let code):
                Section { Text(forbiddenText(code)).font(KursbulFont.body).foregroundStyle(KursbulColor.muted) }
            case .failed:
                Section {
                    Text("page.failed").font(KursbulFont.body)
                    Button("action.retry") { Task { await model.load() } }
                }
            case .loaded(let application):
                content(application)
            }
        }
        .pageTitle("apps.detail")
        .task { await model.loadIfNeeded() }
        .refreshable { await model.load() }
        .actionErrorAlert(model.actionError) { model.clearActionError() }
        .sheet(item: $form) { form in
            ApplicationFormSheet(form: form, model: model)
        }
        .confirmationDialog("apps.accept.title", isPresented: $confirmAccept, titleVisibility: .visible) {
            Button("apps.accept") { Task { await model.accept() } }
        } message: {
            Text("apps.accept.message")
        }
    }

    @ViewBuilder private func content(_ application: ApplicationFull) -> some View {
        Section {
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                Text("\(application.applicant.firstName) \(application.applicant.lastName)").font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                Text(application.courseName).foregroundStyle(KursbulColor.muted)
                application.status.statusLabel
            }
            OptionalRow(label: "apps.submitted", value: dateTimeText(application.submittedAt))
            OptionalRow(label: "apps.firstResponse", value: dateTimeText(application.firstResponseAt))
            OptionalRow(label: "apps.acceptedAt", value: dateTimeText(application.acceptedAt))
            OptionalRow(label: "apps.finalAt", value: dateTimeText(application.finalStatusAt))
        }
        .font(KursbulFont.body)

        if let actions = model.actions {
            actionSection(application, actions)
        }

        KursbulSection("apps.applicant") {
            ValueRow(label: "apps.name", value: "\(application.applicant.firstName) \(application.applicant.lastName)")
            OptionalRow(label: "apps.ageLabel", value: application.applicant.age.map(String.init))
            OptionalRow(label: "apps.birthDate", value: dayText(iso: application.applicant.birthDate))
            OptionalRow(label: "detail.gender", value: application.applicant.gender.map { localizedValue("gender." + $0) })
            OptionalRow(label: "apps.grade", value: application.applicant.grade.map(String.init))
            OptionalRow(label: "apps.phone", value: application.applicant.phone)
            ValueRow(label: "apps.relationship", value: localizedValue("relationship." + application.relationship))
        }
        .font(KursbulFont.body)

        if let guardian = application.guardian {
            KursbulSection("apps.guardian") {
                ValueRow(label: "apps.name", value: "\(guardian.firstName) \(guardian.lastName)")
                ValueRow(label: "apps.phone", value: guardian.phone)
                ValueRow(label: "apps.relationship", value: localizedValue("guardian." + guardian.relationship))
            }
            .font(KursbulFont.body)
        }

        if let notes = application.notes, !notes.isEmpty {
            KursbulSection("apps.notes") { Text(notes).font(KursbulFont.body) }
        }

        if let health = application.health {
            KursbulSection("apps.health") {
                OptionalRow(label: "apps.height", value: health.heightCm.map { "\($0.formatted(.number.locale(.app))) cm" })
                OptionalRow(label: "apps.weight", value: health.weightKg.map { "\($0.formatted(.number.locale(.app))) kg" })
                ValueRow(label: "apps.supportNeeds", value: String(localized: health.hasSupportNeeds ? "detail.yes" : "detail.no"))
                OptionalRow(label: "apps.supportText", value: health.supportNeedsText)
            }
            .font(KursbulFont.body)
        }

        if let tryout = application.tryout {
            KursbulSection("apps.tryoutInfo") {
                ValueRow(label: "apps.tryoutAt", value: dateTimeText(tryout.at) ?? "")
                ValueRow(label: "apps.tryoutPlace", value: tryout.place)
                OptionalRow(label: "apps.notes", value: tryout.notes)
            }
            .font(KursbulFont.body)
        }

        if application.rejectionReason != nil || application.rejectionNote != nil || application.removalNote != nil {
            KursbulSection("apps.outcome") {
                if let reason = application.rejectionReason, reason != .unknown {
                    ValueRow(label: "apps.reason", value: localizedValue("rejection." + reason.rawValue))
                }
                OptionalRow(label: "apps.note", value: application.rejectionNote ?? application.removalNote)
            }
            .font(KursbulFont.body)
        }
    }

    @ViewBuilder private func actionSection(_ application: ApplicationFull, _ actions: ApplicationActions) -> some View {
        if actions.hasAny || actions.message || model.conversationId != nil {
            KursbulSection("detail.actions") {
                if actions.accept { FilledButton("apps.accept") { confirmAccept = true } }
                if actions.review { Button("apps.review") { Task { await model.review() } } }
                if actions.tryout { Button("apps.invite") { form = .tryout } }
                if actions.reject { Button("apps.reject", role: .destructive) { form = .reject } }
                if actions.remove { Button("apps.remove", role: .destructive) { form = .remove } }
                if let thread = model.conversationId {
                    NavigationLink(value: PanelRoute.thread(thread)) { Label("apps.openThread", systemImage: "bubble.left") }
                } else if actions.message {
                    Button("apps.message") { form = .message }
                }
            }
            .font(KursbulFont.body)
            .disabled(model.isBusy)
        }
    }
}

/// The small forms: tryout, reject, remove, first message. What the Kurum writes here is shown to the applicant.
private struct ApplicationFormSheet: View {
    let form: ApplicationDetailPage.ActionForm
    let model: ApplicationDetailModel
    @Environment(\.dismiss) private var dismiss
    @State private var date = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @State private var place = ""
    @State private var text = ""
    @State private var reason: RejectionReason?

    private static let istanbul = TimeZone(identifier: "Europe/Istanbul") ?? .current

    var body: some View {
        NavigationStack {
            KursbulForm {
                switch form {
                case .tryout:
                    Section {
                        DatePicker("apps.tryoutAt", selection: $date, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                            .environment(\.timeZone, Self.istanbul)
                        TextField("apps.tryoutPlace", text: $place)
                    }
                    notes("apps.notes", limit: 500)
                case .reject:
                    Section {
                        Picker("apps.reason", selection: $reason) {
                            Text("apps.reasonNone").tag(RejectionReason?.none)
                            ForEach(RejectionReason.choices, id: \.self) { item in
                                Text(LocalizedStringKey("rejection." + item.rawValue)).tag(RejectionReason?.some(item))
                            }
                        }
                    }
                    notes("apps.note", limit: 500)
                case .remove:
                    notes("apps.note", limit: 500)
                case .message:
                    notes("apps.message", limit: 2000)
                }
                Section { Text(hint).font(KursbulFont.body).foregroundStyle(KursbulColor.muted) }
            }
            .font(KursbulFont.body)
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("action.send") { Task { await submit() } }.disabled(!isValid || model.isBusy)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .actionErrorAlert(model.actionError) { model.clearActionError() }
    }

    private var title: LocalizedStringKey {
        switch form {
        case .tryout: "apps.invite"
        case .reject: "apps.reject"
        case .remove: "apps.remove"
        case .message: "apps.message"
        }
    }

    private var hint: LocalizedStringKey { form == .message ? "apps.hint.message" : "apps.hint.visible" }

    private var isValid: Bool {
        switch form {
        case .tryout: !place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && place.count <= 200 && text.count <= 500
        case .reject, .remove: text.count <= 500
        case .message: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= 2000
        }
    }

    private func notes(_ label: LocalizedStringKey, limit: Int) -> some View {
        Section {
            TextField(label, text: $text, axis: .vertical).lineLimit(3...8)
        } footer: {
            Text("form.charCount \(text.count) \(limit)")
        }
    }

    private func submit() async {
        switch form {
        case .tryout: await model.invite(at: date, place: place, notes: text)
        case .reject: await model.reject(reason: reason, note: text)
        case .remove: await model.remove(note: text)
        case .message: _ = await model.startConversation(message: text)
        }
        if model.actionError == nil { dismiss() }
    }
}
