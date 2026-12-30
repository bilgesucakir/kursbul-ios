import KursbulKit
import SwiftUI

// Yeni kurs / Kursu düzenle (API doc 16; no photos, owner 2026-12-27). The rules are in `CourseFormRules`.

extension CourseRequest {
    /// An empty draft with the API's required choices filled in.
    static var blank: CourseRequest {
        CourseRequest(type: .sports, lessonFormat: .group, name: "", locationMode: .venue, gender: .all,
                      disabilityApproach: .standard, periodType: .allYear, scheduleSlots: [], free: false,
                      equipmentNeeded: false, hasOtherFees: false, otherFees: [])
    }

    /// Everything the course holds, to send back on `PUT` (a full replace, doc 16).
    init(_ r: CourseResponse) {
        self.init(
            version: r.version, type: r.type ?? .sports, lessonFormat: r.lessonFormat ?? .group, name: r.name ?? "",
            description: r.description, branchId: r.branch?.id, customBranchName: r.customBranchName,
            subBranchIds: r.subBranches?.compactMap(\.id), para: r.para, locationMode: r.locationMode ?? .venue,
            locationId: r.locationId, gender: r.gender ?? .all, ageMin: r.ageMin, ageMax: r.ageMax,
            gradeMin: r.gradeMin, gradeMax: r.gradeMax, allGradeLevels: r.allGradeLevels, level: r.level,
            tryoutRequired: r.tryoutRequired, freeTrial: r.freeTrial, disabilityApproach: r.disabilityApproach ?? .standard,
            disabilityTypes: r.disabilityTypes, disabilityOtherText: r.disabilityOtherText,
            adaptationsText: r.adaptationsText, companionAllowed: r.companionAllowed, healthWarnings: r.healthWarnings,
            healthReportRequired: r.healthReportRequired, periodType: r.periodType ?? .allYear,
            startDate: r.startDate, endDate: r.endDate,
            scheduleSlots: (r.scheduleSlots ?? []).map {
                ScheduleSlotRequest(dayOfWeek: $0.dayOfWeek, startTime: String(($0.startTime ?? "09:00").prefix(5)),
                                    endTime: String(($0.endTime ?? "10:00").prefix(5)))
            },
            free: r.free, priceAmount: r.priceAmount, currency: r.currency, billingPeriod: r.billingPeriod,
            priceNotes: r.priceNotes, discountType: r.discountType, discountValue: r.discountValue,
            discountEndsAt: r.discountEndsAt, equipmentNeeded: r.equipmentNeeded, equipmentProvided: r.equipmentProvided,
            equipmentBuy: r.equipmentBuy, equipmentRent: r.equipmentRent, equipmentDescription: r.equipmentDescription,
            equipmentCostNote: r.equipmentCostNote, hasOtherFees: r.hasOtherFees, otherFees: r.otherFees ?? [],
            capacity: r.capacity, instructorCount: r.instructorCount, instructorNames: r.instructorNames)
    }
}

/// A nil `courseId` creates a draft.
struct CourseFormView: View {
    let provider: ProviderSummary
    let courseId: UUID?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CourseDraft.new
    /// The form as it was opened; nil until it is read.
    @State private var original: CourseDraft?
    @State private var failed = false
    @State private var asksToLeave = false
    @State private var branches: [ReferenceBranch] = []
    @State private var locations: [LocationResponse]?
    @State private var addsLocation = false
    @State private var newFee = ""
    /// Problems show after the first press on Kaydet, then follow the typing.
    @State private var showsProblems = false
    @State private var refused: (field: CourseField, text: LocalizedStringResource, at: CourseDraft)?
    /// What was typed before somebody else's change was read.
    @State private var kept: Kept?
    @State private var runner = ActionRunner()

    private struct Kept {
        let mine: CourseRequest
        let changes: [CourseChange]
    }

    var body: some View {
        ScrollViewReader { page in
            KursbulForm {
                if failed {
                    Section {
                        Text("page.failed")
                        Button("action.retry") { Task { await load() } }
                    }
                } else if original == nil {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    if let kept { conflict(kept) }
                    fields
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("action.save") { Task { await save(page) } }.disabled(original == nil || runner.isBusy)
                }
            }
        }
        .pageTitle(courseId == nil ? "course.new" : "course.edit")
        .asksBeforeLeaving(hasChanges: original.map { $0 != draft } ?? false)
        .actionAlert(runner)
        .task { await load() }
        .task(id: draft.answer(.type, \.type)) {
            guard let type = draft.answer(.type, \.type) else { return }
            branches = (try? await appModel.api.send(AccountSettingsAPI.branches(type: type.rawValue))) ?? []
        }
        .sheet(isPresented: $addsLocation, onDismiss: { Task { await loadLocations() } }) {
            NavigationStack { LocationFormView(provider: provider, locationId: nil) }
        }
    }

    private func conflict(_ kept: Kept) -> some View {
        KursbulSection("form.conflict.title") {
            Text("form.conflict.text").foregroundStyle(KursbulColor.muted)
            Text(verbatim: kept.changes.map { String(localized: $0.name) }.joined(separator: ", "))
            Button("form.conflict.restore") {
                for change in kept.changes { change.copy(kept.mine, &draft.request) }
                self.kept = nil
            }
            Button("form.conflict.drop") { self.kept = nil }
        }
    }

    // MARK: Problems

    private var problems: CourseFormRules.Problems {
        var all = showsProblems ? CourseFormRules.problems(draft) : [:]
        if let refused, refused.at == draft, all[refused.field] == nil { all[refused.field] = refused.text }
        return all
    }

    /// The problem of a field, right under it.
    @ViewBuilder private func problem(_ field: CourseField) -> some View {
        if let text = problems[field] {
            Text(text).font(KursbulFont.small).foregroundStyle(KursbulColor.error).id(field).listRowSeparator(.hidden, edges: .top)
        }
    }

    // MARK: Fields

    @ViewBuilder private var fields: some View {
        KursbulSection("form.basics", isFirst: kept == nil) {
            choice("form.type", knownCases(CourseType.self), Binding(get: { draft.answer(.type, \.type) }, set: { if let type = $0 { draft.choose(type: type) } }))
            problem(.type)
            choice("form.lessonFormat", knownCases(LessonFormat.self), answer(.lessonFormat, \.lessonFormat))
            problem(.lessonFormat)
            TextField("form.name", text: $draft.request.name)
            problem(.name)
            TextField("form.description", text: $draft.request.description.orEmpty, axis: .vertical).lineLimit(3...8)
            problem(.description)
            if !draft.isOpen(.type) { branchFields }
            OptionalEnumPicker(title: "course.level", selection: $draft.request.level)
            if form.type == .sports, !draft.isOpen(.type) { Toggle("filter.para", isOn: $draft.request.para.orFalse) }
        }
        KursbulSection("form.where") {
            choice("form.locationMode", CourseFormRules.places(for: provider.providerType).withChosen(draft.answer(.place, \.locationMode)), answer(.place, \.locationMode))
            problem(.place)
            if !draft.isOpen(.place), form.locationMode == .venue { venue }
        }
        if !draft.isOpen(.type) { who }
        schedule
        price
        equipment
        accessibility
        KursbulSection("course.instructors") {
            LabeledField("form.instructorCount") { TextField("", text: $draft.request.instructorCount.asText).keyboardType(.numberPad) }
            problem(.instructorCount)
            TextField("form.instructorNames", text: $draft.request.instructorNames.orEmpty)
            problem(.instructorNames)
        }
    }

    private var form: CourseRequest { draft.request }

    @ViewBuilder private var branchFields: some View {
        Picker("form.branch", selection: $draft.branch) {
            Text("form.choose").tag(CourseDraft.Branch.none)
            ForEach(branches) { Text(verbatim: name($0.nameTr, $0.nameEn)).tag(CourseDraft.Branch.listed($0.id)) }
            Text("form.branch.custom").tag(CourseDraft.Branch.other)
        }
        problem(.branch)
        if draft.branch == .other {
            TextField("form.customBranch", text: $draft.request.customBranchName.orEmpty)
            problem(.customBranch)
        }
        if let subs = branches.first(where: { $0.id == form.branchId })?.subBranches, !subs.isEmpty {
            MultiChoiceRow(title: "form.subBranches", none: "form.choose", options: subs.map(\.id),
                           name: { id in subs.first { $0.id == id }.map { name($0.nameTr, $0.nameEn) } ?? "" }, selection: $draft.request.subBranchIds)
            problem(.subBranches)
        }
    }

    private func name(_ turkish: String, _ english: String) -> String { Locale.app.isTurkish ? turkish : english }

    @ViewBuilder private var venue: some View {
        if let locations, locations.isEmpty {
            Text("form.location.none").foregroundStyle(KursbulColor.muted)
        } else {
            Picker("form.location", selection: $draft.request.locationId) {
                Text("form.choose").tag(UUID?.none)
                ForEach(locations ?? []) { Text($0.label ?? $0.addressLine ?? $0.districtName ?? "").tag(UUID?.some($0.id)) }
            }
        }
        problem(.location)
        if locations?.isEmpty == true { Button("loc.new", systemImage: "plus") { addsLocation = true } }
    }

    private var who: some View {
        KursbulSection("form.who") {
            if form.type == .sports { EnumPicker(title: "filter.gender", selection: $draft.request.gender) }
            if form.type != .education {
                LabeledField("form.ageMin") { TextField("", text: $draft.request.ageMin.asText).keyboardType(.numberPad) }
                LabeledField("form.ageMax") { TextField("", text: $draft.request.ageMax.asText).keyboardType(.numberPad) }
                problem(.age)
            } else {
                Toggle("form.allGrades", isOn: $draft.request.allGradeLevels.orFalse)
                if form.allGradeLevels != true {
                    grade("form.gradeMin", $draft.request.gradeMin)
                    grade("form.gradeMax", $draft.request.gradeMax)
                    problem(.grades)
                }
            }
            LabeledField("course.capacity") { TextField("", text: $draft.request.capacity.asText).keyboardType(.numberPad) }
            problem(.capacity)
            if form.type == .sports { Toggle("course.tryoutRequired", isOn: $draft.request.tryoutRequired.orFalse) }
            Toggle("course.freeTrial", isOn: $draft.request.freeTrial.orFalse)
        }
    }

    private func grade(_ title: LocalizedStringKey, _ value: Binding<Int?>) -> some View {
        Picker(title, selection: value) {
            Text("form.choose").tag(Int?.none)
            ForEach(CourseLimits.grades, id: \.self) { Text(verbatim: gradeText($0)).tag(Int?.some($0)) }
        }
    }

    private var schedule: some View {
        KursbulSection("course.schedule") {
            choice("course.period", knownCases(PeriodType.self), answer(.period, \.periodType))
                // The pickers show today, so today is what is saved until another day is chosen.
                .onChange(of: form.periodType) { _, period in
                    guard period != .allYear else { return }
                    draft.request.startDate = form.startDate ?? .today
                    draft.request.endDate = form.endDate ?? form.startDate
                }
            problem(.period)
            if form.periodType != .allYear {
                DatePicker("course.start", selection: $draft.request.startDate.asDate, displayedComponents: .date)
                DatePicker("course.end", selection: $draft.request.endDate.asDate, displayedComponents: .date)
                problem(.dates)
            }
            ForEach(form.scheduleSlots.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                    ScheduleSlotEditor(slot: $draft.request.scheduleSlots[index])
                    if let text = problems[.slot(index)] { Text(text).font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
                }
                .id(CourseField.slot(index))
            }
            .onDelete { draft.request.scheduleSlots.remove(atOffsets: $0) }
            Button("form.addSlot", systemImage: "plus") {
                draft.request.scheduleSlots.append(ScheduleSlotRequest(dayOfWeek: 1, startTime: "17:00", endTime: "18:00"))
            }
            problem(.slots)
        }
    }

    private var price: some View {
        KursbulSection("course.price") {
            yesNo("form.isFree", yes: "form.free", no: "form.paid", answer(.free, \.free))
            problem(.free)
            if !draft.isOpen(.free), !form.free {
                DecimalField("form.price", amount: $draft.request.priceAmount)
                problem(.price)
                OptionalEnumPicker(title: "form.billingPeriod", none: "form.choose", selection: $draft.request.billingPeriod)
                problem(.billing)
                TextField("form.priceNotes", text: $draft.request.priceNotes.orEmpty)
                problem(.priceNotes)
                OptionalEnumPicker(title: "form.discountType", none: "common.none", selection: $draft.request.discountType)
                if let kind = form.discountType {
                    DecimalField(kind == .percent ? "form.discountPercent" : "form.discountAmount", amount: $draft.request.discountValue)
                    problem(.discount)
                    Toggle("form.discountHasEnd", isOn: Binding(get: { form.discountEndsAt != nil }, set: { draft.request.discountEndsAt = $0 ? .today : nil }))
                    if let end = form.discountEndsAt {
                        DatePicker("course.discountEnds", selection: $draft.request.discountEndsAt.asDate, displayedComponents: .date)
                        if end < .today { Text("form.discountEnded").font(KursbulFont.small).foregroundStyle(KursbulColor.warning) }
                    }
                    if let now = CourseFormRules.discountedPrice(form) {
                        LabeledContent("form.newPrice") {
                            HStack(spacing: KursbulSpacing.s2) {
                                Text(verbatim: moneyText(form.priceAmount)).strikethrough().foregroundStyle(KursbulColor.muted)
                                    .accessibilityLabel(Text("price.old \(moneyText(form.priceAmount))"))
                                Text(verbatim: moneyText(now)).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                            }
                        }
                    }
                }
            }
            yesNo("form.otherFees", yes: "detail.yes", no: "detail.no", answer(.otherFees, \.hasOtherFees))
            if !draft.isOpen(.otherFees), form.hasOtherFees {
                ForEach(form.otherFees, id: \.self) { Text($0) }
                    .onDelete { draft.request.otherFees.remove(atOffsets: $0) }
                HStack {
                    TextField("form.newFee", text: $newFee).onSubmit(addFee)
                    Button("form.add", action: addFee).buttonStyle(.borderless).disabled(newFee.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            problem(.otherFees)
        }
    }

    private func addFee() {
        let fee = newFee.trimmingCharacters(in: .whitespaces)
        newFee = ""
        if !fee.isEmpty, !form.otherFees.contains(fee) { draft.request.otherFees.append(fee) }
    }

    private var equipment: some View {
        KursbulSection("course.equipment") {
            yesNo("form.equipmentNeeded", yes: "detail.yes", no: "detail.no", answer(.equipment, \.equipmentNeeded))
            if !draft.isOpen(.equipment), form.equipmentNeeded {
                Toggle("form.equipmentProvided", isOn: $draft.request.equipmentProvided.orFalse)
                Toggle("form.equipmentBuy", isOn: $draft.request.equipmentBuy.orFalse)
                Toggle("form.equipmentRent", isOn: $draft.request.equipmentRent.orFalse)
            }
            problem(.equipment)
            if !draft.isOpen(.equipment), form.equipmentNeeded {
                if form.equipmentBuy == true || form.equipmentRent == true {
                    TextField("form.equipmentDescription", text: $draft.request.equipmentDescription.orEmpty)
                    problem(.equipmentDescription)
                }
                TextField("form.equipmentCost", text: $draft.request.equipmentCostNote.orEmpty)
                problem(.equipmentCost)
            }
        }
    }

    @ViewBuilder private var accessibility: some View {
        KursbulSection("course.accessibility") {
            choice("provider.approach", knownCases(CourseDisabilityApproach.self), answer(.approach, \.disabilityApproach))
            problem(.approach)
            if !draft.isOpen(.approach), form.disabilityApproach != .standard {
                EnumMultiSelect(selection: $draft.request.disabilityTypes)
                problem(.disabilityTypes)
                if form.disabilityTypes?.contains(.other) == true {
                    TextField("form.disabilityOther", text: $draft.request.disabilityOtherText.orEmpty)
                    problem(.disabilityOther)
                }
            }
            TextField("form.adaptations", text: $draft.request.adaptationsText.orEmpty, axis: .vertical)
            problem(.adaptations)
            Toggle("course.companion", isOn: $draft.request.companionAllowed.orFalse)
        }
        KursbulSection("course.health") {
            TextField("form.healthWarnings", text: $draft.request.healthWarnings.orEmpty, axis: .vertical)
            problem(.healthWarnings)
            if form.type == .sports, !draft.isOpen(.type) { Toggle("form.healthReport", isOn: $draft.request.healthReportRequired.orFalse) }
        }
    }

    // MARK: Pieces

    private func answer<Value>(_ question: CourseDraft.Question, _ path: WritableKeyPath<CourseRequest, Value>) -> Binding<Value?> {
        Binding(get: { draft.answer(question, path) }, set: { draft.set(question, path, $0) })
    }

    /// A question without an answer says "Seçin"; that line goes away once it is answered.
    private func choice<Value: RawRepresentable & Hashable>(_ title: LocalizedStringKey, _ values: [Value], _ selection: Binding<Value?>) -> some View
    where Value.RawValue == String {
        Picker(title, selection: selection) {
            if selection.wrappedValue == nil { Text("form.choose").tag(Value?.none) }
            ForEach(values, id: \.self) { Text(verbatim: enumText($0)).tag(Value?.some($0)) }
        }
    }

    private func yesNo(_ title: LocalizedStringKey, yes: LocalizedStringKey, no: LocalizedStringKey, _ selection: Binding<Bool?>) -> some View {
        Picker(title, selection: selection) {
            if selection.wrappedValue == nil { Text("form.choose").tag(Bool?.none) }
            Text(no).tag(Bool?.some(false))
            Text(yes).tag(Bool?.some(true))
        }
    }

    // MARK: Reading and saving

    private func loadLocations() async {
        if let new = try? await appModel.api.send(FullReadEndpoints.locations(provider.id)) {
            // The location just added is most likely the one of this course.
            if locations?.isEmpty == true, new.count == 1 { draft.request.locationId = new[0].id }
            locations = new
        }
    }

    private func load() async {
        guard original == nil else { return }
        failed = false
        await loadLocations()
        if let courseId {
            // Never an empty form over a course that could not be read: saving replaces the whole course.
            guard let course = try? await appModel.api.send(FullReadEndpoints.course(provider.id, courseId)) else { failed = !Task.isCancelled; return }
            draft = CourseDraft(request: CourseRequest(course))
        } else {
            draft = .new
            // One location: nothing to choose.
            if let only = locations, only.count == 1 { draft.request.locationId = only[0].id }
        }
        original = draft
    }

    private func save(_ page: ScrollViewProxy) async {
        if !newFee.isEmpty { addFee() }
        showsProblems = true
        refused = nil
        if let first = CourseFormRules.first(problems) {
            withAnimation { page.scrollTo(first, anchor: .center) }
            return
        }
        let form = draft.request.sendable
        let ok = await runner.run {
            if let courseId {
                _ = try await appModel.api.send(CourseEndpoints.update(providerId: provider.id, courseId: courseId, form))
            } else {
                _ = try await appModel.api.send(CourseEndpoints.create(providerId: provider.id, form))
            }
        }
        if ok { dismiss(); return }
        guard let error = runner.error else { return }
        if error.code?.rawValue == "STALE_VERSION" {
            await readTheNewest()
        } else if let field = CourseField(code: error.code?.rawValue) {
            refused = (field, panelErrorText(error), draft)
            runner.error = nil
            withAnimation { page.scrollTo(field, anchor: .center) }
        }
    }

    /// Somebody else saved meanwhile: their course comes into the form, and what was typed here can be put back over it.
    private func readTheNewest() async {
        guard let courseId, let before = original, let course = try? await appModel.api.send(FullReadEndpoints.course(provider.id, courseId)) else { return }
        runner.error = nil
        let changes = CourseChange.made(draft.request, since: before.request)
        kept = changes.isEmpty ? nil : Kept(mine: draft.request, changes: changes)
        draft = CourseDraft(request: CourseRequest(course))
        original = draft
        showsProblems = false
    }
}

private extension [LocationMode] {
    /// What an older course already has stays visible.
    func withChosen(_ mode: LocationMode?) -> [LocationMode] {
        guard let mode, !contains(mode) else { return self }
        return self + [mode]
    }
}

private struct ScheduleSlotEditor: View {
    @Binding var slot: ScheduleSlotRequest

    var body: some View {
        VStack(alignment: .leading) {
            Picker("form.day", selection: $slot.dayOfWeek) {
                ForEach(1...7, id: \.self) { Text(Calendar.app.weekdaySymbols[$0 % 7]).tag($0) }
            }
            HStack(spacing: KursbulSpacing.s4) {
                DatePicker("form.from", selection: time($slot.startTime), displayedComponents: .hourAndMinute)
                DatePicker("form.to", selection: time($slot.endTime), displayedComponents: .hourAndMinute)
            }
        }
    }

    /// "HH:mm" as a date picker value.
    private func time(_ text: Binding<String>) -> Binding<Date> {
        Binding(get: {
            let parts = text.wrappedValue.split(separator: ":").compactMap { Int($0) }
            return Calendar.current.date(bySettingHour: parts.first ?? 9, minute: parts.count > 1 ? parts[1] : 0,
                                         second: 0, of: Date()) ?? Date()
        }, set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            text.wrappedValue = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        })
    }
}
