import KursbulKit
import SwiftUI

/// Yoklama al, or open and correct one (web `CourseAttendanceFormTab.vue`): the person picks a lesson of the schedule, then ticks
/// who came. An open yoklama keeps its own students.
struct AttendanceSessionView: View {
    let provider: ProviderSummary
    let courseId: UUID
    let sessionId: UUID?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var course: CourseResponse?
    @State private var session: AttendanceResponse?
    @State private var monday = CourseWeekData.monday(of: .todayInIstanbul())
    /// The lessons of the shown week that already have a yoklama.
    @State private var taken: [Date: UUID] = [:]
    @State private var heldAt: Date?
    @State private var isExtra = false
    @State private var extraDay = LocalDate.todayInIstanbul()
    @State private var isChanging = false
    @State private var rows: [AttendanceRowState] = []
    @State private var openNotes: Set<UUID> = []
    @State private var isLoadingRoster = false
    @State private var rosterFailed = false
    @State private var failed = false
    @State private var runner = ActionRunner()

    private var isNew: Bool { sessionId == nil }
    private var slots: [ScheduleSlotResponse] { course?.scheduleSlots ?? [] }
    private var hasLongNote: Bool { rows.contains { ($0.entry.note ?? "").count > AttendanceRowState.longestNote } }

    var body: some View {
        KursbulForm {
            if failed {
                Section {
                    Text("page.failed")
                    Button("action.retry") { Task { await load() } }
                }
            } else if course == nil {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                if isNew || isChanging { picker } else { chosenLesson }
                students
                if let sessionId {
                    Section {
                        AsyncButton("action.delete", role: .destructive, confirm: "att.delete.confirm", runner: runner) {
                            _ = try await appModel.api.send(AttendanceEndpoints.delete(providerId: provider.id, courseId: courseId, sessionId: sessionId))
                            dismiss()
                        }
                    }
                }
            }
        }
        .bottomAction("action.save", isShown: heldAt != nil && !rows.isEmpty) { Task { await save() } }
        .pageTitle(isNew ? "att.take" : "att.session")
        .actionAlert(runner)
        .task { if course == nil { await load() } }
        .task(id: monday) { await loadTaken() }
        .task(id: heldAt) { if isNew { await loadRoster() } }
    }

    // MARK: The lesson

    private var chosenLesson: some View {
        Section {
            if let heldAt { Text(verbatim: lessonText(heldAt)).font(KursbulFont.item) }
            if let name = session?.createdByName { ValueRow(label: "att.takenBy", value: name) }
            if let name = session?.updatedByName { ValueRow(label: "att.editor", value: name) }
            Button("att.lesson.change", systemImage: "calendar") {
                if let heldAt { monday = CourseWeekData.monday(of: LocalDate(heldAt, in: DayText.istanbul)) }
                isChanging = true
            }
        }
    }

    @ViewBuilder private var picker: some View {
        KursbulSection("att.lesson.title") {
            if !slots.isEmpty {
                WeekSwitch(monday: $monday)
                let lessons = LessonRules.week(slots, from: monday, start: course?.startDate, end: course?.endDate)
                if lessons.isEmpty { Text("att.lesson.none").foregroundStyle(KursbulColor.muted) }
                ForEach(lessons) { lesson in lessonRow(lesson) }
                Toggle("att.lesson.extra", isOn: Binding(get: { isExtra }, set: { isExtra = $0; heldAt = $0 ? moment(of: extraDay) : nil }))
            }
            if isExtra || slots.isEmpty {
                DatePicker("att.lesson.extraDay", selection: Binding(get: { extraDay.date }, set: {
                    extraDay = LocalDate($0, in: .current)
                    heldAt = moment(of: extraDay)
                }), in: ...LocalDate.today.date, displayedComponents: .date)
            }
            if slots.isEmpty { Text("att.lesson.noSchedule").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
        }
    }

    @ViewBuilder private func lessonRow(_ lesson: Lesson) -> some View {
        let words = TitledRow(lesson.day.date.formatted(.dateTime.locale(.app).weekday(.wide).day().month(.wide)), "\(lesson.start) – \(lesson.end)")
        if let other = taken[lesson.startsAt] {
            NavigationLink { AttendanceSessionView(provider: provider, courseId: courseId, sessionId: other) } label: {
                HStack {
                    words
                    Spacer()
                    Text("att.lesson.taken").font(KursbulFont.small).foregroundStyle(KursbulColor.success)
                }
            }
            .disabled(!isNew)
        } else {
            let isChosen = heldAt == lesson.startsAt && !isExtra
            Button { isExtra = false; heldAt = lesson.startsAt } label: {
                HStack {
                    words
                    Spacer()
                    if lesson.hasStarted() {
                        Image(systemName: isChosen ? "largecircle.fill.circle" : "circle").foregroundStyle(isChosen ? KursbulColor.action : KursbulColor.muted)
                    } else {
                        Text("att.lesson.notYet").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!lesson.hasStarted())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
    }

    // MARK: The students

    @ViewBuilder private var students: some View {
        if heldAt == nil {
            Section { Text("att.lesson.choose").foregroundStyle(KursbulColor.muted) }
        } else if rosterFailed {
            Section {
                Text("page.failed")
                Button("action.retry") { Task { await loadRoster() } }
            }
        } else if rows.isEmpty {
            Section { if isLoadingRoster { ProgressView().frame(maxWidth: .infinity) } else { Text("att.noStudents").foregroundStyle(KursbulColor.muted) } }
        } else {
            let present = rows.filter(\.present).count
            Section {
                Button(present == rows.count ? "att.noneTicked" : "att.allPresent") {
                    let on = present != rows.count
                    for i in rows.indices { rows[i].present = on }
                }
                ForEach($rows) { $row in student($row) }
            } header: { SectionHeading("att.students") } footer: {
                VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                    Text("att.counts \(present) \(rows.count - present)").font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.ink)
                    Text("att.tickHint")
                    if hasLongNote { Text(verbatim: catalogText("err.NOTE_TOO_LONG", fallback: "")).foregroundStyle(KursbulColor.error) }
                }
            }
        }
    }

    private func student(_ row: Binding<AttendanceRowState>) -> some View {
        let value = row.wrappedValue
        let showsNote = !value.note.isEmpty || openNotes.contains(value.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { row.wrappedValue.present.toggle() } label: {
                    HStack(spacing: KursbulSpacing.s3) {
                        Image(systemName: value.present ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(value.present ? KursbulColor.action : KursbulColor.muted)
                        Text(verbatim: value.name).font(KursbulFont.body).foregroundStyle(KursbulColor.ink)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: KursbulSpacing.tapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: value.name))
                .accessibilityValue(Text(value.present ? "att.present" : "att.absent"))
                if !showsNote {
                    Button { openNotes.insert(value.id) } label: {
                        Image(systemName: "square.and.pencil").frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text("att.noteFor \(value.name)"))
                }
            }
            if showsNote {
                TextField("dues.note", text: row.note, axis: .vertical).font(KursbulFont.small).frame(minHeight: KursbulSpacing.tapTarget)
                    // Under the name, not under the tick.
                    .padding(.leading, KursbulSpacing.s6)
                    .accessibilityLabel(Text("att.noteFor \(value.name)"))
            }
        }
    }

    // MARK: Loading and saving

    private func lessonText(_ date: Date) -> String {
        var style = Date.FormatStyle(locale: .app).weekday(.wide).day().month(.wide).year().hour().minute()
        style.timeZone = DayText.istanbul
        return date.formatted(style)
    }

    /// A lesson outside the schedule is held on that day at the time of taking.
    private func moment(of day: LocalDate) -> Date? { LessonRules.instant(day, DayText.clock(Date(), locale: Locale(identifier: "tr_TR"))) }

    private func load() async {
        failed = false
        let api = appModel.api
        do {
            async let answer = api.send(FullReadEndpoints.course(provider.id, courseId))
            if let sessionId {
                let open = try await api.send(AttendanceEndpoints.get(providerId: provider.id, courseId: courseId, sessionId: sessionId))
                session = open
                heldAt = open.heldAt
                rows = (open.entries ?? []).compactMap(AttendanceRowState.init)
                course = try await answer
                return
            }
            let loaded = try await answer
            let slots = loaded.scheduleSlots ?? []
            let week = LessonRules.firstWeek(slots, start: loaded.startDate, end: loaded.endDate, today: .todayInIstanbul())
            course = loaded
            guard !slots.isEmpty else { heldAt = moment(of: extraDay); return }
            monday = week
            await loadTaken()
            if heldAt == nil {
                heldAt = LessonRules.week(slots, from: week, start: loaded.startDate, end: loaded.endDate).last { $0.hasStarted() && taken[$0.startsAt] == nil }?.startsAt
            }
        } catch is CancellationError {
        } catch {
            failed = true
        }
    }

    /// Only a hint: the API refuses a second yoklama of the same lesson.
    private func loadTaken() async {
        guard !slots.isEmpty else { return }
        let from = monday
        let answer = try? await appModel.api.send(AttendanceEndpoints.list(providerId: provider.id, courseId: courseId, from: from, to: from.adding(days: 6), page: 0, size: 100))
        guard from == monday, let items = answer?.items else { return }
        taken = Dictionary(items.compactMap { item in item.id == sessionId ? nil : item.heldAt.map { ($0, item.id) } }, uniquingKeysWith: { first, _ in first })
    }

    private func loadRoster() async {
        guard let asked = heldAt else { return }
        isLoadingRoster = true
        rosterFailed = false
        do {
            let roster = try await appModel.api.send(AttendanceEndpoints.roster(providerId: provider.id, courseId: courseId, at: asked))
            guard asked == heldAt else { return }
            rows = AttendanceRowState.merge(rows, with: roster.students ?? [])
        } catch {
            guard asked == heldAt, !Task.isCancelled else { return }
            rosterFailed = true
        }
        isLoadingRoster = false
    }

    private func save() async {
        guard let heldAt, !hasLongNote else { return }
        let api = appModel.api
        let entries = rows.map(\.entry)
        let ok = await runner.run {
            if let session {
                _ = try await api.send(AttendanceEndpoints.update(providerId: provider.id, courseId: courseId, sessionId: session.id,
                                                                  AttendanceUpdateRequest(version: session.version, heldAt: heldAt, entries: entries)))
            } else {
                _ = try await api.send(AttendanceEndpoints.create(providerId: provider.id, courseId: courseId, AttendanceCreateRequest(heldAt: heldAt, entries: entries)))
            }
        }
        if ok { dismiss() }
    }
}
