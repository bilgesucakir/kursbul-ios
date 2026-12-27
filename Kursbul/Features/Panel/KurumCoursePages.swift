import KursbulKit
import SwiftUI

// Kurum paneli, one course: the course form (doc 16), photos (doc 25), Üyeler with the join code and join
// requests (doc 31), Kurs alanı for staff (doc 20), Yoklama (doc 32) and Aidat (doc 33).

/// Exports carry personal data: the person confirms the KVKK note first (doc 24), then the file opens in the
/// share sheet.
struct KvkkExportButton: View {
    let title: LocalizedStringKey
    let runner: ActionRunner
    let fetch: @MainActor () async throws -> DownloadedFile
    @State private var asking = false
    @State private var confirmed = false

    var body: some View {
        Group {
            if confirmed {
                DownloadButton(title: title, runner: runner, fetch: fetch)
            } else {
                Button { asking = true } label: { Label(title, systemImage: "square.and.arrow.down") }
            }
        }
        .confirmationDialog("export.kvkk.title", isPresented: $asking, titleVisibility: .visible) {
            Button("export.kvkk.accept") { confirmed = true }
            Button("action.cancel", role: .cancel) {}
        } message: {
            Text("export.kvkk.message")
        }
    }
}

/// The links of a course page that lead to the pages in this file.
struct CourseToolsSection: View {
    let provider: ProviderSummary
    let course: CourseDetail
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()

    private var courseId: UUID { course.id }

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        KursbulSection("course.tools") {
            NavigationLink { CourseFormView(provider: provider, courseId: courseId) } label: { Label("course.edit", systemImage: "pencil") }
            NavigationLink { CourseCalendarPage(provider: provider, course: course) } label: { Label("course.calendar", systemImage: "calendar") }
            NavigationLink { CoursePhotosView(provider: provider, courseId: courseId) } label: { Label("course.photos", systemImage: "photo.on.rectangle") }
            NavigationLink { CourseMembersView(provider: provider, courseId: courseId) } label: { Label("course.members", systemImage: "person.3") }
            NavigationLink { StaffCourseSpaceView(provider: provider, courseId: courseId) } label: { Label("course.space", systemImage: "megaphone") }
            NavigationLink { AttendanceListView(provider: provider, courseId: courseId) } label: { Label("course.attendance", systemImage: "checklist") }
            NavigationLink { CourseDuesView(provider: provider, courseId: courseId) } label: { Label("course.dues", systemImage: "turkishlirasign.circle") }
            NavigationLink(value: PanelRoute.courseApplications(courseId)) { Label("course.applications", systemImage: "tray.full") }
            KvkkExportButton(title: "export.applicants", runner: runner) {
                try await api.send(ProviderExportEndpoints.applicants(providerId: p, courseId: c, acknowledgeKvkk: true))
            }
        }
        .actionAlert(runner)
    }
}

// MARK: Course form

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

/// Yeni kurs / Kursu düzenle. A nil `courseId` creates a draft.
struct CourseFormView: View {
    let provider: ProviderSummary
    let courseId: UUID?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var form = CourseRequest.blank
    @State private var loaded = false
    @State private var branches: [ReferenceBranch] = []
    @State private var locations: [LocationResponse] = []
    @State private var newFee = ""
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            if !loaded {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                fields
            }
        }
        .navigationTitle(courseId == nil ? "course.new" : "course.edit")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { await save() } }
                    .disabled(form.name.trimmingCharacters(in: .whitespaces).isEmpty || runner.isBusy)
            }
        }
        .actionAlert(runner)
        .task { await load() }
        .task(id: form.type) {
            branches = (try? await appModel.api.send(AccountSettingsAPI.branches(type: form.type.rawValue))) ?? []
        }
    }

    @ViewBuilder private var fields: some View {
        KursbulSection("form.basics") {
            TextField("form.name", text: $form.name)
            TextField("form.description", text: $form.description.orEmpty, axis: .vertical).lineLimit(3...8)
            EnumPicker(title: "form.type", selection: $form.type)
            EnumPicker(title: "form.lessonFormat", selection: $form.lessonFormat)
            Picker("form.branch", selection: $form.branchId) {
                Text("form.branch.custom").tag(Int?.none)
                ForEach(branches) { Text(Locale.current.language.languageCode?.identifier == "tr" ? $0.nameTr : $0.nameEn).tag(Int?.some($0.id)) }
            }
            if form.branchId == nil { TextField("form.customBranch", text: $form.customBranchName.orEmpty) }
            OptionalEnumPicker(title: "course.level", selection: $form.level)
            Toggle("filter.para", isOn: $form.para.orFalse)
        }
        KursbulSection("form.where") {
            EnumPicker(title: "form.locationMode", selection: $form.locationMode)
            if form.locationMode == .venue {
                Picker("form.location", selection: $form.locationId) {
                    Text("form.choose").tag(UUID?.none)
                    ForEach(locations) { Text($0.label ?? $0.addressLine ?? $0.districtName ?? "").tag(UUID?.some($0.id)) }
                }
            }
        }
        KursbulSection("form.who") {
            EnumPicker(title: "filter.gender", selection: $form.gender)
            LabeledField("form.ageMin") { TextField("", text: $form.ageMin.asText).keyboardType(.numberPad) }
            LabeledField("form.ageMax") { TextField("", text: $form.ageMax.asText).keyboardType(.numberPad) }
            if form.type == .education {
                Toggle("form.allGrades", isOn: $form.allGradeLevels.orFalse)
                if form.allGradeLevels != true {
                    LabeledField("form.gradeMin") { TextField("", text: $form.gradeMin.asText).keyboardType(.numberPad) }
                    LabeledField("form.gradeMax") { TextField("", text: $form.gradeMax.asText).keyboardType(.numberPad) }
                }
            }
            LabeledField("course.capacity") { TextField("", text: $form.capacity.asText).keyboardType(.numberPad) }
            Toggle("course.tryoutRequired", isOn: $form.tryoutRequired.orFalse)
            Toggle("course.freeTrial", isOn: $form.freeTrial.orFalse)
        }
        KursbulSection("course.schedule") {
            EnumPicker(title: "course.period", selection: $form.periodType)
            if form.periodType != .allYear {
                DatePicker("course.start", selection: $form.startDate.asDate, displayedComponents: .date)
                DatePicker("course.end", selection: $form.endDate.asDate, displayedComponents: .date)
            }
            ForEach(form.scheduleSlots.indices, id: \.self) { index in
                ScheduleSlotEditor(slot: $form.scheduleSlots[index])
            }
            .onDelete { form.scheduleSlots.remove(atOffsets: $0) }
            Button("form.addSlot") {
                form.scheduleSlots.append(ScheduleSlotRequest(dayOfWeek: 1, startTime: "17:00", endTime: "18:00"))
            }
        }
        KursbulSection("course.price") {
            Toggle("courses.free", isOn: $form.free)
            if !form.free {
                LabeledField("form.price") { TextField("", text: $form.priceAmount.asText).keyboardType(.decimalPad) }
                OptionalEnumPicker(title: "form.billingPeriod", selection: $form.billingPeriod)
                TextField("form.priceNotes", text: $form.priceNotes.orEmpty)
                OptionalEnumPicker(title: "form.discountType", none: "common.none", selection: $form.discountType)
                if form.discountType != nil {
                    LabeledField("form.discountValue") { TextField("", text: $form.discountValue.asText).keyboardType(.decimalPad) }
                    DatePicker("course.discountEnds", selection: $form.discountEndsAt.asDate, displayedComponents: .date)
                }
            }
            Toggle("form.otherFees", isOn: $form.hasOtherFees)
            if form.hasOtherFees {
                ForEach(form.otherFees, id: \.self) { Text($0) }
                    .onDelete { form.otherFees.remove(atOffsets: $0) }
                HStack {
                    TextField("form.newFee", text: $newFee)
                    Button("form.add") { form.otherFees.append(newFee); newFee = "" }.disabled(newFee.isEmpty)
                }
            }
        }
        KursbulSection("course.equipment") {
            Toggle("form.equipmentNeeded", isOn: $form.equipmentNeeded)
            if form.equipmentNeeded {
                Toggle("form.equipmentProvided", isOn: $form.equipmentProvided.orFalse)
                Toggle("form.equipmentBuy", isOn: $form.equipmentBuy.orFalse)
                Toggle("form.equipmentRent", isOn: $form.equipmentRent.orFalse)
                TextField("form.equipmentDescription", text: $form.equipmentDescription.orEmpty)
                TextField("form.equipmentCost", text: $form.equipmentCostNote.orEmpty)
            }
        }
        KursbulSection("course.accessibility") {
            EnumPicker(title: "provider.approach", selection: $form.disabilityApproach)
            if form.disabilityApproach != .standard {
                EnumMultiSelect(selection: $form.disabilityTypes)
                TextField("form.adaptations", text: $form.adaptationsText.orEmpty, axis: .vertical)
                Toggle("course.companion", isOn: $form.companionAllowed.orFalse)
            }
        }
        KursbulSection("course.health") {
            TextField("form.healthWarnings", text: $form.healthWarnings.orEmpty, axis: .vertical)
            Toggle("form.healthReport", isOn: $form.healthReportRequired.orFalse)
        }
        KursbulSection("detail.people") {
            LabeledField("form.instructorCount") { TextField("", text: $form.instructorCount.asText).keyboardType(.numberPad) }
            TextField("course.instructors", text: $form.instructorNames.orEmpty)
        }
    }

    private func load() async {
        guard !loaded else { return }
        let api = appModel.api
        locations = (try? await api.send(FullReadEndpoints.locations(provider.id))) ?? []
        if let courseId, let course = try? await api.send(FullReadEndpoints.course(provider.id, courseId)) {
            form = CourseRequest(course)
        }
        loaded = true
    }

    private func save() async {
        let ok = await runner.run {
            if let courseId {
                _ = try await appModel.api.send(CourseEndpoints.update(providerId: provider.id, courseId: courseId, form))
            } else {
                _ = try await appModel.api.send(CourseEndpoints.create(providerId: provider.id, form))
            }
        }
        if ok { dismiss() }
    }
}

private struct ScheduleSlotEditor: View {
    @Binding var slot: ScheduleSlotRequest

    var body: some View {
        VStack(alignment: .leading) {
            Picker("form.day", selection: $slot.dayOfWeek) {
                ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0 % 7]).tag($0) }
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

/// Fotoğraflar of a course (doc 25): add, remove.
struct CoursePhotosView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()
    @State private var token = 0

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        KursbulList {
            Section {
                PhotoUploadButton(title: "photos.add", runner: runner) { file in
                    _ = try await api.send(CourseImageEndpoints.add(providerId: p, courseId: c, file: file))
                    token += 1
                }
            }
            ResourceSection(fetch: { try await api.send(FullReadEndpoints.course(p, c)).photos ?? [] }) { photos in
                if photos.isEmpty { Text("page.empty").foregroundStyle(KursbulColor.muted) }
                ForEach(photos) { photo in
                    HStack {
                        RemoteImage(url: photo.urls?.small).frame(width: 96, height: 72).clipShape(RoundedRectangle(cornerRadius: KursbulSpacing.s3))
                        Spacer()
                        AsyncButton("photos.delete", role: .destructive, confirm: "photos.delete.confirm", runner: runner) {
                            _ = try await api.send(CourseImageEndpoints.delete(providerId: p, courseId: c, imageId: photo.id))
                            token += 1
                        }
                    }
                }
            }
            .id(token)
        }
        .navigationTitle("course.photos")
        .actionAlert(runner)
    }
}

// MARK: Üyeler

struct CourseMembersView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()
    @State private var token = 0
    @State private var query = StudentsQuery()
    @State private var codeExpiry = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        KursbulList {
            KursbulSection("att.students") { StudentRows(provider: provider, inCourse: c, query: $query, token: token) }
            Group {
                ResourceSection(title: "join.codeTitle", fetch: { try? await api.send(ProviderCourseJoinCodeEndpoints.get(providerId: p, courseId: c)) }) { code in
                    if let code, let text = code.code {
                        Text(text).font(.title2.monospaced().bold()).textSelection(.enabled)
                        InfoRow(label: "join.expires", value: dateTimeText(code.expiresAt))
                        Text(code.usable ? "join.usable" : "join.notUsable").foregroundStyle(KursbulColor.muted)
                        AsyncButton(code.enabled ? "join.disable" : "join.enable", runner: runner) {
                            _ = try await api.send(ProviderCourseJoinCodeEndpoints.put(providerId: p, courseId: c,
                                JoinCodeRequest(expiresAt: code.expiresAt ?? codeExpiry, enabled: !code.enabled)))
                            token += 1
                        }
                        AsyncButton("join.renew", confirm: "join.renew.confirm", runner: runner) {
                            _ = try await api.send(ProviderCourseJoinCodeEndpoints.renew(providerId: p, courseId: c))
                            token += 1
                        }
                    } else {
                        DatePicker("join.expires", selection: $codeExpiry, in: Date()..., displayedComponents: .date)
                        AsyncButton("join.create", runner: runner) {
                            _ = try await api.send(ProviderCourseJoinCodeEndpoints.put(providerId: p, courseId: c,
                                JoinCodeRequest(expiresAt: codeExpiry, enabled: true)))
                            token += 1
                        }
                    }
                }
                KursbulSection("join.pending") {
                    PagedRows(fetch: { page in
                        try await api.send(ProviderCourseJoinEndpoints.list(providerId: p, courseId: c, status: .pending, page: page, size: 20))
                    }) { join in
                        NavigationLink { JoinRequestPage(provider: provider, joinId: join.id) } label: {
                            TitledRow(nameWithAge(fullName(join.studentFirstName, join.studentLastName), join.studentAge), join.requesterName)
                        }
                    }
                }
            }
            .id(token)
        }
        .navigationTitle("course.members")
        .studentTools($query, sorts: StudentsQuery.sortsInCourse, courses: nil)
        .actionAlert(runner)
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }
}

/// One join request: accept (as a new student or matched to one) or reject (doc 31).
struct JoinRequestPage: View {
    let provider: ProviderSummary
    let joinId: UUID
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()
    @State private var match: UUID?
    @State private var reason = ""

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let id = joinId
        LoadingView(fetch: { try await api.send(ProviderCourseJoinEndpoints.get(providerId: p, joinId: id)) }) { join, _ in
            KursbulForm {
                Section {
                    TitledRow(fullName(join.studentFirstName, join.studentLastName), join.courseName) { join.status?.statusLabel }
                    InfoRow(label: "social.birthDate", value: dayText(join.studentBirthDate))
                    InfoRow(label: "filter.gender", value: enumText(join.studentGender))
                    InfoRow(label: "filter.grade", value: join.studentGrade.map(String.init))
                    InfoRow(label: "join.requester", value: join.requesterName)
                }
                if let guardian = join.guardian {
                    KursbulSection("apply.guardian") {
                        Text(fullName(guardian.firstName, guardian.lastName))
                        InfoRow(label: "apply.phone", value: guardian.phone)
                    }
                }
                if join.status == .pending {
                    KursbulSection("join.match") {
                        Picker("join.matchStudent", selection: $match) {
                            Text("join.newStudent").tag(UUID?.none)
                            ForEach(Array((join.suggestedMatches ?? []).filter(\.matchable).enumerated()), id: \.offset) { _, s in
                                Text("\(fullName(s.firstName, s.lastName)) · \(dayText(s.birthDate))").tag(s.studentId)
                            }
                        }
                        AsyncButton("join.accept", prominent: true, runner: runner) {
                            _ = try await api.send(ProviderCourseJoinEndpoints.accept(providerId: p, joinId: id, AcceptJoinRequest(studentId: match)))
                            dismiss()
                        }
                    }
                    KursbulSection("join.reject") {
                        TextField("join.rejectReason", text: $reason)
                        AsyncButton("join.reject", role: .destructive, confirm: "join.reject.confirm", runner: runner) {
                            _ = try await api.send(ProviderCourseJoinEndpoints.reject(providerId: p, joinId: id,
                                RejectJoinRequest(reason: reason.isEmpty ? nil : reason)))
                            dismiss()
                        }
                    }
                }
            }
        }
        .navigationTitle("join.request")
        .actionAlert(runner)
    }
}

/// All pending join requests of the kurum (the panel page).
struct KurumJoinRequestsPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var token = 0

    var body: some View {
        let api = appModel.api
        let p = provider.id
        KursbulList {
            PagedRows(fetch: { page in
                try await api.send(ProviderCourseJoinEndpoints.list(providerId: p, status: .pending, page: page, size: 20))
            }) { join in
                NavigationLink { JoinRequestPage(provider: provider, joinId: join.id) } label: {
                    TitledRow(fullName(join.studentFirstName, join.studentLastName), join.courseName)
                }
            }
            .id(token)
        }
        .navigationTitle("join.requests")
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }
}

// MARK: Kurs alanı (staff)

struct StaffCourseSpaceView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var tab = 0
    @State private var token = 0
    @State private var runner = ActionRunner()
    @State private var editingAnnouncement: AnnouncementEdit?
    @State private var editingEvent: EventEdit?

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        KursbulList {
            Picker("space.section", selection: $tab) {
                Text("space.announcements").tag(0)
                Text("space.events").tag(1)
            }
            .pickerStyle(.segmented)
            if tab == 0 {
                PagedRows(fetch: { page in
                    try await api.send(ProviderCourseSpaceEndpoints.listAnnouncements(providerId: p, courseId: c, page: page, size: 20))
                }) { item in
                    VStack(alignment: .leading) {
                        AnnouncementRow(item: item)
                        if let read = item.readCount, let all = item.audienceCount { Text("space.reads \(read) \(all)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                        HStack {
                            Button("action.edit") { editingAnnouncement = AnnouncementEdit(id: item.id,
                                request: AnnouncementRequest(title: item.title ?? "", body: item.body ?? "", pinned: item.pinned)) }
                            Spacer()
                            AsyncButton("action.delete", role: .destructive, confirm: "space.delete.confirm", runner: runner) {
                                _ = try await api.send(ProviderCourseSpaceEndpoints.deleteAnnouncement(providerId: p, courseId: c, announcementId: item.id))
                                token += 1
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .id("a\(token)")
            } else {
                PagedRows(fetch: { page in
                    try await api.send(ProviderCourseSpaceEndpoints.listEvents(providerId: p, courseId: c, page: page, size: 20))
                }) { event in
                    VStack(alignment: .leading) {
                        EventRow(event: event)
                        if let read = event.readCount, let all = event.audienceCount { Text("space.reads \(read) \(all)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                        HStack {
                            Button("action.edit") { editingEvent = EventEdit(id: event.id, request: EventRequest(
                                title: event.title ?? "", startsAt: event.startsAt ?? Date(), endsAt: event.endsAt,
                                place: event.place, description: event.description, linkUrl: event.linkUrl)) }
                            Spacer()
                            AsyncButton("action.delete", role: .destructive, confirm: "space.delete.confirm", runner: runner) {
                                _ = try await api.send(ProviderCourseSpaceEndpoints.deleteEvent(providerId: p, courseId: c, eventId: event.id))
                                token += 1
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .id("e\(token)")
            }
        }
        .navigationTitle("course.space")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if tab == 0 {
                        editingAnnouncement = AnnouncementEdit(id: nil, request: AnnouncementRequest(title: "", body: ""))
                    } else {
                        editingEvent = EventEdit(id: nil, request: EventRequest(title: "", startsAt: Date()))
                    }
                } label: { Label("action.add", systemImage: "plus") }
            }
        }
        .sheet(item: $editingAnnouncement) { edit in
            NavigationStack {
                AnnouncementForm(edit: edit) { request in
                    if let id = edit.id {
                        _ = try await api.send(ProviderCourseSpaceEndpoints.updateAnnouncement(providerId: p, courseId: c, announcementId: id, request))
                    } else {
                        _ = try await api.send(ProviderCourseSpaceEndpoints.createAnnouncement(providerId: p, courseId: c, request))
                    }
                    token += 1
                }
            }
        }
        .sheet(item: $editingEvent) { edit in
            NavigationStack {
                EventForm(edit: edit) { request in
                    if let id = edit.id {
                        _ = try await api.send(ProviderCourseSpaceEndpoints.updateEvent(providerId: p, courseId: c, eventId: id, request))
                    } else {
                        _ = try await api.send(ProviderCourseSpaceEndpoints.createEvent(providerId: p, courseId: c, request))
                    }
                    token += 1
                }
            }
        }
        .actionAlert(runner)
    }
}

struct AnnouncementEdit: Identifiable {
    let id: UUID?
    var request: AnnouncementRequest
    var key: String { id?.uuidString ?? "new" }
}

struct EventEdit: Identifiable {
    let id: UUID?
    var request: EventRequest
}

private struct AnnouncementForm: View {
    @State var edit: AnnouncementEdit
    let save: @MainActor (AnnouncementRequest) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            TextField("space.title", text: $edit.request.title)
            TextField("space.body", text: $edit.request.body, axis: .vertical).lineLimit(4...12)
            Toggle("space.pinned", isOn: $edit.request.pinned.orFalse)
        }
        .navigationTitle("space.announcement")
        .toolbar {
            CloseToolbarItem()
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { if await runner.run({ try await save(edit.request) }) { dismiss() } } }
                    .disabled(edit.request.title.isEmpty || edit.request.body.isEmpty || runner.isBusy)
            }
        }
        .actionAlert(runner)
    }
}

private struct EventForm: View {
    @State var edit: EventEdit
    let save: @MainActor (EventRequest) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            TextField("space.title", text: $edit.request.title)
            DatePicker("space.startsAt", selection: $edit.request.startsAt)
            Toggle("space.hasEnd", isOn: Binding(get: { edit.request.endsAt != nil },
                                                 set: { edit.request.endsAt = $0 ? edit.request.startsAt.addingTimeInterval(3600) : nil }))
            if edit.request.endsAt != nil {
                DatePicker("space.endsAt", selection: Binding(get: { edit.request.endsAt ?? Date() }, set: { edit.request.endsAt = $0 }))
            }
            TextField("space.place", text: $edit.request.place.orEmpty)
            TextField("space.body", text: $edit.request.description.orEmpty, axis: .vertical).lineLimit(3...8)
            TextField("space.linkUrl", text: $edit.request.linkUrl.orEmpty).keyboardType(.URL).textInputAutocapitalization(.never)
        }
        .navigationTitle("space.event")
        .toolbar {
            CloseToolbarItem()
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { if await runner.run({ try await save(edit.request) }) { dismiss() } } }
                    .disabled(edit.request.title.isEmpty || runner.isBusy)
            }
        }
        .actionAlert(runner)
    }
}

// MARK: Yoklama

struct AttendanceListView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var token = 0
    @State private var students: [StudentSummaryResponse] = []
    @State private var studentId: UUID?
    @State private var range: DayRange?
    @State private var choosesDays = false
    @State private var runner = ActionRunner()

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        let student = studentId
        let days = range
        KursbulList {
            ResourceSection(fetch: { try await api.send(AttendanceEndpoints.summary(providerId: p, courseId: c, studentId: student, from: days?.from, to: days?.to)) }) { counts in
                if let days { ValueRow(label: "att.range", value: days.text) }
                ValueRow(label: "att.sessions", value: "\(counts.sessionCount)")
                ValueRow(label: "att.present", value: "\(counts.presentCount)")
                ValueRow(label: "att.absent", value: "\(counts.absentCount)")
            }
            Section {
                NavigationLink { AttendanceSessionView(provider: provider, courseId: courseId, sessionId: nil) } label: {
                    Label("att.new", systemImage: "plus")
                }
                KvkkExportButton(title: "att.export", runner: runner) {
                    try await api.send(AttendanceExportEndpoints.export(providerId: p, courseId: c, acknowledgeKvkk: true))
                }
            }
            KursbulSection("att.sessions") {
                PagedRows(fetch: { page in try await api.send(AttendanceEndpoints.list(providerId: p, courseId: c, studentId: student, from: days?.from, to: days?.to, page: page, size: 20)) }) { session in
                    NavigationLink { AttendanceSessionView(provider: provider, courseId: courseId, sessionId: session.id) } label: {
                        TitledRow(dateTimeText(session.heldAt) ?? dayText(session.heldDate),
                                  session.studentPresent.map { String(localized: $0 ? "att.present" : "att.absent") }
                                      ?? String(localized: "att.counts \(session.presentCount) \(session.absentCount)"))
                    }
                }
            }
        }
        .id("\(token)\(student?.uuidString ?? "")\(days?.text ?? "")")
        .navigationTitle("course.attendance")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                ListFilterMenu(isFiltered: student != nil || days != nil, clear: { studentId = nil; range = nil }) {
                    FilterPicker(title: "att.student", all: "att.allStudents", selection: $studentId,
                                 options: students.map { ($0.id, fullName($0.firstName, $0.lastName)) })
                    Button("att.range", systemImage: "calendar") { choosesDays = true }
                }
            }
        }
        .sheet(isPresented: $choosesDays) { DayRangeSheet(title: "att.range", range: $range) }
        .task { students = (try? await api.send(StudentEndpoints.list(providerId: p, courseId: c, sort: .nameAsc, size: 100)).items) ?? [] }
        .refreshable { token += 1 }
        .reloadOnReturn($token)
        .actionAlert(runner)
    }
}

/// One session: a new one starts from the roster, an existing one can be edited or deleted.
struct AttendanceSessionView: View {
    let provider: ProviderSummary
    let courseId: UUID
    let sessionId: UUID?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var heldAt = Date()
    @State private var rows: [AttendanceRowState] = []
    @State private var version = 0
    @State private var loaded = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            DatePicker("att.heldAt", selection: $heldAt)
            if !loaded { ProgressView() }
            KursbulSection("att.students") {
                if loaded && rows.isEmpty { Text("page.empty").foregroundStyle(KursbulColor.muted) }
                ForEach($rows) { $row in
                    Toggle(row.name, isOn: $row.present)
                }
                if !rows.isEmpty {
                    Button("att.allPresent") { for i in rows.indices { rows[i].present = true } }
                }
            }
            Section {
                AsyncButton("action.save", prominent: true, runner: runner) { try await save() }.disabled(rows.isEmpty)
                if let sessionId {
                    AsyncButton("action.delete", role: .destructive, confirm: "att.delete.confirm", runner: runner) {
                        _ = try await appModel.api.send(AttendanceEndpoints.delete(providerId: provider.id, courseId: courseId, sessionId: sessionId))
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(sessionId == nil ? "att.new" : "att.session")
        .actionAlert(runner)
        .task { await load() }
    }

    private func load() async {
        guard !loaded else { return }
        let api = appModel.api
        if let sessionId, let session = try? await api.send(AttendanceEndpoints.get(providerId: provider.id, courseId: courseId, sessionId: sessionId)) {
            heldAt = session.heldAt ?? Date()
            version = session.version
            rows = (session.entries ?? []).compactMap { e in
                e.studentId.map { AttendanceRowState(id: $0, name: fullName(e.firstName, e.lastName), present: e.present) }
            }
        } else if let roster = try? await api.send(AttendanceEndpoints.roster(providerId: provider.id, courseId: courseId, at: heldAt)) {
            rows = (roster.students ?? []).filter { !$0.passive }.map {
                AttendanceRowState(id: $0.id, name: fullName($0.firstName, $0.lastName), present: true)
            }
        }
        loaded = true
    }

    private func save() async throws {
        let entries = rows.map { AttendanceEntryRequest(studentId: $0.id, present: $0.present) }
        let api = appModel.api
        if let sessionId {
            _ = try await api.send(AttendanceEndpoints.update(providerId: provider.id, courseId: courseId, sessionId: sessionId,
                                                              AttendanceUpdateRequest(version: version, heldAt: heldAt, entries: entries)))
        } else {
            _ = try await api.send(AttendanceEndpoints.create(providerId: provider.id, courseId: courseId,
                                                              AttendanceCreateRequest(heldAt: heldAt, entries: entries)))
        }
        dismiss()
    }
}

struct AttendanceRowState: Identifiable {
    let id: UUID
    let name: String
    var present: Bool
}

// MARK: Aidat

struct CourseDuesView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var period = LocalDate.today
    /// How the course is paid; known once the first answer is there. Only a per-term course has `term`.
    @State private var billing: BillingPeriod?
    @State private var term: TermMonths?
    @State private var token = 0
    @State private var runner = ActionRunner()
    @State private var selected: Set<UUID> = []
    @State private var query = NameQuery()

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        let chosen = term?.start ?? period
        let end = term?.end
        let q = query
        KursbulList {
            Section {
                periodChoice
                if billing == .monthly {
                    NavigationLink { DuesReminderView(provider: provider, courseId: courseId) } label: { Label("dues.reminder", systemImage: "bell") }
                }
                KvkkExportButton(title: "dues.export", runner: runner) {
                    try await api.send(DuesExportEndpoints.exportCourse(providerId: p, courseId: c, acknowledgeKvkk: true))
                }
            }
            ResourceSection(fetch: { try await load(chosen, end) }) { dues in
                if dues.courseFree {
                    Section { Text("dues.free").foregroundStyle(KursbulColor.muted) }
                } else {
                    Section {
                        ValueRow(label: "dues.recorded", value: moneyText(dues.recordedTotal, currency: dues.currency))
                    }
                    KursbulSection("dues.notRecorded") {
                        if (dues.notRecorded ?? []).isEmpty { Text("page.empty").foregroundStyle(KursbulColor.muted) }
                        ForEach(Array(q.apply(to: dues.notRecorded ?? []) { fullName($0.firstName, $0.lastName) }.enumerated()), id: \.element.studentId) { _, row in
                            if let student = row.studentId {
                                HStack {
                                    Toggle(isOn: Binding(get: { selected.contains(student) },
                                                         set: { if $0 { selected.insert(student) } else { selected.remove(student) } })) {
                                        TitledRow(fullName(row.firstName, row.lastName),
                                                  moneyText(row.personalAmount ?? row.prefillAmount, currency: dues.currency))
                                    }
                                }
                            }
                        }
                        if !selected.isEmpty {
                            AsyncButton("dues.recordSelected \(selected.count)", prominent: true, runner: runner) {
                                _ = try await api.send(DuesEndpoints.bulk(providerId: p, courseId: c,
                                    DuesBulkRequest(studentIds: Array(selected), period: chosen, periodEnd: end, paidOn: .today)))
                                selected = []
                                token += 1
                            }
                        }
                    }
                    if !q.onlyUnpaid {
                        KursbulSection("dues.records") {
                            ForEach(q.apply(to: dues.records ?? []) { fullName($0.firstName, $0.lastName) }) { record in
                                NavigationLink { DuesRecordView(provider: provider, courseId: courseId, record: record) } label: {
                                    TitledRow(fullName(record.firstName, record.lastName),
                                              "\(moneyText(record.amount, currency: dues.currency)), \(dayText(record.paidOn))") {
                                        if record.status == .cancelled { StatusLabel(text: String(localized: "dues.cancelled"), tone: .bad) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .id("\(chosen.isoString)-\(end?.isoString ?? "")-\(token)")
        }
        .onChange(of: term) { selected = [] }
        .onChange(of: period) { selected = [] }
        .navigationTitle("course.dues")
        .listTools(isFiltered: q.onlyUnpaid, clear: { query.onlyUnpaid = false }, sort: $query.sort, sorts: NameQuery.Order.allCases) {
            Picker("dues.show", selection: $query.onlyUnpaid) {
                Text("att.allStudents").tag(false)
                Text("dues.onlyUnpaid").tag(true)
            }
        }
        .listSearch($query.text, prompt: "dues.search")
        .actionAlert(runner)
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }

    /// The months of a term, one month, a lesson day, or nothing for a one-time price.
    @ViewBuilder private var periodChoice: some View {
        switch billing {
        case .perTerm:
            if let term {
                monthPicker("dues.termStart", TermMonths.starts(around: .today, chosen: term.start), term.start) { self.term?.move(to: $0) }
                monthPicker("dues.termEnd", term.ends, term.end.monthStart) { self.term?.finish(in: $0) }
            }
        case .monthly:
            monthPicker("dues.period", TermMonths.starts(around: .today, chosen: period), period.monthStart) { period = $0 }
        case .oneTime, nil:
            EmptyView()
        default:
            DatePicker("dues.period", selection: $period.asDate, displayedComponents: .date)
        }
    }

    private func monthPicker(_ title: LocalizedStringKey, _ months: [LocalDate], _ chosen: LocalDate, pick: @escaping @MainActor @Sendable (LocalDate) -> Void) -> some View {
        Picker(title, selection: Binding(get: { chosen }, set: pick)) {
            ForEach(months, id: \.self) { Text(verbatim: periodText(.monthly, $0)).tag($0) }
        }
    }

    /// The first answer says how the course is paid. A per-term course then opens on the term that is running, else on this month.
    private func load(_ start: LocalDate, _ end: LocalDate?) async throws -> DuesCourseResponse {
        let api = appModel.api
        let answer = try await api.send(DuesEndpoints.list(providerId: provider.id, courseId: courseId, period: start, periodEnd: end))
        if billing != answer.billingPeriod { billing = answer.billingPeriod }
        guard answer.billingPeriod == .perTerm, !answer.courseFree, end == nil else { return answer }
        let month = TermMonths(monthOf: .today)
        let now = try await api.send(DuesEndpoints.list(providerId: provider.id, courseId: courseId, period: month.start, periodEnd: month.end))
        let running = (now.records ?? []).lazy.compactMap { record -> TermMonths? in
            guard record.status != .cancelled, let from = record.periodStart, let to = record.periodEnd, from == from.monthStart, to == to.monthEnd else { return nil }
            return TermMonths(from: from, to: to)
        }.first
        term = running ?? month
        return now
    }
}

struct DuesRecordView: View {
    let provider: ProviderSummary
    let courseId: UUID
    let record: DuesRecordResponse
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Decimal?
    @State private var paidOn = LocalDate.today
    @State private var note: String?
    @State private var reason = ""
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                Text(fullName(record.firstName, record.lastName)).font(KursbulFont.item)
                InfoRow(label: "dues.period", value: periodText(record.billingPeriod, record.periodStart, record.periodEnd, label: record.periodLabel))
                InfoRow(label: "dues.recordedBy", value: record.recordedByName)
                Text(enumText(record.status)).foregroundStyle(KursbulColor.muted)
            }
            if record.status != .cancelled {
                KursbulSection("dues.correct") {
                    LabeledField("dues.amount") { TextField("", text: $amount.asText).keyboardType(.decimalPad) }
                    DatePicker("dues.paidOn", selection: $paidOn.asDate, displayedComponents: .date)
                    TextField("dues.note", text: $note.orEmpty)
                    AsyncButton("action.save", prominent: true, runner: runner) {
                        guard let amount else { return }
                        _ = try await appModel.api.send(DuesEndpoints.correct(providerId: provider.id, courseId: courseId, duesId: record.id,
                            DuesCorrectRequest(version: record.version, amount: amount, paidOn: paidOn, note: note)))
                        dismiss()
                    }
                    .disabled(amount == nil)
                }
                KursbulSection("dues.cancel") {
                    TextField("dues.cancelReason", text: $reason)
                    AsyncButton("dues.cancel", role: .destructive, confirm: "dues.cancel.confirm", runner: runner) {
                        _ = try await appModel.api.send(DuesEndpoints.cancel(providerId: provider.id, courseId: courseId, duesId: record.id,
                            DuesCancelRequest(version: record.version, reason: reason)))
                        dismiss()
                    }
                    .disabled(reason.isEmpty)
                }
            } else if let reason = record.cancelReason {
                KursbulSection("dues.cancelReason") { Text(reason) }
            }
        }
        .navigationTitle("dues.record")
        .actionAlert(runner)
        .onAppear {
            amount = record.amount
            paidOn = record.paidOn ?? .today
            note = record.note
        }
    }
}

struct DuesReminderView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var start = 1
    @State private var end = 10
    @State private var enabled = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                Text(enabled ? "dues.reminder.on" : "dues.reminder.off").foregroundStyle(KursbulColor.muted)
                Stepper("dues.reminder.start \(start)", value: $start, in: 1...28)
                Stepper("dues.reminder.end \(end)", value: $end, in: start...28)
                AsyncButton("action.save", prominent: true, runner: runner) {
                    let answer = try await appModel.api.send(DuesReminderEndpoints.put(providerId: provider.id, courseId: courseId,
                                                                                       DuesReminderRequest(startDay: start, endDay: end)))
                    enabled = answer.enabled
                }
                if enabled {
                    AsyncButton("dues.reminder.turnOff", role: .destructive, runner: runner) {
                        _ = try await appModel.api.send(DuesReminderEndpoints.delete(providerId: provider.id, courseId: courseId))
                        enabled = false
                    }
                }
            } footer: { Text("dues.reminder.footer") }
        }
        .navigationTitle("dues.reminder")
        .actionAlert(runner)
        .task {
            guard let answer = try? await appModel.api.send(DuesReminderEndpoints.get(providerId: provider.id, courseId: courseId)) else { return }
            enabled = answer.enabled
            start = answer.startDay ?? 1
            end = answer.endDay ?? 10
        }
    }
}

/// Aidat for the whole kurum: who has not paid the period of today, and every payment.
struct KurumDuesPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var query = DuesQuery()
    @State private var courses: [CourseRow] = []
    @State private var sum: Sum?
    @State private var choosesDays = false
    @State private var token = 0
    @State private var runner = ActionRunner()

    /// Over every match, not only what is on screen.
    private struct Sum {
        let count: Int
        let amount: Decimal?
        let currency: String?
    }

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let isUnpaid = query.list == .unpaid
        KursbulList {
            Section {
                Picker("dues.lists", selection: $query.list) {
                    Text("dues.unpaid").tag(DuesQuery.List.unpaid)
                    Text("dues.payments").tag(DuesQuery.List.payments)
                }
                .pickerStyle(.segmented)
                .listSwitch()
            }
            .listSectionSpacing(.compact)
            if let sum, sum.count > 0 {
                Section {
                    if let days = query.paidOn { ValueRow(label: "dues.paidOn", value: days.text) }
                    ValueRow(label: isUnpaid ? "att.student" : "dues.paymentCount", value: sum.count.formatted())
                    ValueRow(label: isUnpaid ? "dues.unpaidTotal" : "equip.total", value: moneyText(sum.amount, currency: sum.currency))
                }
            }
            Section { if isUnpaid { unpaidRows } else { paymentRows } }
            Section {
                KvkkExportButton(title: "dues.export", runner: runner) {
                    try await api.send(DuesExportEndpoints.exportProvider(providerId: p, acknowledgeKvkk: true))
                }
            }
        }
        .navigationTitle("kurum.dues")
        .listSearch($query.text, prompt: "dues.search")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                ListFilterMenu(isFiltered: query.isFiltered, clear: { query.clear() }) {
                    FilterPicker(title: "students.course", all: "stats.allCourses", selection: $query.courseId, options: courses.map { ($0.id, $0.name) })
                    if !isUnpaid { Button("dues.paidRange", systemImage: "calendar") { choosesDays = true } }
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                if isUnpaid {
                    ListSortMenu(sort: $query.unpaidSort, sorts: DuesQuery.unpaidSorts)
                } else {
                    ListSortMenu(sort: $query.paymentSort, sorts: DuesQuery.paymentSorts)
                }
            }
        }
        .sheet(isPresented: $choosesDays) { DayRangeSheet(title: "dues.paidRange", range: $query.paidOn) }
        // Free courses have no aidat.
        .task {
            let all = (try? await api.send(ProviderPagesAPI.courses(p, status: nil, sort: .nameAsc, page: 0, size: 100)).items) ?? []
            courses = all.filter { $0.free != true && $0.billingPeriod != nil }
        }
        .refreshable { token += 1 }
        .reloadOnReturn($token)
        .actionAlert(runner)
    }

    private var emptyText: LocalizedStringKey {
        if query.isNarrowed { return "list.noMatch" }
        return query.list == .unpaid ? "dues.noUnpaid" : "dues.noPayments"
    }

    private var emptyAction: (LocalizedStringKey, () -> Void)? {
        query.isNarrowed ? ("search.clearAll", { query.clear(); query.text = "" }) : nil
    }

    private var unpaidRows: some View {
        let api = appModel.api, p = provider.id, q = query
        return IndexedPagedRows(empty: emptyText, action: emptyAction, fetch: { page in
            let answer = try await api.send(DuesProviderEndpoints.status(providerId: p, courseId: q.courseId, q: q.text.isEmpty ? nil : q.text, overdueOnly: true,
                                                                         sort: q.unpaidSort, page: page, size: 30))
            await show(Sum(count: answer.overdueStudentCount, amount: answer.overdueAmount, currency: answer.currency), for: q)
            return PagedResponse(items: answer.items ?? [], page: answer.page, size: answer.size, totalElements: answer.totalElements, totalPages: answer.totalPages)
        }) { row in
            if let course = row.courseId {
                NavigationLink { CourseDuesView(provider: provider, courseId: course) } label: {
                    TitledRow(fullName(row.firstName, row.lastName), row.courseName,
                              [periodText(row.billingPeriod, row.currentPeriodStart, row.currentPeriodEnd), moneyText(row.amount)].filter { !$0.isEmpty }.joined(separator: ", "))
                }
            }
        }
        .id(ListKey(q, token))
    }

    private var paymentRows: some View {
        let api = appModel.api, p = provider.id, q = query
        return PagedRows(empty: emptyText, action: emptyAction, fetch: { page in
            let answer = try await api.send(DuesProviderEndpoints.records(providerId: p, courseId: q.courseId, q: q.text.isEmpty ? nil : q.text, from: q.paidOn?.from,
                                                                          to: q.paidOn?.to, sort: q.paymentSort, page: page, size: 30))
            await show(Sum(count: answer.totalElements, amount: answer.totalAmount, currency: answer.currency), for: q)
            return PagedResponse(items: answer.items ?? [], page: answer.page, size: answer.size, totalElements: answer.totalElements, totalPages: answer.totalPages)
        }) { record in
            if let course = record.courseId {
                NavigationLink { DuesRecordView(provider: provider, courseId: course, record: record) } label: {
                    TitledRow(fullName(record.firstName, record.lastName), record.courseName,
                              "\(periodText(record.billingPeriod, record.periodStart, record.periodEnd, label: record.periodLabel)), \(moneyText(record.amount))") {
                        HStack {
                            Text(verbatim: dayText(record.paidOn)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                            if record.paidLate == true { StatusLabel(text: String(localized: "dues.paidLate"), tone: .bad) }
                        }
                    }
                }
            }
        }
        .id(ListKey(q, token))
    }

    private func show(_ new: Sum, for asked: DuesQuery) {
        if asked == query { sum = new }
    }
}
