import KursbulKit
import SwiftUI

/// Excel of a time range (docs 32 and 33): the days, for the whole kurum also a course, and the KVKK note before the file is made.
struct RangeExportButton: View {
    let title: String.LocalizationValue
    var courses: [CourseRefResponse]?
    let fetch: @MainActor (DayRange, UUID?) async throws -> DownloadedFile
    @State private var isOpen = false

    var body: some View {
        Button(String(localized: title), systemImage: "square.and.arrow.down") { isOpen = true }
            .sheet(isPresented: $isOpen) { NavigationStack { RangeExportForm(title: title, courses: courses, fetch: fetch) } }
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
