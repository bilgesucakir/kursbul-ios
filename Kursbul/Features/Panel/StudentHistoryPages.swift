import KursbulKit
import SwiftUI

// What a student page shows under Kurslar: the newest payments, yoklama and equipment, each with a page of its own.

/// How many lines the student page shows before "Tümünü gör".
private let previewSize = 3

/// The newest lines, and the way to all of them.
struct StudentHistorySections: View {
    let provider: ProviderSummary
    let studentId: UUID
    let courses: [(value: UUID, name: String)]
    @Environment(AppModel.self) private var appModel
    @Environment(PanelPlan.self) private var plan

    var body: some View {
        let api = appModel.api, p = provider.id, id = studentId
        if !plan.hides("DUES") {
            ResourceSection(title: "course.dues", fetch: { try await api.send(DuesProviderEndpoints.studentHistory(providerId: p, studentId: id, page: 0, size: previewSize)) }) { page in
                if page.items.isEmpty { Text("dues.noStudentPayments").foregroundStyle(KursbulColor.muted) }
                ForEach(page.items) { DuesHistoryLink(provider: provider, record: $0) }
                more(page.totalElements) { StudentDuesPage(provider: provider, studentId: id) }
            }
        }
        if !plan.hides("ATTENDANCE") {
            ResourceSection(title: "course.attendance", fetch: { try await api.send(AttendanceStudentEndpoints.list(providerId: p, studentId: id, size: previewSize)) }) { page in
                if let summary = page.summary, page.totalElements > 0 { Text("att.counts \(summary.presentCount) \(summary.absentCount)") }
                if page.totalElements == 0 { Text("students.noAttendance").foregroundStyle(KursbulColor.muted) }
                ForEach(Array((page.items ?? []).enumerated()), id: \.offset) { _, item in StudentAttendanceRow(provider: provider, item: item) }
                more(page.totalElements) { StudentAttendancePage(provider: provider, studentId: id, courses: courses) }
            }
        }
        if !plan.hides("EQUIPMENT") {
            ResourceSection(title: "kurum.equipment", fetch: { try await api.send(EquipmentLoanEndpoints.studentLoans(providerId: p, studentId: id, status: .all, size: 1)) }) { answer in
                let all = answer.loans?.totalElements ?? 0
                if all == 0 {
                    Text("equip.noLoans").foregroundStyle(KursbulColor.muted)
                } else {
                    NavigationLink { StudentEquipmentPage(provider: provider, studentId: id) } label: { Text("equip.heldNow \(answer.heldNowQuantity)") }
                }
            }
        }
    }

    @ViewBuilder private func more<Page: View>(_ total: Int, @ViewBuilder page: @escaping () -> Page) -> some View {
        if total > previewSize { NavigationLink { page() } label: { Text("students.seeAll").foregroundStyle(KursbulColor.primary) } }
    }
}

// MARK: Aidat

private struct StudentDuesPage: View {
    let provider: ProviderSummary
    let studentId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var token = 0

    var body: some View {
        let api = appModel.api, p = provider.id, id = studentId
        KursbulList {
            PagedRows(empty: "dues.noStudentPayments", fetch: { page in try await api.send(DuesProviderEndpoints.studentHistory(providerId: p, studentId: id, page: page, size: 30)) }) {
                DuesHistoryLink(provider: provider, record: $0)
            }
            .id(token)
        }
        .pageTitle("course.dues")
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }
}

private struct DuesHistoryLink: View {
    let provider: ProviderSummary
    let record: DuesRecordResponse

    var body: some View {
        if let course = record.courseId {
            NavigationLink { DuesRecordView(provider: provider, courseId: course, record: record) } label: { DuesHistoryRow(record: record) }
        } else {
            DuesHistoryRow(record: record)
        }
    }
}

/// One payment of a student: which course and period, how much, when, and whether it still counts.
private struct DuesHistoryRow: View {
    let record: DuesRecordResponse

    var body: some View {
        let isCancelled = record.status == .cancelled
        TitledRow(record.courseName ?? "",
                  [periodText(record.billingPeriod, record.periodStart, record.periodEnd, label: record.periodLabel), moneyText(record.amount)].filter { !$0.isEmpty }.joined(separator: ", "),
                  record.paidOn.map { String(localized: "dues.paidOnDay \(dayText($0))") }) {
            StatusLabel(text: isCancelled ? enumText(record.status) : String(localized: "dues.state.paid"), tone: isCancelled ? .neutral : .good)
        }
    }
}

// MARK: Yoklama

private struct StudentAttendancePage: View {
    let provider: ProviderSummary
    let studentId: UUID
    let courses: [(value: UUID, name: String)]
    @Environment(AppModel.self) private var appModel
    @State private var courseId: UUID?
    @State private var range: DayRange?
    @State private var choosesDays = false
    @State private var token = 0
    @State private var summary: AttendanceCounts?

    var body: some View {
        let api = appModel.api, p = provider.id, id = studentId, course = courseId, days = range
        let isFiltered = course != nil || days != nil
        KursbulList {
            if days != nil || summary != nil {
                Section {
                    if let days { ValueRow(label: "att.range", value: days.text) }
                    if let summary { Text("att.counts \(summary.presentCount) \(summary.absentCount)") }
                }
            }
            Section {
                IndexedPagedRows(empty: isFiltered ? "students.noAttendance.filter" : "students.noAttendance",
                                 action: isFiltered ? ("search.clearAll", { courseId = nil; range = nil }) : nil, fetch: { page in
                    let answer = try await api.send(AttendanceStudentEndpoints.list(providerId: p, studentId: id, courseId: course, from: days?.from, to: days?.to, page: page, size: 30))
                    if page == 0 { await show(answer) }
                    return PagedResponse(items: answer.items ?? [], page: answer.page, size: answer.size, totalElements: answer.totalElements, totalPages: answer.totalPages)
                }) { StudentAttendanceRow(provider: provider, item: $0) }
                .id("\(course?.uuidString ?? "")\(days?.text ?? "")\(token)")
            }
        }
        .pageTitle("course.attendance")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                ListFilterMenu(isFiltered: isFiltered, clear: { courseId = nil; range = nil }) {
                    FilterPicker(title: "students.course", all: "stats.allCourses", selection: $courseId, options: courses)
                    Button("att.range", systemImage: "calendar") { choosesDays = true }
                }
            }
        }
        .sheet(isPresented: $choosesDays) { DayRangeSheet(title: "att.range", range: $range) }
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }

    private func show(_ page: KursbulKit.StudentAttendancePage) { summary = page.totalElements > 0 ? page.summary : nil }
}

/// One lesson of a student; opens the yoklama.
private struct StudentAttendanceRow: View {
    let provider: ProviderSummary
    let item: StudentAttendanceItem

    var body: some View {
        if let course = item.courseId, let session = item.sessionId {
            NavigationLink { AttendanceSessionView(provider: provider, courseId: course, sessionId: session) } label: { row }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(alignment: .top) {
            TitledRow(item.courseName ?? "", dateTimeText(item.heldAt) ?? dayText(item.heldDate), item.note)
            Spacer(minLength: KursbulSpacing.s2)
            StatusLabel(text: String(localized: item.present ? "att.present" : "att.absent"), tone: item.present ? .good : .neutral)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Malzeme

/// What the student has now and what is closed.
private struct StudentEquipmentPage: View {
    let provider: ProviderSummary
    let studentId: UUID
    @State private var token = 0

    var body: some View {
        KursbulList {
            KursbulSection("equip.heldTitle") { rows(.open, empty: "equip.noLoans") }
            KursbulSection("equip.pastTitle") { rows(.closed, empty: "equip.pastNone") }
        }
        .pageTitle("kurum.equipment")
        .refreshable { token += 1 }
    }

    @Environment(AppModel.self) private var appModel

    private func rows(_ status: LoanStatusFilter, empty: LocalizedStringKey) -> some View {
        let api = appModel.api, p = provider.id, id = studentId
        return PagedRows(empty: empty, fetch: { page in
            try await api.send(EquipmentLoanEndpoints.studentLoans(providerId: p, studentId: id, status: status, page: page, size: 30)).loans
                ?? PagedResponse(items: [], page: 0, size: 30, totalElements: 0, totalPages: 0)
        }) { loan in
            LoanRow(provider: provider, loan: loan, names: .item) { token += 1 }
        }
        .id("\(status.rawValue)\(token)")
    }
}

/// "Geciken iadeler": given to be taken back, and the expected day has passed.
struct OverdueLoansPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var token = 0

    var body: some View {
        let api = appModel.api, p = provider.id
        KursbulList {
            PagedRows(empty: "equip.overdue.none", fetch: { page in try await api.send(EquipmentLoanEndpoints.overdue(providerId: p, page: page, size: 30)) }) { loan in
                LoanRow(provider: provider, loan: loan, names: .both) { token += 1 }
            }
            .id(token)
        }
        .pageTitle("equip.overdue")
        .refreshable { token += 1 }
    }
}
