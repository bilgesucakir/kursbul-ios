import KursbulKit
import SwiftUI

/// Excel of a time range (docs 32 and 33): the days, for the whole kurum also a course, and the KVKK note before the file is made.
struct RangeExportButton: View {
    let title: String.LocalizationValue
    var courses: [CourseRefResponse]?
    /// Whether there is anything to download at all.
    var hasAny: (@Sendable () async throws -> Bool)?
    let fetch: @MainActor (DayRange, UUID?) async throws -> DownloadedFile
    @State private var isOpen = false

    var body: some View {
        Button(String(localized: title), systemImage: "square.and.arrow.down") { isOpen = true }
            .offWhenNothing(hasAny)
            .sheet(isPresented: $isOpen) { NavigationStack { RangeExportForm(title: title, courses: courses, fetch: fetch) } }
    }
}

/// Excel of one course without days (Başvuranlar, doc 24): the course where the page is about all of them, and the note.
struct CourseExportButton: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    /// Nil: the page is about `courseId`.
    let courses: [CourseRefResponse]?
    let courseId: UUID?
    let fetch: @MainActor (UUID) async throws -> DownloadedFile
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: { Label(title, systemImage: "square.and.arrow.down") }
            .sheet(isPresented: $isOpen) { NavigationStack { CourseExportForm(title: title, message: message, courses: courses, courseId: courseId, fetch: fetch) } }
    }
}

private struct CourseExportForm: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let courses: [CourseRefResponse]?
    @State var courseId: UUID?
    let fetch: @MainActor (UUID) async throws -> DownloadedFile
    @State private var accepted = false
    @State private var runner = ActionRunner()

    private var isReady: Bool { accepted && courseId != nil }

    var body: some View {
        KursbulForm {
            if let courses {
                Section {
                    Picker("students.course", selection: $courseId) {
                        Text("form.choose").tag(UUID?.none)
                        ForEach(courses) { Text(verbatim: $0.name ?? "").tag(UUID?.some($0.id)) }
                    }
                }
            }
            KursbulSection("export.kvkk.title") {
                Text(message).foregroundStyle(KursbulColor.muted)
                Toggle("export.kvkk.read", isOn: $accepted)
            }
            Section {
                DownloadButton(title: "export.title", runner: runner) {
                    guard let courseId else { throw APIError.invalidResponse }
                    return try await fetch(courseId)
                }
                .disabled(!isReady).opacity(isReady ? 1 : 0.4)
            }
        }
        .navigationTitle(title)
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
    }
}

extension DayRange {
    /// The API refuses more days than this, both ends included.
    static let longestExport = 366

    var latestExportEnd: LocalDate { from.adding(days: Self.longestExport - 1) }
}

private struct RangeExportForm: View {
    let title: String.LocalizationValue
    let courses: [CourseRefResponse]?
    let fetch: @MainActor (DayRange, UUID?) async throws -> DownloadedFile
    @State private var range = DayRange(from: LocalDate.today.monthStart, to: .today)
    @State private var courseId: UUID?
    @State private var accepted = false
    @State private var runner = ActionRunner()

    var body: some View {
        KursbulForm {
            Section {
                DatePicker("range.from", selection: day(\.from), displayedComponents: .date)
                DatePicker("range.to", selection: day(\.to), in: range.from.date...range.latestExportEnd.date, displayedComponents: .date)
                if let courses {
                    Picker("students.course", selection: $courseId) {
                        Text("stats.allCourses").tag(UUID?.none)
                        ForEach(courses) { Text(verbatim: $0.name ?? "").tag(UUID?.some($0.id)) }
                    }
                }
            }
            KursbulSection("export.kvkk.title") {
                Text("export.kvkk.message").foregroundStyle(KursbulColor.muted)
                Toggle("export.kvkk.read", isOn: $accepted)
            }
            Section { DownloadButton(title: "export.title", runner: runner) { try await fetch(range, courseId) }.disabled(!accepted).opacity(accepted ? 1 : 0.4) }
        }
        .pageTitle(title)
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
    }

    private func day(_ side: WritableKeyPath<DayRange, LocalDate>) -> Binding<Date> {
        Binding(get: { range[keyPath: side].date }, set: {
            range[keyPath: side] = LocalDate($0, in: .current)
            range.to = min(max(range.to, range.from), range.latestExportEnd)
        })
    }
}
