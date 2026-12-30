import KursbulKit
import MapKit
import SwiftUI

// Kurum paneli: Öğrenciler (doc 30), Malzeme (doc 34), kurum info edit and logo (docs 15, 25; no cover photo,
// owner decision 2026-12-13), Lokasyonlar edit with stops (doc 15; no photos, owner 2026-12-27), Ekip (doc 15), deleting the kurum
// (doc 15 "Deleting a provider"), creating a kurum and accepting an invitation (doc 15).

/// The kurum's courses for pickers (id and name).
@MainActor
func loadCourseRefs(_ api: APIClient, _ providerId: UUID) async -> [CourseRefResponse] {
    (try? await api.send(FullReadEndpoints.courses(providerId, page: 0, size: 100)).items) ?? []
}

// MARK: Öğrenciler

struct StudentsPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @Environment(PanelPlan.self) private var plan
    @State private var query = StudentsQuery()
    @State private var courses: [CourseRefResponse] = []
    @State private var token = 0
    @State private var adding = false
    @State private var isBlank = false
    @State private var waitingJoins = 0

    var body: some View {
        BlankOr(isBlank: $isBlank, reload: $token) {
            BlankList("students.empty.title", "students.empty.text") {
                Button("students.new", systemImage: "plus") { adding = true }
                joinNote
            }
        } content: { list }
            .pageTitle("kurum.students")
            .sheet(isPresented: $adding, onDismiss: { token += 1 }) {
                NavigationStack { StudentFormView(provider: provider, student: nil) }
            }
            .task(id: token) { waitingJoins = (try? await appModel.api.send(ProviderCourseJoinEndpoints.count(providerId: provider.id)).pending) ?? waitingJoins }
    }

    /// Requests are answered on the Üyeler page of their course.
    @ViewBuilder private var joinNote: some View {
        if waitingJoins > 0 { Text("join.waiting \(waitingJoins)").font(KursbulFont.small) }
    }

    private var list: some View {
        let api = appModel.api
        let p = provider.id
        return KursbulList {
            Section {
                joinNote
                if !plan.hides("ATTENDANCE") {
                    RangeExportButton(title: "att.export", courses: courses,
                                      hasAny: { try await api.send(AttendanceProviderExportEndpoints.count(providerId: p)).sessions > 0 }) { days, course in
                        try await api.send(AttendanceProviderExportEndpoints.export(providerId: p, courseId: course, from: days.from, to: days.to, acknowledgeKvkk: true))
                    }
                }
            }
            Section { StudentRows(provider: provider, query: $query, token: token, isBlank: $isBlank) }
        }
        .studentTools($query, sorts: StudentsQuery.sorts, courses: courses)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button { adding = true } label: { Label("students.new", systemImage: "plus") } }
        }
        .task { if courses.isEmpty { courses = await loadCourseRefs(appModel.api, provider.id) } }
    }
}

/// The students of the kurum, or of one course (`inCourse`).
struct StudentRows: View {
    let provider: ProviderSummary
    var inCourse: UUID?
    @Binding var query: StudentsQuery
    let token: Int
    var isBlank: Binding<Bool>?
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let q = query
        let course = inCourse ?? q.courseId
        PagedRows(empty: q.isNarrowed ? "list.noMatch" : inCourse == nil ? "page.empty" : "students.inCourse.none",
                  action: q.isNarrowed ? ("search.clearAll", { query = StudentsQuery(sort: q.sort) }) : nil, isBlank: q.isNarrowed ? nil : isBlank, fetch: { page in
            try await api.send(StudentEndpoints.list(providerId: p, courseId: course, status: q.status, source: q.source, q: q.text.isEmpty ? nil : q.text,
                                                     sort: q.sort, page: page, size: 30))
        }) { student in
            NavigationLink { StudentPage(provider: provider, studentId: student.id) } label: {
                TitledRow(nameWithAge(fullName(student.firstName, student.lastName), student.age),
                          inCourse == nil ? (student.openCourses ?? []).compactMap(\.name).joined(separator: ", ") : nil, enumText(student.source)) {
                    WrapLayout {
                        if let status = student.status { StatusLabel(text: enumText(status), tone: status == .active ? .good : .neutral) }
                        if student.linkedToAccount { StatusLabel(text: String(localized: "students.inApp"), tone: .neutral) }
                    }
                }
            }
        }
        .id(ListKey(q, token))
    }
}

extension View {
    /// `courses` nil: the page is about one course.
    func studentTools(_ query: Binding<StudentsQuery>, sorts: [StudentListSort], courses: [CourseRefResponse]?) -> some View {
        listTools(isFiltered: query.wrappedValue.isFiltered, clear: { query.wrappedValue.clear() }, sort: query.sort, sorts: sorts) {
            FilterPicker(title: "students.status", selection: query.status, options: [StudentStatus.active, .passive].map { ($0, enumText($0)) })
            if let courses {
                FilterPicker(title: "students.course", all: "stats.allCourses", selection: query.courseId, options: courses.map { ($0.id, $0.name ?? "") })
            }
            FilterPicker(title: "students.source", all: "students.allSources", selection: query.source,
                         options: [StudentSource.application, .manual, .joinCode].map { ($0, enumText($0)) })
        }
        .listSearch(query.text, prompt: "students.search")
    }
}

/// The editable fields of a student (the same in create and update, doc 30).
struct StudentFields: Equatable {
    var firstName = ""
    var lastName = ""
    /// Empty until somebody picks it: today would be a wrong birth date nobody notices.
    var birthDate: LocalDate?
    var gender: APIGender?
    var schoolGrade: Int?
    var guardianFirstName: String?
    var guardianLastName: String?
    var guardianPhone: String?
    var guardianEmail: String?
    var guardianRelationship: GuardianRelationship?
    var studentPhone: String?
    var studentEmail: String?
    var note: String?

    init() {}

    init(_ s: StudentResponse) {
        firstName = s.firstName ?? ""
        lastName = s.lastName ?? ""
        birthDate = s.birthDate
        gender = s.gender
        schoolGrade = s.schoolGrade
        guardianFirstName = s.guardianFirstName
        guardianLastName = s.guardianLastName
        guardianPhone = s.guardianPhone
        guardianEmail = s.guardianEmail
        guardianRelationship = s.guardianRelationship
        studentPhone = s.studentPhone
        studentEmail = s.studentEmail
        note = s.note
    }
}

struct StudentFormView: View {
    let provider: ProviderSummary
    let student: StudentResponse?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var fields = StudentFields()
    /// What the form opened with, to know whether something would be lost.
    @State private var opened = StudentFields()
    @State private var courses: [CourseRow] = []
    @State private var enrolments: [UUID: EnrolRequest] = [:]
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            KursbulSection("join.student") {
                TextField("social.firstName", text: $fields.firstName)
                TextField("social.lastName", text: $fields.lastName)
                OptionalDateRow(title: "social.birthDate", date: $fields.birthDate, start: LocalDate.todayInIstanbul().adding(days: -3650))
                OptionalEnumPicker(title: "filter.gender", selection: $fields.gender)
                LabeledField("filter.grade") { TextField("", text: $fields.schoolGrade.asText).keyboardType(.numberPad) }
                TextField("apply.phone", text: $fields.studentPhone.orEmpty).keyboardType(.phonePad)
                TextField("signIn.email", text: $fields.studentEmail.orEmpty).keyboardType(.emailAddress).textInputAutocapitalization(.never)
            }
            KursbulSection("apply.guardian") {
                TextField("social.firstName", text: $fields.guardianFirstName.orEmpty)
                TextField("social.lastName", text: $fields.guardianLastName.orEmpty)
                TextField("apply.phone", text: $fields.guardianPhone.orEmpty).keyboardType(.phonePad)
                TextField("signIn.email", text: $fields.guardianEmail.orEmpty).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                OptionalEnumPicker(title: "apply.guardianRelationship", selection: $fields.guardianRelationship)
            }
            KursbulSection("dues.note") { TextField("dues.note", text: $fields.note.orEmpty, axis: .vertical) }
            if student == nil {
                if !courses.isEmpty {
                    KursbulSection("students.courses") { ForEach(courses) { courseRows($0) } }
                }
            }
        }
        .pageTitle(student == nil ? "students.new" : "students.edit")
        .asksBeforeClosing(hasChanges: fields != opened || !enrolments.isEmpty)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { if await runner.run({ try await save() }) { dismiss() } } }
                    .disabled(fields.firstName.isEmpty || fields.lastName.isEmpty || fields.birthDate == nil || runner.isBusy)
            }
        }
        .actionAlert(runner)
        .task {
            if let student {
                fields = StudentFields(student)
                opened = fields
            } else if courses.isEmpty {
                let all = (try? await appModel.api.send(ProviderPagesAPI.courses(provider.id, status: nil, sort: .nameAsc, page: 0, size: 100)).items) ?? []
                courses = all.filter { $0.status != .archived }
            }
        }
    }

    /// A chosen course asks for the first day, and whether today's discounted price stays.
    @ViewBuilder private func courseRows(_ course: CourseRow) -> some View {
        Toggle(course.name, isOn: Binding(get: { enrolments[course.id] != nil },
                                          set: { enrolments[course.id] = $0 ? EnrolRequest(courseId: course.id, startDate: .todayInIstanbul()) : nil }))
        if let enrolment = enrolments[course.id] {
            DatePicker("course.start", selection: Binding(get: { (enrolment.startDate ?? .todayInIstanbul()).date }, set: { enrolments[course.id]?.startDate = LocalDate($0, in: .current) }),
                       displayedComponents: .date)
            if course.hasActiveDiscount == true, let price = course.discountedPriceAmount {
                KeepDiscountToggle(price: Decimal(price), isOn: Binding(get: { enrolment.keepDiscountedPrice == true }, set: { enrolments[course.id]?.keepDiscountedPrice = $0 ? true : nil }))
            }
        }
    }

    private func save() async throws {
        let f = fields
        guard let birthDate = f.birthDate else { return }
        if let student {
            _ = try await appModel.api.send(StudentEndpoints.update(providerId: provider.id, studentId: student.id, StudentUpdateRequest(
                version: student.version, firstName: f.firstName, lastName: f.lastName, birthDate: birthDate, gender: f.gender,
                schoolGrade: f.schoolGrade, guardianFirstName: f.guardianFirstName, guardianLastName: f.guardianLastName,
                guardianPhone: f.guardianPhone, guardianEmail: f.guardianEmail, guardianRelationship: f.guardianRelationship,
                studentPhone: f.studentPhone, studentEmail: f.studentEmail, note: f.note)))
        } else {
            _ = try await appModel.api.send(StudentEndpoints.create(providerId: provider.id, StudentCreateRequest(
                firstName: f.firstName, lastName: f.lastName, birthDate: birthDate, gender: f.gender,
                schoolGrade: f.schoolGrade, guardianFirstName: f.guardianFirstName, guardianLastName: f.guardianLastName,
                guardianPhone: f.guardianPhone, guardianEmail: f.guardianEmail, guardianRelationship: f.guardianRelationship,
                studentPhone: f.studentPhone, studentEmail: f.studentEmail, note: f.note,
                courseIds: [], courses: courses.compactMap { enrolments[$0.id] })))
        }
    }
}

struct StudentPage: View {
    let provider: ProviderSummary
    let studentId: UUID
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()
    @State private var token = 0
    @State private var editing: StudentResponse?
    @State private var enrolling = false
    @State private var enrolment: EnrolmentResponse?
    @State private var ending: EnrolmentResponse?

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let id = studentId
        LoadingView(fetch: { try await api.send(StudentEndpoints.get(providerId: p, studentId: id)) }) { student, reload in
            KursbulList {
                Section {
                    VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                        Text(fullName(student.firstName, student.lastName)).font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                        if let status = student.status { StatusLabel(text: enumText(status), tone: status == .active ? .good : .neutral) }
                    }
                    InfoRow(label: "social.birthDate", value: dayText(student.birthDate))
                    InfoRow(label: "filter.gender", value: enumText(student.gender))
                    InfoRow(label: "filter.grade", value: student.schoolGrade.map(String.init))
                    InfoRow(label: "students.phone", value: student.studentPhone)
                    InfoRow(label: "students.email", value: student.studentEmail)
                    InfoRow(label: "students.source", value: enumText(student.source))
                    if student.linkedToAccount { Text("students.linked").foregroundStyle(KursbulColor.muted) }
                }
                if [student.guardianFirstName, student.guardianLastName, student.guardianPhone, student.guardianEmail].contains(where: { $0?.isEmpty == false }) {
                    KursbulSection("apply.guardian") {
                        InfoRow(label: "students.guardianName", value: fullName(student.guardianFirstName, student.guardianLastName))
                        InfoRow(label: "apply.guardianRelationship", value: enumText(student.guardianRelationship))
                        InfoRow(label: "apply.phone", value: student.guardianPhone)
                        InfoRow(label: "signIn.email", value: student.guardianEmail)
                    }
                }
                if let note = student.note, !note.isEmpty { KursbulSection("dues.note") { Text(note) } }
                Section {
                    AsyncButton(student.status == .active ? "students.makePassive" : "students.makeActive", runner: runner) {
                        _ = try await api.send(StudentEndpoints.changeStatus(providerId: p, studentId: id,
                            StudentStatusRequest(status: student.status == .active ? .passive : .active)))
                        await reload()
                    }
                } footer: { if student.status == .active { Text("students.passiveHint") } }
                KursbulSection("students.enrolments") {
                    if (student.enrolments ?? []).isEmpty { Text("students.noEnrolments").foregroundStyle(KursbulColor.muted) }
                    ForEach(student.enrolments ?? []) { enrolment in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(enrolment.courseName ?? "").font(KursbulFont.item)
                            Text("\(dayText(enrolment.startDate)) – \(enrolment.open ? String(localized: "students.open") : dayText(enrolment.endDate))")
                                .font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                            if let amount = enrolment.personalAmount { Text("students.personalAmount \(moneyText(amount))").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                            if enrolment.open {
                                Button("students.editEnrolment") { self.enrolment = enrolment }.buttonStyle(.borderless).compactRow()
                            }
                            if enrolment.open, enrolment.applicationId != nil {
                                Text("students.fromApplication").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                            } else if enrolment.open {
                                Button("students.endEnrolment", role: .destructive) { ending = enrolment }.buttonStyle(.borderless).compactRow()
                            }
                        }
                    }
                    if student.status == .active { Button("students.enrol") { enrolling = true } }
                }
                StudentHistorySections(provider: provider, studentId: id, courses: courses(student)).id(token)
                if student.source == .manual {
                    Section {
                        AsyncButton("students.delete", role: .destructive, confirm: "students.delete.confirm", runner: runner) {
                            _ = try await api.send(StudentEndpoints.delete(providerId: p, studentId: id))
                            dismiss()
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) { Button("action.edit") { editing = student } }
            }
            .sheet(item: $editing, onDismiss: { Task { await reload() } }) { student in
                NavigationStack { StudentFormView(provider: provider, student: student) }
            }
            .sheet(item: $enrolment, onDismiss: { Task { await reload() } }) { enrolment in
                NavigationStack { EnrolmentEditView(provider: provider, studentId: id, enrolment: enrolment) }
            }
            .sheet(item: $ending, onDismiss: { Task { await reload() } }) { enrolment in
                NavigationStack { EndEnrolmentView(provider: provider, studentId: id, enrolment: enrolment) }
            }
            .sheet(isPresented: $enrolling, onDismiss: { Task { await reload() } }) {
                NavigationStack { EnrolView(provider: provider, studentId: id) }
            }
        }
        .pageTitle("kurum.student")
        .reloadOnReturn($token)
        .actionAlert(runner)
    }

    /// Each course once, also when the student came back to it.
    private func courses(_ student: StudentResponse) -> [(value: UUID, name: String)] {
        (student.enrolments ?? []).reduce(into: []) { list, enrolment in
            if let id = enrolment.courseId, !list.contains(where: { $0.value == id }) { list.append((id, enrolment.courseName ?? "")) }
        }
    }
}

/// "Kaydı bitir": the last day, today unless another day is picked.
private struct EndEnrolmentView: View {
    let provider: ProviderSummary
    let studentId: UUID
    let enrolment: EnrolmentResponse
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var endDate = LocalDate.todayInIstanbul()
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                Text(verbatim: enrolment.courseName ?? "").font(KursbulFont.item)
                DatePicker("students.endDate", selection: $endDate.asDate, in: (enrolment.startDate ?? .today).date..., displayedComponents: .date)
                AsyncButton("students.endEnrolment", role: .destructive, runner: runner) {
                    _ = try await appModel.api.send(StudentEndpoints.endEnrolment(providerId: provider.id, studentId: studentId, enrolmentId: enrolment.id, EndEnrolmentRequest(endDate: endDate)))
                    dismiss()
                }
            }
        }
        .pageTitle("students.endEnrolment")
        .toolbar { CloseToolbarItem() }
        .presentationDetents([.medium, .large])
        .actionAlert(runner)
    }
}

private struct EnrolView: View {
    let provider: ProviderSummary
    let studentId: UUID
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var courses: [CourseRow] = []
    @State private var courseId: UUID?
    @State private var startDate = LocalDate.today
    @State private var keepDiscount = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Picker("students.course", selection: $courseId) {
                Text("form.choose").tag(UUID?.none)
                ForEach(courses) { Text($0.name).tag(UUID?.some($0.id)) }
            }
            DatePicker("course.start", selection: $startDate.asDate, displayedComponents: .date)
            if let discounted { KeepDiscountToggle(price: discounted, isOn: $keepDiscount) }
            AsyncButton("students.enrol", prominent: true, runner: runner) {
                guard let courseId else { return }
                _ = try await appModel.api.send(StudentEndpoints.enrol(providerId: provider.id, studentId: studentId,
                    EnrolRequest(courseId: courseId, startDate: startDate, keepDiscountedPrice: discounted != nil && keepDiscount ? true : nil)))
                dismiss()
            }
            .disabled(courseId == nil)
        }
        .pageTitle("students.enrol")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .task {
            let all = (try? await appModel.api.send(ProviderPagesAPI.courses(provider.id, status: nil, sort: .nameAsc, page: 0, size: 100)).items) ?? []
            courses = all.filter { $0.status != .archived }
        }
    }

    /// The chosen course's price while it has a discount.
    private var discounted: Decimal? {
        guard let course = courses.first(where: { $0.id == courseId }), course.hasActiveDiscount == true else { return nil }
        return course.discountedPriceAmount.map { Decimal($0) }
    }
}

/// The start, the first aidat period and the personal price of one enrolment (doc 30; the API replaces all three).
private struct EnrolmentEditView: View {
    let provider: ProviderSummary
    let studentId: UUID
    let enrolment: EnrolmentResponse
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var startDate = LocalDate.today
    @State private var firstDues: LocalDate?
    @State private var amount: Decimal?
    @State private var amountIsReadable = true
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                Text(verbatim: enrolment.courseName ?? "").font(KursbulFont.item)
                DatePicker("course.start", selection: $startDate.asDate, displayedComponents: .date)
            }
            if !enrolment.courseFree {
                Section {
                    Toggle("students.ownFirstDues", isOn: Binding(get: { firstDues != nil }, set: { firstDues = $0 ? startDate.monthStart : nil }))
                    if firstDues != nil { DatePicker("students.firstDues", selection: $firstDues.asDate, displayedComponents: .date) }
                } footer: { Text("students.firstDues.hint") }
                Section {
                    DecimalField("students.personalPrice", amount: $amount, isReadable: $amountIsReadable)
                } footer: {
                    if let price = enrolment.coursePriceAmount { Text("students.personalPrice.hint \(moneyText(price, currency: enrolment.courseCurrency))") }
                }
            }
        }
        .pageTitle("students.editEnrolment")
        .toolbar {
            CloseToolbarItem()
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { if await runner.run({ try await save() }) { dismiss() } } }.disabled(runner.isBusy || !amountIsReadable)
            }
        }
        .actionAlert(runner)
        .onAppear {
            startDate = enrolment.startDate ?? .today
            firstDues = enrolment.firstDuesPeriodStart
            amount = enrolment.personalAmount
        }
    }

    private func save() async throws {
        _ = try await appModel.api.send(StudentEndpoints.updateEnrolment(providerId: provider.id, studentId: studentId, enrolmentId: enrolment.id,
            EnrolmentUpdateRequest(startDate: startDate, firstDuesPeriodStart: firstDues, personalAmount: amount)))
    }
}

// MARK: Malzeme

struct EquipmentPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var query = EquipmentQuery()
    @State private var items: [EquipmentItemResponse] = []
    @State private var token = 0
    @State private var adding = false
    @State private var runner = ActionRunner()
    @State private var isBlank = false
    @State private var overdue = 0
    @State private var acting: RowAction?

    /// Ver and Adet artır, straight from a row.
    private struct RowAction: Identifiable {
        let item: EquipmentItemResponse
        let sheet: EquipmentItemPage.EquipmentSheet
        var id: String { "\(item.id)\(sheet.id)" }
    }

    var body: some View {
        BlankOr(isBlank: $isBlank, reload: $token) {
            BlankList("equip.empty.title") {
                Button("equip.new", systemImage: "plus") { adding = true }
                importLink
            }
        } content: { list }
            .pageTitle("kurum.equipment")
            .sheet(isPresented: $adding, onDismiss: { token += 1 }) { NavigationStack { NewEquipmentView(provider: provider) } }
            .sheet(item: $acting, onDismiss: { token += 1 }) { action in
                NavigationStack { EquipmentActionView(provider: provider, itemId: action.item.id, action: action.sheet) }
            }
            .task(id: token) { overdue = (try? await appModel.api.send(EquipmentLoanEndpoints.overdue(providerId: provider.id, page: 0, size: 1)).totalElements) ?? overdue }
            .actionAlert(runner)
    }

    private var importLink: some View {
        NavigationLink { EquipmentImportView(provider: provider) } label: { Label("equip.import", systemImage: "square.and.arrow.up") }
    }

    private var list: some View {
        let api = appModel.api
        let p = provider.id
        return KursbulList {
            Section {
                Picker("equip.lists", selection: $query.list) {
                    Text("equip.items").tag(EquipmentQuery.List.items)
                    Text("equip.loans").tag(EquipmentQuery.List.loans)
                }
                .pickerStyle(.segmented)
                .listSwitch()
            }
            .listSectionSpacing(.compact)
            if overdue > 0 {
                Section {
                    NavigationLink { OverdueLoansPage(provider: provider) } label: {
                        LabeledContent("equip.overdue") { Text(verbatim: overdue.formatted(.number.locale(.app))).foregroundStyle(KursbulColor.error) }
                    }
                }
            }
            Section { if query.list == .items { itemRows } else { loanRows } }
            Section {
                importLink
                KvkkExportButton(title: "equip.export", runner: runner) {
                    try await api.send(EquipmentExportEndpoints.export(providerId: p, acknowledgeKvkk: true))
                }
            }
        }
        .listSearch($query.text, prompt: query.list == .items ? "equip.search" : "equip.searchLoans")
        .toolbar {
            if query.list == .loans {
                ToolbarItem(placement: .topBarLeading) {
                    ListFilterMenu(isFiltered: query.isFiltered, clear: { query.clear() }) {
                        FilterPicker(title: "equip.item", all: "equip.allItems", selection: $query.itemId, options: items.map { ($0.id, $0.name ?? "") })
                        Picker("equip.condition", selection: $query.loanStatus) {
                            ForEach(EquipmentQuery.LoanStatus.allCases, id: \.self) { Text(verbatim: catalogText("equip.loanStatus.\($0.rawValue)", fallback: $0.rawValue)).tag($0) }
                        }
                    }
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                if query.list == .items {
                    ListSortMenu(sort: $query.itemSort, sorts: EquipmentQuery.itemSorts)
                } else {
                    ListSortMenu(sort: $query.loanSort, sorts: EquipmentQuery.loanSorts)
                }
            }
            ToolbarItem(placement: .primaryAction) { Button { adding = true } label: { Label("equip.new", systemImage: "plus") } }
        }
        .task(id: token) { items = (try? await api.send(EquipmentEndpoints.list(providerId: p, sort: .nameAsc, page: 0, size: 100)).items) ?? items }
    }

    private var search: String? { query.text.isEmpty ? nil : query.text }

    private var itemRows: some View {
        let api = appModel.api, p = provider.id, q = search, sort = query.itemSort
        return PagedRows(empty: q == nil ? "page.empty" : "list.noMatch", action: q == nil ? nil : ("search.clearAll", { query.text = "" }),
                         isBlank: q == nil ? $isBlank : nil, fetch: { page in
            try await api.send(EquipmentEndpoints.list(providerId: p, q: q, sort: sort, page: page, size: 30))
        }) { item in
            NavigationLink { EquipmentItemPage(provider: provider, itemId: item.id) } label: {
                HStack {
                    TitledRow(item.name ?? "", String(localized: "equip.counts \(item.availableQuantity) \(item.outQuantity) \(item.totalQuantity)"))
                    Spacer(minLength: 0)
                    // VoiceOver takes the row and a menu in it as one button; it gets the menu as actions of the row instead.
                    Menu { itemActions(item) } label: {
                        Image(systemName: "ellipsis.circle").imageScale(.large).foregroundStyle(KursbulColor.primary).frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
                    }
                    .accessibilityHidden(true)
                }
            }
            .accessibilityActions { itemActions(item) }
        }
        .id(ListKey(query, token))
    }

    @ViewBuilder private func itemActions(_ item: EquipmentItemResponse) -> some View {
        if item.availableQuantity > 0 { Button("equip.give", systemImage: "arrow.up.right") { acting = RowAction(item: item, sheet: .give(item)) } }
        // The rows of this item under Verilenler each have Geri al.
        if item.outQuantity > 0 { Button("equip.takeBack", systemImage: "arrow.down.left") { query.list = .loans; query.clear(); query.itemId = item.id } }
        Button("equip.increase", systemImage: "plus") { acting = RowAction(item: item, sheet: .increase(item)) }
    }

    private var loanRows: some View {
        let api = appModel.api, p = provider.id, q = search, chosen = query
        return PagedRows(empty: chosen.isNarrowed ? "list.noMatch" : "equip.noLoans",
                         action: chosen.isNarrowed ? ("search.clearAll", { query.clear(); query.text = "" }) : nil, fetch: { page in
            try await api.send(EquipmentLoanEndpoints.allLoans(providerId: p, itemId: chosen.itemId, q: q, status: chosen.apiLoanStatus,
                                                               overdueOnly: chosen.loanStatus == .late, sort: chosen.loanSort, page: page, size: 30))
        }) { loan in
            LoanRow(provider: provider, loan: loan, names: .both) { token += 1 }
        }
        .id(ListKey(query, token))
    }
}

private struct NewEquipmentView: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var request = EquipmentCreateRequest(name: "", quantity: 0)
    @State private var quantity: Int?
    @State private var runner = ActionRunner()
    /// The item that already has this name.
    @State private var existing: EquipmentItemResponse?
    @State private var increases = false

    var body: some View {
        KursbulForm {
            TextField("equip.name", text: $request.name)
            if let existing {
                Text("equip.exists \(existing.name ?? "") \(existing.totalQuantity)").font(KursbulFont.small).foregroundStyle(KursbulColor.error)
                Button("equip.increase") { increases = true }
            }
            LabeledField("equip.pieces") { TextField("", text: $quantity.asText).keyboardType(.numberPad) }
            TextField("dues.note", text: $request.note.orEmpty)
            AsyncButton("action.save", prominent: true, runner: runner) {
                request.quantity = quantity ?? 0
                do {
                    _ = try await appModel.api.send(EquipmentEndpoints.create(providerId: provider.id, request))
                    dismiss()
                } catch let error as APIError where error.code?.rawValue == "EQUIPMENT_ALREADY_EXISTS" {
                    existing = try await find(request.name)
                    if existing == nil { throw error }
                }
            }
            .disabled(request.name.isEmpty || !(1...EquipmentRules.mostPieces).contains(quantity ?? 0))
        }
        .pageTitle("equip.new")
        .toolbar { CloseToolbarItem() }
        .onChange(of: request.name) { existing = nil }
        .sheet(isPresented: $increases, onDismiss: { dismiss() }) {
            if let existing { NavigationStack { EquipmentActionView(provider: provider, itemId: existing.id, action: .increase(existing), typed: quantity) } }
        }
        .actionAlert(runner)
    }

    private func find(_ name: String) async throws -> EquipmentItemResponse? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let turkish = Locale(identifier: "tr_TR")
        return try await appModel.api.send(EquipmentEndpoints.list(providerId: provider.id, q: wanted, page: 0, size: 100)).items
            .first { ($0.name ?? "").compare(wanted, options: .caseInsensitive, locale: turkish) == .orderedSame }
    }
}

struct EquipmentItemPage: View {
    let provider: ProviderSummary
    let itemId: UUID
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()
    @State private var sheet: EquipmentSheet?

    enum EquipmentSheet: Identifiable {
        case edit(EquipmentItemResponse), increase(EquipmentItemResponse), adjust(EquipmentItemResponse), give(EquipmentItemResponse), giveCourse(EquipmentItemResponse)
        var id: String {
            switch self {
            case .edit: "edit"
            case .increase: "increase"
            case .adjust: "adjust"
            case .give: "give"
            case .giveCourse: "giveCourse"
            }
        }
    }

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let id = itemId
        LoadingView(fetch: { try await api.send(EquipmentEndpoints.get(providerId: p, itemId: id)) }) { item, reload in
            KursbulList {
                Section {
                    Text(item.name ?? "").font(KursbulFont.section)
                    if let note = item.note { Text(note) }
                    ValueRow(label: "equip.available", value: "\(item.availableQuantity)")
                    ValueRow(label: "equip.out", value: "\(item.outQuantity)")
                    ValueRow(label: "equip.total", value: "\(item.totalQuantity)")
                }
                Section {
                    if item.availableQuantity > 0 {
                        FilledButton("equip.give") { sheet = .give(item) }
                        Button("equip.giveCourse") { sheet = .giveCourse(item) }
                    }
                    Button("equip.increase") { sheet = .increase(item) }
                    Button("equip.adjust") { sheet = .adjust(item) }
                }
                KursbulSection("equip.loans") {
                    PagedRows(fetch: { page in try await api.send(EquipmentLoanEndpoints.itemLoans(providerId: p, itemId: id, status: .open, page: page, size: 30)) }) { loan in
                        LoanRow(provider: provider, loan: loan, names: .student) { await reload() }
                    }
                }
                KursbulSection("equip.history") {
                    PagedRows(fetch: { page in try await api.send(EquipmentEndpoints.history(providerId: p, itemId: id, page: page, size: 20)) }) { entry in
                        TitledRow(entry.type == "LOAN" ? fullName(entry.firstName, entry.lastName) : enumText(entry.reason),
                                  entry.type == "LOAN" ? "\(entry.quantity ?? 0)" : "\(entry.delta ?? 0) → \(entry.totalAfter ?? 0)",
                                  "\(dateTimeText(entry.at) ?? ""), \(entry.byName ?? "")")
                    }
                }
                // An item that was ever given to a student stays (doc 34).
                ResourceSection(fetch: { try await api.send(EquipmentLoanEndpoints.itemLoans(providerId: p, itemId: id, status: .all, page: 0, size: 1)).totalElements }) { loans in
                    Section {
                        if loans > 0 || item.outQuantity > 0 {
                            Text("equip.cannotDelete").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                        } else {
                            AsyncButton("action.delete", role: .destructive, confirm: "equip.delete.confirm", runner: runner) {
                                _ = try await api.send(EquipmentEndpoints.delete(providerId: p, itemId: id))
                                dismiss()
                            }
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) { Button("action.edit") { sheet = .edit(item) } }
            }
            .sheet(item: $sheet, onDismiss: { Task { await reload() } }) { which in
                NavigationStack { EquipmentActionView(provider: provider, itemId: id, action: which) }
            }
        }
        .pageTitle("kurum.equipment")
        .actionAlert(runner)
    }
}

struct LoanRow: View {
    let provider: ProviderSummary
    let loan: EquipmentLoanResponse
    let names: Names
    let reload: () async -> Void
    @State private var takesBack = false

    /// The page already says the other one.
    enum Names { case student, item, both }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if names != .item { Text(fullName(loan.firstName, loan.lastName)).font(KursbulFont.item) }
            if names != .student { Text(verbatim: loan.itemName ?? "").font(names == .item ? KursbulFont.item : KursbulFont.body) }
            if loan.returnable {
                Text("equip.outstanding \(loan.outstandingQuantity) \(loan.quantity)")
            } else {
                Text("equip.quantity \(loan.quantity)")
                Text("equip.notReturnable").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
            }
            if loan.overdue { StatusLabel(text: String(localized: "equip.late"), tone: .bad) }
            if let given = loan.givenOn { Text("equip.givenOn \(dayText(given))").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
            if let back = loan.expectedBackOn { Text("equip.expectedBack \(dayText(back))").font(KursbulFont.small).foregroundStyle(loan.overdue ? KursbulColor.error : KursbulColor.muted) }
            if let back = loan.returnedOn { Text("equip.returnedOnDay \(dayText(back))").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
            if loan.returnable && loan.outstandingQuantity > 0, let itemId = loan.itemId {
                Button("equip.takeBack") { takesBack = true }
                    .buttonStyle(.borderless)
                    .frame(minHeight: KursbulSpacing.tapTarget)
                    .sheet(isPresented: $takesBack) {
                        NavigationStack { TakeBackView(provider: provider, itemId: itemId, loan: loan, reload: reload) }
                    }
            }
        }
    }
}

/// Geri al: how many, in which condition and on which day (web panel-equipment.md section 6).
private struct TakeBackView: View {
    let provider: ProviderSummary
    let itemId: UUID
    let loan: EquipmentLoanResponse
    let reload: () async -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var quantity = 1
    @State private var condition: ReturnCondition?
    @State private var returnedOn = LocalDate.today
    /// Of the item, for "Yeni toplam".
    @State private var total: Int?
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                TitledRow(fullName(loan.firstName, loan.lastName), loan.itemName)
                Stepper("equip.quantity \(quantity)", value: $quantity, in: 1...max(1, loan.outstandingQuantity))
                Picker("equip.condition", selection: $condition) {
                    Text("form.choose").tag(ReturnCondition?.none)
                    ForEach([ReturnCondition.saglam, .hasarli, .kayip], id: \.self) { Text(verbatim: enumText($0)).tag(ReturnCondition?.some($0)) }
                }
                if condition == .hasarli || condition == .kayip, let total { ValueRow(label: "equip.newTotal", value: "\(total - quantity)") }
                DatePicker("equip.returnedOn", selection: $returnedOn.asDate, in: (loan.givenOn ?? .today).date...LocalDate.today.date, displayedComponents: .date)
                AsyncButton("action.save", prominent: true, runner: runner) {
                    guard let condition else { return }
                    _ = try await appModel.api.send(EquipmentLoanEndpoints.takeBack(providerId: provider.id, itemId: itemId, loanId: loan.id,
                        EquipmentReturnRequest(quantity: quantity, condition: condition, returnedOn: returnedOn)))
                    dismiss()
                    await reload()
                }
                .disabled(condition == nil)
            } footer: { if condition == .hasarli || condition == .kayip { Text("equip.leavesTotal") } }
        }
        .pageTitle("equip.takeBack")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .onAppear { quantity = max(1, loan.outstandingQuantity) }
        .task { total = try? await appModel.api.send(EquipmentEndpoints.get(providerId: provider.id, itemId: itemId)).totalQuantity }
    }
}

private struct EquipmentActionView: View {
    let provider: ProviderSummary
    let itemId: UUID
    let action: EquipmentItemPage.EquipmentSheet
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()
    /// Pieces for each student of a course.
    @State private var quantity = 1
    /// Pieces for each chosen student.
    @State private var pieces: [UUID: Int] = [:]
    @State var typed: Int?
    @State private var reason: AdjustmentReason?
    @State private var note: String?
    @State private var name = ""
    @State private var returnable: Bool?
    @State private var givenOn = LocalDate.today
    @State private var expectedBack: LocalDate?
    @State private var students: [StudentSummaryResponse] = []
    @State private var chosen: [StudentSummaryResponse] = []
    @State private var search = ""
    @State private var courses: [CourseRefResponse] = []
    @State private var courseId: UUID?

    var body: some View {
        KursbulForm {
            switch action {
            case .edit(let item):
                TextField("equip.name", text: $name)
                TextField("dues.note", text: $note.orEmpty)
                AsyncButton("action.save", prominent: true, runner: runner) {
                    _ = try await api.send(EquipmentEndpoints.update(providerId: p, itemId: itemId,
                        EquipmentUpdateRequest(version: item.version ?? 0, name: name, note: note)))
                    dismiss()
                }
                .onAppear { name = item.name ?? ""; note = item.note }
            case .increase(let item):
                LabeledField("equip.howManyMore") { TextField("", text: $typed.asText).keyboardType(.numberPad) }
                if let typed, typed > 0 { ValueRow(label: "equip.newTotal", value: "\(item.totalQuantity + typed)") }
                TextField("dues.note", text: $note.orEmpty)
                AsyncButton("equip.increase", prominent: true, runner: runner) {
                    _ = try await api.send(EquipmentEndpoints.increase(providerId: p, itemId: itemId, EquipmentIncreaseRequest(quantity: typed ?? 0, note: note)))
                    dismiss()
                }
                .disabled(typed.map { $0 < 1 || item.totalQuantity + $0 > EquipmentRules.mostPieces } ?? true)
            case .adjust(let item):
                let delta = EquipmentRules.delta(reason, typed: typed, total: item.totalQuantity, out: item.outQuantity)
                Picker("equip.reason", selection: $reason) {
                    Text("form.choose").tag(AdjustmentReason?.none)
                    ForEach(EquipmentRules.reasons, id: \.self) { Text(enumText($0)).tag(AdjustmentReason?.some($0)) }
                }
                if let reason {
                    LabeledField(reason == .countCorrection ? "equip.correctTotal" : "equip.howManyFewer") { TextField("", text: $typed.asText).keyboardType(.numberPad) }
                }
                if let delta { ValueRow(label: "equip.newTotal", value: "\(item.totalQuantity + delta)") }
                if EquipmentRules.isBelowOut(reason, typed: typed, total: item.totalQuantity, out: item.outQuantity) {
                    Text("equip.belowOut \(item.outQuantity)").font(KursbulFont.small).foregroundStyle(KursbulColor.error)
                }
                TextField("dues.note", text: $note.orEmpty)
                AsyncButton("equip.adjust", prominent: true, runner: runner) {
                    guard let delta, let reason else { return }
                    _ = try await api.send(EquipmentEndpoints.adjust(providerId: p, itemId: itemId, EquipmentAdjustRequest(delta: delta, reason: reason, note: note)))
                    dismiss()
                }
                .disabled(delta == nil)
            case .give(let item):
                giveOptions(item)
                KursbulSection("equip.students") {
                    TextField("students.search", text: $search).autocorrectionDisabled()
                    // Who is chosen stays on top, whatever is searched next.
                    ForEach(chosen + students.filter { found in !chosen.contains { $0.id == found.id } }) { student in
                        Toggle(fullName(student.firstName, student.lastName), isOn: Binding(
                            get: { chosen.contains { $0.id == student.id } },
                            set: { if $0 { chosen.append(student) } else { chosen.removeAll { $0.id == student.id } } }))
                        if chosen.contains(where: { $0.id == student.id }) {
                            Stepper("equip.quantity \(pieces[student.id] ?? 1)", value: Binding(get: { pieces[student.id] ?? 1 }, set: { pieces[student.id] = $0 }), in: 1...max(1, item.availableQuantity))
                        }
                    }
                }
                let sum = chosen.reduce(0) { $0 + (pieces[$1.id] ?? 1) }
                if returnable == false, sum > 0, sum <= item.availableQuantity { ValueRow(label: "equip.newTotal", value: "\(item.totalQuantity - sum)") }
                if sum > item.availableQuantity { Text("equip.notEnough \(item.availableQuantity) \(sum)").font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
                AsyncButton("equip.give", prominent: true, runner: runner) {
                    guard let returnable else { return }
                    _ = try await api.send(EquipmentLoanEndpoints.give(providerId: p, itemId: itemId, EquipmentGiveRequest(
                        returnable: returnable, givenOn: givenOn, expectedBackOn: returnable ? expectedBack : nil, note: note,
                        students: chosen.map { EquipmentLoanStudentRequest(studentId: $0.id, quantity: pieces[$0.id] ?? 1) })))
                    dismiss()
                }
                .disabled(chosen.isEmpty || returnable == nil || sum > item.availableQuantity)
            case .giveCourse(let item):
                Picker("students.course", selection: $courseId) {
                    Text("form.choose").tag(UUID?.none)
                    ForEach(courses) { Text($0.name ?? "").tag(UUID?.some($0.id)) }
                }
                Stepper("equip.quantityEach \(quantity)", value: $quantity, in: 1...max(1, item.availableQuantity))
                giveOptions(item)
                AsyncButton("equip.giveCourse", prominent: true, runner: runner) {
                    guard let courseId, let returnable else { return }
                    _ = try await api.send(EquipmentLoanEndpoints.giveToCourse(providerId: p, itemId: itemId, EquipmentGiveCourseRequest(
                        courseId: courseId, quantity: quantity, returnable: returnable, givenOn: givenOn,
                        expectedBackOn: returnable ? expectedBack : nil, note: note)))
                    dismiss()
                }
                .disabled(courseId == nil || returnable == nil)
            }
        }
        .pageTitle("kurum.equipment")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .task(id: search) {
            guard case .give = action else { return }
            if !search.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
            // The API sends at most 100 at once; the search finds the rest.
            guard !Task.isCancelled, let found = try? await api.send(StudentEndpoints.list(providerId: p, status: .active, q: search.isEmpty ? nil : search, size: 100)).items
            else { return }
            students = found
        }
        .task {
            switch action {
            case .giveCourse:
                courses = await loadCourseRefs(api, p)
            default: break
            }
        }
    }

    private var api: APIClient { appModel.api }
    private var p: UUID { provider.id }

    @ViewBuilder private func giveOptions(_ item: EquipmentItemResponse) -> some View {
        ValueRow(label: "equip.available", value: "\(item.availableQuantity)")
        Picker("equip.returnType", selection: $returnable) {
            Text("form.choose").tag(Bool?.none)
            Text("equip.returnable").tag(Bool?.some(true))
            Text("equip.notReturnable").tag(Bool?.some(false))
        }
        DatePicker("equip.givenDay", selection: $givenOn.asDate, in: ...LocalDate.today.date, displayedComponents: .date)
        if returnable == true {
            Toggle("equip.hasExpectedBack", isOn: Binding(get: { expectedBack != nil }, set: { expectedBack = $0 ? .today : nil }))
            if expectedBack != nil {
                DatePicker("equip.expectedBackOn", selection: $expectedBack.asDate, in: Date()..., displayedComponents: .date)
            }
        }
        TextField("dues.note", text: $note.orEmpty)
    }
}

/// Excel / CSV upload: template, check, confirm (doc 34 section 4).
private struct EquipmentImportView: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()
    @State private var check: EquipmentCheckResponse?
    @State private var result: EquipmentConfirmResponse?

    private var lang: String { !Locale.app.isTurkish ? "en" : "tr" }

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let lang = self.lang
        KursbulForm {
            Section {
                DownloadButton(title: "equip.template", runner: runner) {
                    try await api.send(EquipmentImportTemplateEndpoint.template(providerId: p, lang: lang))
                }
                FileUploadButton(title: "equip.upload", runner: runner) { file in
                    check = try await api.send(EquipmentImportEndpoints.check(providerId: p, file: file, lang: lang))
                    result = nil
                }
            } footer: { Text("equip.import.footer") }
            if let check {
                KursbulSection("equip.check \(check.rowCount)") {
                    ForEach(Array((check.rows ?? []).enumerated()), id: \.offset) { _, row in
                        VStack(alignment: .leading) {
                            Text("\(row.line). \(row.name ?? "")").font(KursbulFont.item)
                            Text("\(enumText(row.status)) · \(row.quantity ?? 0)")
                            if let message = row.message { Text(message).font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
                        }
                    }
                    if let token = check.checkToken {
                        AsyncButton("equip.confirm", prominent: true, runner: runner) {
                            let rows = (check.rows ?? []).filter { $0.status != .error }.map {
                                EquipmentConfirmRequestRow(line: $0.line, name: $0.name ?? "", quantity: $0.quantity ?? 0, note: $0.note, skip: $0.skipped)
                            }
                            result = try await api.send(EquipmentImportEndpoints.confirm(providerId: p, EquipmentConfirmRequest(checkToken: token, rows: rows), lang: lang))
                            self.check = nil
                        }
                    }
                }
            }
            if let result {
                KursbulSection("equip.imported") {
                    ValueRow(label: "equip.created", value: "\(result.createdCount)")
                    ValueRow(label: "equip.increased", value: "\(result.increasedCount)")
                    ValueRow(label: "equip.skipped", value: "\(result.skippedCount)")
                }
            }
        }
        .pageTitle("equip.import")
        .actionAlert(runner)
    }
}

/// The template in xlsx (the generated wrapper's `format` parameter defaults on the server).
private enum EquipmentImportTemplateEndpoint {
    static func template(providerId: UUID, lang: String) -> Endpoint<DownloadedFile> {
        EquipmentImportEndpoints.template(providerId: providerId, format: "xlsx", lang: lang)
    }
}

// MARK: Kurum info

/// No kurum yet: create one or accept an invitation (doc 15: the token comes in the email).
struct NoProviderActions: View {
    let reload: () async -> Void
    @Environment(AppModel.self) private var appModel
    @State private var creating = false
    @State private var token = ""
    @State private var runner = ActionRunner()

    var body: some View {
        Section {
            FilledButton("provider.create") { creating = true }
        }
        Section {
            TextField("invite.token", text: $token).textInputAutocapitalization(.never).autocorrectionDisabled()
            AsyncButton("invite.accept", runner: runner) {
                _ = try await appModel.api.send(ProviderInvitationEndpoints.accept(AcceptInvitationRequest(token: token.trimmingCharacters(in: .whitespaces))))
                await reload()
            }
            .disabled(token.count < 10)
        } header: { SectionHeading("invite.title") } footer: { Text("invite.footer") }
        .actionAlert(runner)
        .sheet(isPresented: $creating) {
            NavigationStack { ProviderFormView(provider: nil, onCreated: reload) }
        }
    }
}

// MARK: Lokasyonlar

struct LocationFormView: View {
    let provider: ProviderSummary
    let locationId: UUID?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var form = LocationRequest(districtId: 0, neighborhoodId: 0,
                                              accessibility: Dictionary(uniqueKeysWithValues: LocationFormView.features.map { ($0, false) }))
    @State private var cityId: Int?
    @State private var cities: [City] = []
    @State private var districts: [DistrictResponse] = []
    @State private var neighborhoods: [NeighborhoodResponse] = []
    @State private var picksPin = false
    @State private var location: LocationResponse?
    @State private var runner = ActionRunner()
    @State private var newStop = TransitStopRequest(stopName: "", mode: .bus, lineRefs: [])
    @State private var loaded = false
    /// What the form opened with, to know whether something would be lost.
    @State private var opened: LocationRequest?
    /// A new location once it is saved: the page stays open for its stops.
    @State private var createdId: UUID?
    @State private var suggests = false

    private var savedId: UUID? { locationId ?? createdId }
    private var hasChanges: Bool { opened.map { $0 != form } ?? false }

    /// Every feature must be answered true or false (doc 15).
    static let features = AccessibilityFeature.allCases.filter { $0 != .unknown }.map(\.rawValue)

    private var pin: CLLocationCoordinate2D? {
        guard let latitude = form.latitude, let longitude = form.longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    private var districtCentre: CLLocationCoordinate2D? {
        districts.first { $0.id == form.districtId }?.centroid.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
    }

    private var geocodeRequest: GeocodeRequest? {
        guard form.neighborhoodId != 0, let address = form.addressLine, !address.isEmpty else { return nil }
        return GeocodeRequest(addressLine: address, neighborhoodId: form.neighborhoodId)
    }

    var body: some View {
        KursbulForm {
            KursbulSection("loc.address") {
                TextField("loc.label", text: $form.label.orEmpty)
                // Another city or district empties what was chosen inside the old one.
                Picker("filter.city", selection: Binding(get: { cityId }, set: { if $0 != cityId { cityId = $0; form.districtId = 0; form.neighborhoodId = 0 } })) {
                    Text("form.choose").tag(Int?.none)
                    ForEach(cities) { Text($0.name).tag(Int?.some($0.id)) }
                }
                Picker("filter.district", selection: Binding(get: { form.districtId }, set: { if $0 != form.districtId { form.districtId = $0; form.neighborhoodId = 0 } })) {
                    Text("form.choose").tag(0)
                    ForEach(districts, id: \.id) { Text($0.name ?? "").tag($0.id ?? 0) }
                }
                Picker("loc.neighborhood", selection: $form.neighborhoodId) {
                    Text("form.choose").tag(0)
                    ForEach(neighborhoods, id: \.id) { Text($0.name ?? "").tag($0.id ?? 0) }
                }
                TextField("course.address", text: $form.addressLine.orEmpty)
                Toggle("loc.showExact", isOn: $form.showExactAddress.orFalse).disabled(pin == nil)
                Toggle("loc.primary", isOn: $form.primary.orFalse)
            }
            KursbulSection("search.map") {
                if let pin { VenueMap(points: [VenuePoint(latitude: pin.latitude, longitude: pin.longitude, name: form.label ?? "")]) }
                Button(pin == nil ? "loc.pick" : "loc.movePin", systemImage: "mappin.and.ellipse") { picksPin = true }
                    .disabled(form.districtId == 0)
                    .foregroundStyle(form.districtId == 0 ? KursbulColor.muted : KursbulColor.action)
                if pin != nil {
                    Button("loc.removePin", role: .destructive) { form.latitude = nil; form.longitude = nil; form.showExactAddress = false }
                }
            }
            KursbulSection("course.accessibility") {
                ForEach(Self.features, id: \.self) { key in
                    Toggle(enumText(AccessibilityFeature(rawValue: key)), isOn: Binding(
                        get: { form.accessibility?[key] ?? false }, set: { form.accessibility?[key] = $0 }))
                }
                TextField("loc.otherAccessibility", text: $form.otherAccessibilityText.orEmpty)
            }
            if let location {
                KursbulSection("loc.stops") {
                    if createdId != nil { Text("loc.created").foregroundStyle(KursbulColor.success) }
                    if location.hasCoordinates {
                        Button("loc.stops.suggest", systemImage: "tram") { suggests = true }
                    } else {
                        Text("loc.stops.needsPin").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                    }
                    ForEach(location.transitStops ?? []) { stop in
                        HStack {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(enumText(stop.mode)): \(stop.stopName ?? "")")
                                if let metres = stop.distanceM { Text("map.metres \(metres)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                            }
                            Spacer()
                            AsyncButton("action.delete", role: .destructive, runner: runner) {
                                _ = try await appModel.api.send(LocationEndpoints.deleteStop(providerId: provider.id, locationId: location.id, stopId: stop.id))
                                await reloadLocation()
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    TextField("loc.stopName", text: $newStop.stopName)
                    EnumPicker(title: "loc.stopMode", selection: $newStop.mode)
                    AsyncButton("loc.addStop", runner: runner) {
                        _ = try await appModel.api.send(LocationEndpoints.addStop(providerId: provider.id, locationId: location.id, newStop))
                        newStop = TransitStopRequest(stopName: "", mode: .bus, lineRefs: [])
                        await reloadLocation()
                    }
                    .disabled(newStop.stopName.isEmpty)
                }
                Section {
                    AsyncButton("loc.delete", role: .destructive, confirm: "loc.delete.confirm", runner: runner) {
                        _ = try await appModel.api.send(LocationEndpoints.delete(providerId: provider.id, locationId: location.id))
                        dismiss()
                    }
                }
            }
        }
        .pageTitle(savedId == nil ? "loc.new" : "loc.edit")
        .asksBeforeLeaving(hasChanges: hasChanges)
        .sheet(isPresented: $suggests) {
            if let location { NavigationStack { StopSuggestionsView(provider: provider, location: location) { await reloadLocation() } } }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { await saveAndGoOn() } }
                    .disabled(form.districtId == 0 || form.neighborhoodId == 0 || runner.isBusy)
            }
        }
        .actionAlert(runner)
        .sheet(isPresented: $picksPin) {
            PinPicker(provider: provider, start: pin, district: districtCentre, address: geocodeRequest) {
                form.latitude = $0.latitude
                form.longitude = $0.longitude
            }
        }
        .task { await load() }
        .task(id: cityId) {
            guard let cityId else { districts = []; return }
            districts = (try? await appModel.api.send(ReferenceDataEndpoints.districts(cityId: cityId))) ?? []
        }
        .task(id: form.districtId) {
            guard form.districtId != 0 else { neighborhoods = []; return }
            neighborhoods = (try? await appModel.api.send(ReferenceDataEndpoints.neighborhoods(districtId: form.districtId))) ?? []
        }
    }

    private func load() async {
        guard !loaded else { return }
        loaded = true
        cities = (try? await appModel.api.send(ReferenceAPI.cities())) ?? []
        if savedId != nil { await reloadLocation(fillForm: true) } else { opened = form }
    }

    /// A new location with a pin stays on screen, so its stops can be chosen at once.
    private func saveAndGoOn() async {
        let isNew = savedId == nil
        guard await runner.run({ try await save() }) else { return }
        opened = form
        if isNew, pin != nil { await reloadLocation(fillForm: true) }
        if !isNew || location == nil { dismiss() }
    }

    private func reloadLocation(fillForm: Bool = false) async {
        guard let savedId, let l = try? await appModel.api.send(LocationEndpoints.get(providerId: provider.id, locationId: savedId)) else { return }
        location = l
        guard fillForm else { return }
        cityId = l.cityId
        var answers = Dictionary(uniqueKeysWithValues: Self.features.map { ($0, false) })
        for (key, value) in l.accessibility ?? [:] { answers[key] = value }
        form = LocationRequest(version: l.version, label: l.label, addressLine: l.addressLine, districtId: l.districtId,
                               neighborhoodId: l.neighborhoodId ?? 0,
                               // Without a pin the API answers the centre of the district; sending it back would make it a pin.
                               latitude: l.hasCoordinates ? l.latitude : nil, longitude: l.hasCoordinates ? l.longitude : nil,
                               showExactAddress: l.showExactAddress, primary: l.primary, accessibility: answers,
                               otherAccessibilityText: l.otherAccessibilityText)
        opened = form
    }

    private func save() async throws {
        if let savedId {
            var request = form
            request.version = location?.version ?? form.version
            _ = try await appModel.api.send(LocationEndpoints.update(providerId: provider.id, locationId: savedId, request))
        } else {
            createdId = try await appModel.api.send(LocationEndpoints.create(providerId: provider.id, form)).id
        }
    }
}

/// "Durak öner": the stops around the saved pin, from OpenStreetMap. Only the ticked ones are saved.
private struct StopSuggestionsView: View {
    let provider: ProviderSummary
    let location: LocationResponse
    let saved: () async -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()
    @State private var chosen: Set<String> = []
    @State private var added: Set<String> = []

    var body: some View {
        let have = Set((location.transitStops ?? []).map { NearbyStopRules.key($0.stopName ?? "", $0.mode ?? .unknown) }).union(added)
        let latitude = location.latitude ?? 0, longitude = location.longitude ?? 0
        LoadingView(fetch: { try await NearbyStopsClient(transport: URLSessionTransport.makeDefault()).stops(latitude: latitude, longitude: longitude) }) { stops, _ in
            KursbulList {
                if stops.isEmpty {
                    Text("loc.stops.none").foregroundStyle(KursbulColor.muted)
                } else {
                    Section {
                        ForEach(stops) { row($0, isSaved: have.contains($0.id)) }
                    } footer: {
                        VStack(alignment: .leading) {
                            Text("loc.stops.hint")
                            TransitCredit(isShown: true)
                        }
                    }
                }
            }
            .bottomAction("loc.stops.save", isShown: !chosen.isEmpty) { Task { await save(stops) } }
        }
        .pageTitle("loc.stops.suggest")
        .toolbar { CloseToolbarItem() }
        .interactiveDismissDisabled(runner.isBusy)
        .actionAlert(runner)
    }

    private func row(_ stop: NearbyStop, isSaved: Bool) -> some View {
        let isOn = chosen.contains(stop.id)
        return Button { chosen.formSymmetricDifference([stop.id]) } label: {
            HStack(spacing: KursbulSpacing.s2) {
                Image(systemName: isSaved ? "checkmark" : isOn ? "checkmark.circle.fill" : "circle").imageScale(.large)
                    .foregroundStyle(isOn ? KursbulColor.action : KursbulColor.muted).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: stop.name).foregroundStyle(KursbulColor.ink)
                    Text(verbatim: isSaved ? "\(enumText(stop.mode)), \(String(localized: "loc.stops.saved"))" : enumText(stop.mode)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
                Spacer(minLength: KursbulSpacing.s2)
                Text("map.metres \(stop.distanceM)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
            }
        }
        .disabled(isSaved)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// One after the other; what was saved is not sent again after an error.
    private func save(_ stops: [NearbyStop]) async {
        let done = await runner.run {
            for stop in stops where chosen.contains(stop.id) {
                _ = try await appModel.api.send(LocationEndpoints.addStop(providerId: provider.id, locationId: location.id, TransitStopRequest(
                    stopName: stop.name, mode: stop.mode, lineRefs: [], distanceM: stop.distanceM, wheelchair: .unknown, source: .osm)))
                chosen.remove(stop.id)
                added.insert(stop.id)
            }
        }
        await saved()
        if done { dismiss() }
    }
}

// MARK: Ekip

/// The team in one place: members with what the owner can do, the invitation form, then the invitations still waiting.
struct TeamManageSection: View {
    let provider: ProviderSummary
    let reload: () -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(PanelPlan.self) private var plan
    @State private var email = ""
    @State private var role: ProviderMemberRole = .staff
    @State private var me: UUID?
    @State private var runner = ActionRunner()

    private var isFull: Bool { limit.map { $0.used >= $0.most } ?? false }

    /// The people the plan allows; pending invitations count too.
    private var limit: (most: Int, used: Int)? {
        guard let most = PlanRules.limit("MAX_MANAGERS", in: plan.membership),
              let used = plan.membership?.entitlements?.first(where: { $0.key == "MAX_MANAGERS" })?.used else { return nil }
        return (most, used)
    }

    var body: some View {
        let api = appModel.api
        let p = provider.id
        if let limit { Section { Text("team.limit \(limit.most) \(limit.used)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) } }
        ResourceSection(title: "team.members", fetch: { try await api.send(FullReadEndpoints.members(p)) }) { [me] members in
            ForEach(Array(members.enumerated()), id: \.offset) { _, member in
                let name = fullName(member.firstName, member.lastName)
                TitledRow(member.accountId == me ? "\(name) (\(String(localized: "team.you")))" : name, member.email,
                          member.joinedAt.map { String(localized: "team.joined \(shortDate($0))") }) {
                    if let role = member.role { TintLabel(text: enumText(role)) }
                    if let accountId = member.accountId {
                        HStack {
                            AsyncButton(member.role == .owner ? "team.makeStaff" : "team.makeOwner",
                                        confirm: "team.role.confirm \(fullName(member.firstName, member.lastName)) \(enumText(member.role == .owner ? ProviderMemberRole.staff : .owner))", runner: runner) {
                                _ = try await api.send(ProviderMemberEndpoints.changeRole(providerId: p, accountId: accountId,
                                    ChangeRoleRequest(role: member.role == .owner ? .staff : .owner)))
                                reload()
                            }
                            Spacer()
                            AsyncButton("team.remove", role: .destructive, confirm: "team.remove.confirm", runner: runner) {
                                _ = try await api.send(ProviderMemberEndpoints.remove(providerId: p, accountId: accountId))
                                reload()
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        KursbulSection("team.invite") {
            TextField("signIn.email", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            EnumPicker(title: "team.role", selection: $role)
            AsyncButton("team.sendInvite", prominent: true, runner: runner) {
                _ = try await api.send(ProviderInvitationEndpoints.invite(providerId: p, InvitationRequest(email: email, role: role)))
                email = ""
                reload()
            }
            .disabled(!email.contains("@") || isFull)
        }
        ResourceSection(fetch: { try await api.send(FullReadEndpoints.invitations(p)) }) { invitations in
            if !invitations.isEmpty {
                KursbulSection("team.invitations") {
                    ForEach(invitations) { invitation in
                        TitledRow(invitation.email ?? "", invitation.expiresAt.map { String(localized: "team.expires \(shortDate($0))") }) {
                            if let role = invitation.role { TintLabel(text: enumText(role)) }
                            AsyncButton("team.revoke", role: .destructive, confirm: "team.revoke.confirm", runner: runner) {
                                _ = try await api.send(ProviderInvitationEndpoints.revoke(providerId: p, invitationId: invitation.id))
                                reload()
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .task { me = try? await api.accountId() }
        .actionAlert(runner)
    }
}

// MARK: Delete the kurum

struct DeleteProviderView: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var password = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section { Text("deleteProvider.message") }
            KursbulSection("deleteProvider.password") {
                SecureField("signIn.password", text: $password).textContentType(.password)
            }
            Section {
                AsyncButton("deleteProvider.sendCode", runner: runner) {
                    _ = try await appModel.api.send(ProviderEndpoints.sendDeletionCode(providerId: provider.id))
                    codeSent = true
                }
                if codeSent { TextField("forgot.code", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode) }
            } header: { SectionHeading("deleteProvider.noPassword") }
            Section {
                AsyncButton("deleteProvider.confirm", role: .destructive, confirm: "deleteProvider.confirm.title", runner: runner) {
                    _ = try await appModel.api.send(ProviderEndpoints.delete(providerId: provider.id, DeleteProviderRequest(
                        password: password.isEmpty ? nil : password, code: code.isEmpty ? nil : code)))
                    await appModel.continueAfterGate()
                }
                .disabled(password.isEmpty && code.count < 6)
            }
        }
        .pageTitle("deleteProvider.title")
        .actionAlert(runner)
    }
}

// MARK: Hizmet bölgeleri (doc 15): the whole list is replaced on save, at most 50 districts.

struct ServiceAreasEditView: View {
    let providerId: UUID
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var areas: [ServiceAreaResponse] = []
    @State private var loaded = false
    @State private var cities: [City] = []
    @State private var cityId: Int?
    @State private var districts: [DistrictResponse] = []
    @State private var runner = ActionRunner()

    static let limit = 50

    var body: some View {
        KursbulForm {
            Section {
                if areas.isEmpty {
                    Text("serviceAreas.none").foregroundStyle(KursbulColor.muted)
                }
                ForEach(areas, id: \.districtId) { area in
                    Text("\(area.districtName ?? "") · \(area.cityName ?? "")")
                }
                .onDelete { areas.remove(atOffsets: $0) }
            } header: {
                SectionHeading("serviceAreas.count \(areas.count) \(Self.limit)")
            } footer: {
                Text("serviceAreas.hint")
            }
            KursbulSection("serviceAreas.add") {
                Picker("acct.home.city", selection: $cityId) {
                    Text("common.choose").tag(Int?.none)
                    ForEach(cities) { Text($0.name).tag(Int?.some($0.id)) }
                }
                if cityId != nil {
                    ForEach(districts, id: \.id) { district in
                        let taken = areas.contains { $0.districtId == district.id }
                        Button {
                            add(district)
                        } label: {
                            HStack {
                                Text(district.name ?? "")
                                Spacer()
                                if taken { Image(systemName: "checkmark").foregroundStyle(KursbulColor.primary).accessibilityLabel(Text("serviceAreas.added")) }
                            }
                        }
                        .disabled(taken || areas.count >= Self.limit)
                    }
                }
            }
        }
        .pageTitle("info.serviceAreas")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("acct.save") {
                    Task {
                        let ids = areas.map(\.districtId)
                        let ok = await runner.run {
                            areas = try await appModel.api.send(ServiceAreaEndpoints.replace(
                                providerId: providerId, ServiceAreaRequest(districtIds: ids)))
                        }
                        if ok { dismiss() }
                    }
                }
                .disabled(!loaded || runner.isBusy)
            }
        }
        .actionAlert(runner)
        .task {
            guard !loaded else { return }
            async let list = appModel.api.send(FullReadEndpoints.serviceAreas(providerId))
            async let all = appModel.api.send(ReferenceAPI.cities())
            areas = (try? await list) ?? []
            cities = (try? await all) ?? []
            loaded = true
        }
        .task(id: cityId) {
            guard let cityId else { districts = []; return }
            districts = (try? await appModel.api.send(ReferenceDataEndpoints.districts(cityId: cityId))) ?? []
        }
    }

    private func add(_ district: DistrictResponse) {
        guard let id = district.id, let cityId, !areas.contains(where: { $0.districtId == id }), areas.count < Self.limit else { return }
        let cityName = cities.first { $0.id == cityId }?.name
        areas.append(ServiceAreaResponse(districtId: id, districtName: district.name, cityId: cityId, cityName: cityName))
    }
}
