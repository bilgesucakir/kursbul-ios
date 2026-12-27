import KursbulKit
import SwiftUI

// Entering aidat of one course (web Aidat tab, API doc 33 section 8c). Kursbul only records: nothing is charged.

/// The days of a period: "Aralık 2026", "Ekim – Aralık 2026", or both ends of a student's own year.
private func periodName(_ billing: BillingPeriod?, _ period: DuesPeriod) -> String {
    if billing == .yearly, let start = period.start, let end = period.end { return "\(dayText(start)) – \(dayText(end))" }
    return periodText(billing, period.start, period.end, label: period.paid?.periodLabel)
}

/// What the entry sheet opens with.
private struct DuesEntry: Identifiable {
    let id = UUID()
    let billing: BillingPeriod?
    let currency: String?
    let drafts: [DuesDraft]
}

private func draft(_ student: DuesStudent, _ periods: [DuesPeriod]) -> DuesDraft? {
    guard let id = student.studentId, !periods.isEmpty else { return nil }
    return DuesDraft(id: id, name: fullName(student.firstName, student.lastName), periods: periods, amount: amountInputText(student.amount), paidOn: .today)
}

// MARK: The course

struct CourseDuesView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    /// The month or the lesson day; nil until the first answer is there.
    @State private var period: LocalDate?
    @State private var term: TermMonths?
    /// How the course is paid; known once the first answer is there. Only a per-term course has `term`.
    @State private var billing: BillingPeriod?
    @State private var token = 0
    @State private var runner = ActionRunner()
    @State private var selected: Set<UUID> = []
    @State private var query = NameQuery()
    @State private var entry: DuesEntry?
    /// The answer on screen, for the button under the list.
    @State private var shown: DuesStudentsResponse?

    private struct Loaded: Sendable {
        let dues: DuesStudentsResponse
        /// The old payments of a course that became free.
        var old: [DuesRecordResponse] = []
    }

    /// Only a term and a lesson are asked from the API; the months of a monthly course come all at once.
    private var asked: String { billing == .monthly ? "" : "\(term?.start.isoString ?? period?.isoString ?? "")-\(term?.end.isoString ?? "")" }

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        let q = query
        KursbulList {
            Section {
                periodChoice
                if billing == .monthly {
                    NavigationLink { DuesReminderView(provider: provider, courseId: courseId) } label: { Label("dues.reminder", systemImage: "bell") }
                }
                if billing == .oneTime {
                    NavigationLink { DuesWindowView(provider: provider, courseId: courseId) } label: { Label("dues.window", systemImage: "calendar") }
                }
                KvkkExportButton(title: "dues.export", runner: runner) {
                    try await api.send(DuesExportEndpoints.exportCourse(providerId: p, courseId: c, acknowledgeKvkk: true))
                }
            }
            ResourceSection(fetch: {
                let answer = try await load()
                await show(answer.dues)
                return answer
            }) { answer in
                if answer.dues.courseFree {
                    Section { Text("dues.free").foregroundStyle(KursbulColor.muted) }
                    if !answer.old.isEmpty {
                        KursbulSection("dues.payments") {
                            ForEach(answer.old) { record in
                                NavigationLink { DuesRecordView(provider: provider, courseId: courseId, record: record) } label: {
                                    TitledRow(fullName(record.firstName, record.lastName), "\(moneyText(record.amount)), \(dayText(record.paidOn))")
                                }
                            }
                        }
                    }
                } else {
                    monthChoice(answer.dues)
                    students(answer.dues, q)
                }
            }
            .id("\(asked)-\(token)")
        }
        .bottomAction("dues.enterFor \(ticked?.drafts.count ?? 0)", isShown: ticked != nil) { entry = ticked }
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
        .sheet(item: $entry) { entry in
            DuesEntrySheet(provider: provider, courseId: courseId, entry: entry) { selected = []; token += 1 }
        }
        .actionAlert(runner)
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }

    private func show(_ dues: DuesStudentsResponse) { shown = dues }

    // MARK: Period

    /// The months of a term or a lesson day: these ask the API again.
    @ViewBuilder private var periodChoice: some View {
        switch billing {
        case .perTerm:
            if let term {
                monthPicker("dues.termStart", TermMonths.starts(around: .today, chosen: term.start), term.start) { self.term?.move(to: $0) }
                monthPicker("dues.termEnd", term.ends, term.end.monthStart) { self.term?.finish(in: $0) }
            }
        case .monthly, .yearly, .oneTime, nil:
            EmptyView()
        default:
            DatePicker("dues.lessonDay", selection: Binding(get: { (period ?? .today).date }, set: { period = LocalDate($0, in: .current) }), displayedComponents: .date)
        }
    }

    @ViewBuilder private func monthChoice(_ dues: DuesStudentsResponse) -> some View {
        let months = DuesEntryRules.months(dues.students ?? [])
        if dues.billingPeriod == .monthly, let chosen = month(dues) {
            Section { monthPicker("dues.period", months, chosen) { period = $0 } }
        }
    }

    private func month(_ dues: DuesStudentsResponse) -> LocalDate? {
        let months = DuesEntryRules.months(dues.students ?? [])
        if let period, months.contains(period) { return period }
        return DuesEntryRules.openingMonth(months, today: dues.today ?? .today)
    }

    private func monthPicker(_ title: LocalizedStringKey, _ months: [LocalDate], _ chosen: LocalDate, pick: @escaping @MainActor @Sendable (LocalDate) -> Void) -> some View {
        Picker(title, selection: Binding(get: { chosen }, set: pick)) {
            ForEach(months, id: \.self) { Text(verbatim: periodText(.monthly, $0)).tag($0) }
        }
    }

    // MARK: Students

    private struct Row: Identifiable {
        let id: UUID
        let student: DuesStudent
        /// Nil: the student was not in the course then.
        let period: DuesPeriod?
        /// Unpaid and not still ahead: "Hepsini seç" and "Yalnızca ödenmeyenler" mean these.
        let isOpen: Bool
    }

    private func rows(_ dues: DuesStudentsResponse) -> [Row] {
        let today = dues.today ?? .today
        let start = switch dues.billingPeriod {
        case .monthly: month(dues)
        case .perTerm: term?.start
        default: period ?? today
        }
        return (dues.students ?? []).compactMap { student in
            guard let id = student.studentId else { return nil }
            let own = DuesEntryRules.period(of: student, billing: dues.billingPeriod, start: start, today: today)
            let picksDay = dues.billingPeriod != .monthly && dues.billingPeriod != .yearly
            return Row(id: id, student: student, period: own, isOpen: own.map { $0.paid == nil && (picksDay || !DuesEntryRules.isFuture($0, today)) } ?? false)
        }
    }

    @ViewBuilder private func students(_ dues: DuesStudentsResponse, _ q: NameQuery) -> some View {
        let all = rows(dues)
        let shown = q.apply(to: all) { fullName($0.student.firstName, $0.student.lastName) }.filter { !q.onlyUnpaid || $0.isOpen }
        let open = Set(shown.filter(\.isOpen).map(\.id))
        let paid = all.compactMap { $0.period?.paid?.amount }.reduce(0, +)
        KursbulSection("att.students") {
            if all.isEmpty { Text("dues.noStudents").foregroundStyle(KursbulColor.muted) } else if shown.isEmpty { Text("list.noMatch").foregroundStyle(KursbulColor.muted) }
            if open.count > 1 {
                let isAll = open.isSubset(of: selected)
                Button(isAll ? "dues.selectNone" : "dues.selectAll") { if isAll { selected.subtract(open) } else { selected.formUnion(open) } }
            }
            ForEach(shown) { row($0, dues) }
        }
        if paid > 0 {
            Section { ValueRow(label: "dues.recorded", value: moneyText(paid, currency: dues.currency)) }
        }
    }

    /// Nil while nobody is ticked.
    private var ticked: DuesEntry? {
        guard let dues = shown else { return nil }
        let drafts = rows(dues).filter { selected.contains($0.id) }.compactMap { row in row.period.flatMap { draft(row.student, [$0]) } }
        return drafts.isEmpty ? nil : DuesEntry(billing: dues.billingPeriod, currency: dues.currency, drafts: drafts)
    }

    private func row(_ row: Row, _ dues: DuesStudentsResponse) -> some View {
        let name = fullName(row.student.firstName, row.student.lastName)
        return HStack(spacing: KursbulSpacing.s2) {
            if let period = row.period, period.paid == nil {
                TickButton(isOn: selected.contains(row.id), label: name) { selected.formSymmetricDifference([row.id]) }
            }
            NavigationLink {
                DuesStudentView(provider: provider, courseId: courseId, studentId: row.id, start: term?.start ?? (dues.billingPeriod == .monthly ? nil : period), end: term?.end)
            } label: {
                TitledRow(name, dues.billingPeriod == .yearly ? row.period.map { periodName(.yearly, $0) } : nil, status(row, dues))
            }
        }
    }

    private func status(_ row: Row, _ dues: DuesStudentsResponse) -> String {
        guard let period = row.period else { return String(localized: "dues.notInCourse") }
        guard let paid = period.paid else {
            let word = String(localized: row.isOpen ? "dues.state.unpaid" : "dues.state.coming")
            return [word, moneyText(row.student.amount, currency: dues.currency)].filter { !$0.isEmpty }.joined(separator: ", ")
        }
        return [String(localized: "dues.state.paid"), moneyText(paid.amount, currency: dues.currency), dayText(paid.paidOn)].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The first answer says how the course is paid. A per-term course then opens on the term that is running, else on this month.
    private func load() async throws -> Loaded {
        let api = appModel.api, p = provider.id, c = courseId
        let first = try await api.send(DuesEndpoints.students(providerId: p, courseId: c, period: term?.start ?? (billing == .monthly ? nil : period), periodEnd: term?.end))
        if first.courseFree { return Loaded(dues: first, old: try await api.send(DuesEndpoints.list(providerId: p, courseId: c)).records ?? []) }
        if billing != first.billingPeriod { billing = first.billingPeriod }
        guard first.billingPeriod == .perTerm, term == nil else { return Loaded(dues: first) }
        let today = first.today ?? .today
        let running = (first.students ?? []).lazy.flatMap { $0.periods ?? [] }.compactMap { period -> TermMonths? in
            guard period.paid != nil, let from = period.start, let to = period.end, from <= today, to >= today, from == from.monthStart, to == to.monthEnd else { return nil }
            return TermMonths(from: from, to: to)
        }.first
        let chosen = running ?? TermMonths(monthOf: today)
        let answer = try await api.send(DuesEndpoints.students(providerId: p, courseId: c, period: chosen.start, periodEnd: chosen.end))
        term = chosen
        return Loaded(dues: answer)
    }
}

/// The round tick in front of a row that opens a page when the rest of it is tapped.
private struct TickButton: View {
    let isOn: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .imageScale(.large)
                .foregroundStyle(isOn ? KursbulColor.action : KursbulColor.muted)
                .frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .padding(.leading, -KursbulSpacing.s2)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: One student

/// Every period of one student: tick what was paid, open what was recorded.
struct DuesStudentView: View {
    let provider: ProviderSummary
    let courseId: UUID
    let studentId: UUID
    /// The term or the lesson day the page before was on.
    var start: LocalDate?
    var end: LocalDate?
    @Environment(AppModel.self) private var appModel
    @State private var token = 0
    @State private var selected: Set<LocalDate?> = []
    @State private var entry: DuesEntry?
    @State private var shown: DuesStudentsResponse?

    private var ticked: DuesEntry? {
        guard let dues = shown, let student = dues.students?.first(where: { $0.studentId == studentId }),
              let one = draft(student, (student.periods ?? []).filter { $0.paid == nil && selected.contains($0.start) }) else { return nil }
        return DuesEntry(billing: dues.billingPeriod, currency: dues.currency, drafts: [one])
    }

    private func show(_ dues: DuesStudentsResponse) { shown = dues }

    var body: some View {
        let api = appModel.api
        let p = provider.id, c = courseId, from = start, to = end, wanted = studentId
        KursbulList {
            ResourceSection(fetch: {
                let answer = try await api.send(DuesEndpoints.students(providerId: p, courseId: c, period: from, periodEnd: to))
                await show(answer)
                return answer
            }) { dues in
                if let student = dues.students?.first(where: { $0.studentId == wanted }) {
                    content(student, dues)
                } else {
                    Section { Text("dues.notInCourse").foregroundStyle(KursbulColor.muted) }
                }
            }
            .id(token)
        }
        .bottomAction("dues.enter", isShown: ticked != nil) { entry = ticked }
        .navigationTitle("course.dues")
        .sheet(item: $entry) { entry in
            DuesEntrySheet(provider: provider, courseId: courseId, entry: entry) { selected = []; token += 1 }
        }
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }

    @ViewBuilder private func content(_ student: DuesStudent, _ dues: DuesStudentsResponse) -> some View {
        let today = dues.today ?? .today
        let periods = student.periods ?? []
        let unpaid = periods.filter { $0.paid == nil }
        let paid = Array(periods.filter { $0.paid != nil }.reversed())
        Section {
            Text(verbatim: fullName(student.firstName, student.lastName)).font(KursbulFont.item)
            if let amount = student.amount { ValueRow(label: student.personalAmount == nil ? "dues.price" : "dues.personalPrice", value: moneyText(amount, currency: dues.currency)) }
        }
        tickable("dues.unpaidPeriods", unpaid.filter { !DuesEntryRules.isFuture($0, today) || dues.billingPeriod == .perTerm || dues.billingPeriod == .perSession }, dues)
        let chosen = unpaid.filter { selected.contains($0.start) }
        if chosen.count > DuesEntryRules.mostPeriods { Section { Text("dues.tooMany \(DuesEntryRules.mostPeriods)").foregroundStyle(KursbulColor.error) } }
        if !paid.isEmpty {
            KursbulSection("dues.payments") {
                ForEach(paid, id: \.start) { period in
                    if let record = period.paid, let id = record.duesId {
                        NavigationLink { DuesRecordPage(provider: provider, courseId: courseId, duesId: id) } label: {
                            TitledRow(title(period, dues), "\(moneyText(record.amount, currency: dues.currency)), \(dayText(record.paidOn))")
                        }
                    }
                }
            }
        }
        if dues.billingPeriod == .monthly || dues.billingPeriod == .yearly {
            tickable("dues.coming", unpaid.filter { DuesEntryRules.isFuture($0, today) }, dues)
        }
    }

    @ViewBuilder private func tickable(_ title: LocalizedStringKey, _ periods: [DuesPeriod], _ dues: DuesStudentsResponse) -> some View {
        if !periods.isEmpty {
            KursbulSection(title) {
                ForEach(periods, id: \.start) { period in
                    let isOn = selected.contains(period.start)
                    Button { selected.formSymmetricDifference([period.start]) } label: {
                        HStack {
                            Text(verbatim: self.title(period, dues)).foregroundStyle(KursbulColor.ink)
                            Spacer()
                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle").imageScale(.large)
                                .foregroundStyle(isOn ? KursbulColor.action : KursbulColor.muted).accessibilityHidden(true)
                        }
                    }
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    private func title(_ period: DuesPeriod, _ dues: DuesStudentsResponse) -> String {
        period.start == nil ? enumText(dues.billingPeriod) : periodName(dues.billingPeriod, period)
    }
}

/// One record, read by its id.
private struct DuesRecordPage: View {
    let provider: ProviderSummary
    let courseId: UUID
    let duesId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var record: DuesRecordResponse?
    @State private var failed = false

    var body: some View {
        if let record {
            DuesRecordView(provider: provider, courseId: courseId, record: record)
        } else {
            KursbulList {
                if failed {
                    Text("page.failed")
                    Button("action.retry") { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("dues.record")
            .task { await load() }
        }
    }

    private func load() async {
        failed = false
        do { record = try await appModel.api.send(DuesEndpoints.get(providerId: provider.id, courseId: courseId, duesId: duesId)) } catch { failed = true }
    }
}

// MARK: The entry

/// Amount, payment date and note of every ticked student, and one Kaydet.
private struct DuesEntrySheet: View {
    let provider: ProviderSummary
    let courseId: UUID
    let entry: DuesEntry
    /// Something was saved.
    let onSaved: () -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var model: DuesEntryModel

    init(provider: ProviderSummary, courseId: UUID, entry: DuesEntry, onSaved: @escaping () -> Void) {
        self.provider = provider
        self.courseId = courseId
        self.entry = entry
        self.onSaved = onSaved
        _model = State(initialValue: DuesEntryModel(drafts: entry.drafts))
    }

    private static let firstDay = LocalDate(year: 2000, month: 1, day: 1) ?? .today

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            KursbulForm {
                ForEach($model.drafts) { $draft in
                    Section {
                        TitledRow(draft.name, periods(draft))
                        AmountField(draft.periods.count > 1 ? "dues.amountEach" : "dues.amount", typed: $draft.amount)
                        DatePicker("dues.paidOn", selection: $draft.paidOn.asDate, in: Self.firstDay.date...LocalDate.today.date, displayedComponents: .date)
                        TextField(draft.periods.count > 1 ? "dues.noteEach" : "dues.note", text: $draft.note, axis: .vertical)
                        if draft.note.count > DuesEntryRules.longestNote { Text("dues.noteTooLong \(DuesEntryRules.longestNote)").font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
                        if let failure = draft.failure { Text(panelErrorText(failure)).font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
                    }
                }
                Section {
                    if model.drafts.count > 1 || (model.drafts.first?.periods.count ?? 0) > 1 {
                        ValueRow(label: "equip.total", value: moneyText(model.total, currency: entry.currency))
                    }
                    Button { Task { await save() } } label: {
                        Text("action.save").font(KursbulFont.button).frame(maxWidth: .infinity, minHeight: KursbulSpacing.s6)
                    }
                    .filledStyle()
                    .disabled(!model.isReady)
                }
            }
            .navigationTitle("dues.enter")
            .toolbar { CloseToolbarItem() }
            .interactiveDismissDisabled(model.isSaving)
        }
        .alert("act.err.title", isPresented: Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } })) {
            Button("action.ok", role: .cancel) {}
        } message: {
            if let failure = model.failure { Text(panelErrorText(failure)) }
        }
        .onDisappear { if model.savedSome { onSaved() } }
    }

    private func periods(_ draft: DuesDraft) -> String {
        draft.periods.filter { $0.start != nil }.map { periodName(entry.billing, $0) }.joined(separator: ", ")
    }

    private func save() async {
        let api = appModel.api, billing = entry.billing
        let done = await model.save { draft in
            if billing == .oneTime {
                _ = try await api.send(DuesEndpoints.record(providerId: provider.id, courseId: courseId, draft.record()))
            } else {
                _ = try await api.send(DuesEndpoints.multiPeriod(providerId: provider.id, courseId: courseId, draft.request(billing)))
            }
        }
        if done { dismiss() }
    }
}

// MARK: Payment dates of a one-time course

/// "Ödeme tarihleri": the days in which the fee of a one-time course is expected (API doc 33 section 18).
struct DuesWindowView: View {
    let provider: ProviderSummary
    let courseId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var from = LocalDate.today
    @State private var to = LocalDate.today.adding(days: 30)
    @State private var saved: DayRange?
    @State private var loaded = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                Text(verbatim: saved?.text ?? String(localized: "dues.window.none")).foregroundStyle(KursbulColor.muted)
                DatePicker("range.from", selection: $from.asDate, displayedComponents: .date)
                DatePicker("range.to", selection: $to.asDate, in: from.date..., displayedComponents: .date)
                AsyncButton("action.save", prominent: true, runner: runner) {
                    show(try await appModel.api.send(DuesWindowEndpoints.put(providerId: provider.id, courseId: courseId, DuesWindowRequest(startDate: from, endDate: to))))
                }
                if saved != nil {
                    AsyncButton("dues.window.remove", role: .destructive, runner: runner) {
                        _ = try await appModel.api.send(DuesWindowEndpoints.delete(providerId: provider.id, courseId: courseId))
                        saved = nil
                    }
                }
            } footer: { Text("dues.window.footer") }
            .disabled(!loaded)
        }
        .navigationTitle("dues.window")
        .actionAlert(runner)
        .onChange(of: from) { if to < from { to = from } }
        .task {
            await runner.run {
                show(try await appModel.api.send(DuesWindowEndpoints.get(providerId: provider.id, courseId: courseId)))
                loaded = true
            }
        }
    }

    private func show(_ answer: DuesWindowResponse) {
        guard answer.enabled, let start = answer.startDate, let end = answer.endDate else { saved = nil; return }
        saved = DayRange(from: start, to: end)
        from = start
        to = end
    }
}
