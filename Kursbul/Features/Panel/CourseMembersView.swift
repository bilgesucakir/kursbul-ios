import KursbulKit
import SwiftUI
import UIKit

// Üyeler of one course: its students, the join code and the requests that wait for an answer (doc 31, web `CourseMembersTab.vue`).

struct CourseMembersView: View {
    let provider: ProviderSummary
    let courseId: UUID
    var isArchived = false
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()
    @State private var token = 0
    @State private var query = StudentsQuery()
    @State private var openedStudent: UUID?
    /// The price a new student may keep; nil while the course has no discount.
    @State private var discounted: Decimal?

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let c = courseId
        KursbulList {
            KursbulSection("att.students") { StudentRows(provider: provider, inCourse: c, query: $query, token: token) }
            JoinCodeSection(provider: provider, courseId: c, isArchived: isArchived, runner: runner)
            Section {
                PagedRows(empty: "join.pendingNone", fetch: { page in
                    try await api.send(ProviderCourseJoinEndpoints.list(providerId: p, courseId: c, status: .pending, page: page, size: 20))
                }) { [discounted] join in
                    JoinRequestRow(provider: provider, join: join, discounted: discounted, runner: runner, openStudent: { openedStudent = $0 }, answered: { token += 1 })
                }
                .id(token)
            } header: { SectionHeading("join.pending") } footer: { Text("join.pendingExpire") }
        }
        .pageTitle("course.members")
        .studentTools($query, sorts: StudentsQuery.sortsInCourse, courses: nil)
        .navigationDestination(item: $openedStudent) { StudentPage(provider: provider, studentId: $0) }
        .task {
            guard let course = try? await api.send(FullReadEndpoints.course(p, c)) else { return }
            discounted = course.hasActiveDiscount ? course.discountedPriceAmount : nil
        }
        .actionAlert(runner)
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }
}

/// The end of a day in Turkey, as the web sends it.
enum JoinCodeDays {
    static let most = 180
    private static let zone = TimeZone(identifier: "Europe/Istanbul") ?? .current

    static func instant(_ day: LocalDate) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 23, minute: 59)) ?? day.date
    }

    static func day(_ instant: Date) -> LocalDate { LocalDate(instant, in: zone) }
    static func last(_ today: LocalDate) -> LocalDate { today.adding(days: most - 1) }
}

/// Katılım kodu: the code, its last day, on and off, and a new one.
private struct JoinCodeSection: View {
    let provider: ProviderSummary
    let courseId: UUID
    let isArchived: Bool
    let runner: ActionRunner
    @Environment(AppModel.self) private var appModel
    @State private var code: JoinCodeResponse?
    @State private var phase = Phase.loading
    @State private var day = LocalDate.todayInIstanbul().adding(days: 30)
    @State private var isCopied = false

    private enum Phase { case loading, ready, failed }

    var body: some View {
        KursbulSection("join.codeTitle") {
            if isArchived {
                Text("join.archived").foregroundStyle(KursbulColor.muted)
            } else {
                switch phase {
                case .loading: ProgressView().frame(maxWidth: .infinity)
                case .failed:
                    Text("page.failed")
                    Button("action.retry") { Task { await load() } }
                case .ready: if let code, let text = code.code { rows(code, text) } else { create }
                }
            }
        }
        .task { if phase == .loading, !isArchived { await load() } }
    }

    @ViewBuilder private func rows(_ code: JoinCodeResponse, _ text: String) -> some View {
        let isExpired = code.expiresAt.map { $0 < .now } ?? false
        HStack {
            Text(verbatim: text).font(.title2.monospaced().bold()).textSelection(.enabled)
            Spacer(minLength: KursbulSpacing.s2)
            StatusLabel(text: String(localized: !code.enabled ? "join.state.off" : isExpired ? "join.expired" : "join.state.on"),
                        tone: !code.enabled ? .neutral : isExpired ? .bad : .good)
        }
        Button(isCopied ? "join.copied" : "join.copy", systemImage: isCopied ? "checkmark" : "doc.on.doc") {
            UIPasteboard.general.string = text
            isCopied = true
        }
        .task(id: isCopied) {
            guard isCopied else { return }
            try? await Task.sleep(for: .seconds(2))
            isCopied = false
        }
        lastDay
        if day != code.expiresAt.map(JoinCodeDays.day) {
            AsyncButton("join.saveExpiry", runner: runner) { try await save(JoinCodeDays.instant(day), enabled: code.enabled) }
        }
        AsyncButton(code.enabled ? "join.disable" : "join.enable", runner: runner) {
            // An expired code needs a new last day before it can be turned on again.
            try await save(code.enabled || !isExpired ? code.expiresAt ?? JoinCodeDays.instant(day) : JoinCodeDays.instant(day), enabled: !code.enabled)
        }
        AsyncButton("join.renew", confirm: "join.renew.confirm", runner: runner) {
            show(try await appModel.api.send(ProviderCourseJoinCodeEndpoints.renew(providerId: provider.id, courseId: courseId)))
        }
    }

    @ViewBuilder private var create: some View {
        lastDay
        AsyncButton("join.create", runner: runner) { try await save(JoinCodeDays.instant(day), enabled: true) }
    }

    private var lastDay: some View {
        let today = LocalDate.todayInIstanbul()
        return DatePicker("join.expires", selection: $day.asDate, in: min(day, today).date...JoinCodeDays.last(today).date, displayedComponents: .date)
    }

    private func save(_ expiresAt: Date, enabled: Bool) async throws {
        show(try await appModel.api.send(ProviderCourseJoinCodeEndpoints.put(providerId: provider.id, courseId: courseId, JoinCodeRequest(expiresAt: expiresAt, enabled: enabled))))
    }

    private func show(_ new: JoinCodeResponse?) {
        code = new
        if let end = new?.expiresAt { day = JoinCodeDays.day(end) }
        phase = .ready
    }

    private func load() async {
        phase = .loading
        do {
            show(try await appModel.api.send(ProviderCourseJoinCodeEndpoints.get(providerId: provider.id, courseId: courseId)))
        } catch let error as APIError where error.status == 404 {
            show(nil)
        } catch { phase = .failed }
    }
}

/// One request, answered where it stands: a tap opens the details, then Kabul et or Reddet.
private struct JoinRequestRow: View {
    let provider: ProviderSummary
    let join: ProviderCourseJoinResponse
    let discounted: Decimal?
    let runner: ActionRunner
    let openStudent: (UUID) -> Void
    let answered: () -> Void
    @Environment(AppModel.self) private var appModel
    @State private var isOpen = false
    @State private var match: UUID?
    @State private var keepsDiscount = false
    @State private var rejects = false
    @State private var reason = ""

    private var name: String { fullName(join.studentFirstName, join.studentLastName) }

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            InfoRow(label: "join.requester", value: join.requesterName)
            InfoRow(label: "join.requestedAt", value: dateTimeText(join.createdAt))
            InfoRow(label: "social.birthDate", value: dayText(join.studentBirthDate))
            InfoRow(label: "filter.gender", value: enumText(join.studentGender))
            InfoRow(label: "filter.grade", value: join.studentGrade.map(gradeText))
            if let guardian = join.guardian {
                InfoRow(label: "apply.guardian", value: fullName(guardian.firstName, guardian.lastName))
                InfoRow(label: "apply.guardianRelationship", value: enumText(guardian.relationship))
                InfoRow(label: "apply.phone", value: guardian.phone)
            }
            if let matches = join.suggestedMatches, !matches.isEmpty { matchRows(matches) }
            if let discounted { KeepDiscountToggle(price: discounted, isOn: $keepsDiscount) }
            AsyncButton("join.accept", prominent: true, runner: runner) {
                _ = try await appModel.api.send(ProviderCourseJoinEndpoints.accept(providerId: provider.id, joinId: join.id,
                    AcceptJoinRequest(studentId: match, keepDiscountedPrice: discounted != nil && keepsDiscount ? true : nil)))
                answered()
            }
            Button("join.reject", role: .destructive) { rejects = true }
                .disabled(runner.isBusy)
        } label: {
            TitledRow(nameWithAge(name, join.studentAge), join.requesterName, join.expiresAt.map { "\(String(localized: "join.answerBy")): \(shortDate($0))" })
        }
        .alert("join.reject.title \(name)", isPresented: $rejects) {
            TextField("join.rejectReason", text: $reason)
            Button("join.reject", role: .destructive) { Task { await reject() } }
            Button("action.cancel", role: .cancel) {}
        } message: { Text("join.reject.hint") }
    }

    private func reject() async {
        let text = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let done = await runner.run {
            _ = try await appModel.api.send(ProviderCourseJoinEndpoints.reject(providerId: provider.id, joinId: join.id, RejectJoinRequest(reason: text.isEmpty ? nil : text)))
        }
        if done { answered() }
    }

    // MARK: Matches

    @ViewBuilder private func matchRows(_ matches: [ProviderCourseJoinResponseSuggestedMatch]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("join.matches").font(KursbulFont.item)
            Text("join.matches.hint").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
        }
        choice(nil, title: String(localized: "join.newStudent"), lines: [])
        ForEach(matches, id: \.studentId) { found in
            let who = fullName(found.firstName, found.lastName)
            HStack {
                choice(found.studentId, title: who, lines: [dayText(found.birthDate)] + reasons(found) + [obstacle(found)].compactMap { $0 })
                    .disabled(!found.matchable)
                if let id = found.studentId {
                    Button { openStudent(id) } label: {
                        Image(systemName: "info.circle").frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text("join.match.open \(who)"))
                }
            }
        }
    }

    private func choice(_ id: UUID?, title: String, lines: [String]) -> some View {
        Button { match = id } label: {
            HStack(spacing: KursbulSpacing.s2) {
                Image(systemName: match == id ? "checkmark.circle.fill" : "circle").imageScale(.large)
                    .foregroundStyle(match == id ? KursbulColor.action : KursbulColor.muted).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).foregroundStyle(KursbulColor.ink)
                    ForEach(lines.filter { !$0.isEmpty }, id: \.self) { Text(verbatim: $0).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(match == id ? .isSelected : [])
    }

    private func reasons(_ found: ProviderCourseJoinResponseSuggestedMatch) -> [String] {
        (found.matchedBy ?? []).map { catalogText("join.matchBy." + $0, fallback: "") }
    }

    /// Why this student cannot be chosen.
    private func obstacle(_ found: ProviderCourseJoinResponseSuggestedMatch) -> String? {
        guard !found.matchable else { return nil }
        return String(localized: found.status == "PASSIVE" ? "join.match.passive" : "join.match.linked")
    }
}

/// The student keeps today's discounted price after the discount ends.
struct KeepDiscountToggle: View {
    let price: Decimal
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 0) {
                Text("students.keepDiscount")
                Text("students.keepDiscount.hint \(moneyText(price))").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
            }
        }
    }
}
