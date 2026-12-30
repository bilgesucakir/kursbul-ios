import KursbulKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// Building blocks shared by the pages built from the generated API layer. The look is in `KursbulLists` and `KursbulPieces`.

// MARK: Account

extension APIClient {
    /// The signed-in account's id (from the login answer, never a `/me` address).
    func accountId() async throws -> UUID {
        guard let id = await session.account?.accountId else { throw APIError.notSignedIn }
        return id
    }
}

// MARK: Actions

/// Runs one write at a time and keeps its error for an alert.
@MainActor
@Observable
final class ActionRunner {
    private(set) var isBusy = false
    var error: APIError?

    /// True when the action finished without an error.
    @discardableResult
    func run(_ action: @escaping @MainActor () async throws -> Void) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            try await action()
            return true
        } catch let apiError as APIError {
            error = apiError
        } catch is CancellationError {
        } catch {
            self.error = .invalidResponse
        }
        return false
    }
}

/// The text for a failed action: the panel texts by API code, else the general one.
func actionErrorText(_ error: APIError) -> LocalizedStringResource {
    panelErrorText(error)
}

extension View {
    /// One alert for the runner's last error.
    func actionAlert(_ runner: ActionRunner) -> some View {
        alert("act.err.title", isPresented: Binding(get: { runner.error != nil }, set: { if !$0 { runner.error = nil } })) {
            Button("action.ok", role: .cancel) {}
        } message: {
            if let error = runner.error { Text(actionErrorText(error)) }
        }
    }
}

/// A button that runs an async action, optionally after a confirmation dialog.
struct AsyncButton: View {
    let title: LocalizedStringKey
    var role: ButtonRole?
    var confirm: LocalizedStringKey?
    /// The one main action of a form: a filled button over the whole width.
    var prominent = false
    let runner: ActionRunner
    let action: @MainActor () async throws -> Void
    @State private var asking = false

    init(_ title: LocalizedStringKey, role: ButtonRole? = nil, confirm: LocalizedStringKey? = nil, prominent: Bool = false,
         runner: ActionRunner, action: @escaping @MainActor () async throws -> Void) {
        self.title = title
        self.role = role
        self.confirm = confirm
        self.prominent = prominent
        self.runner = runner
        self.action = action
    }

    var body: some View {
        Group {
            if prominent {
                button.filledStyle()
            } else {
                button.compactRow()
            }
        }
        .disabled(runner.isBusy)
        .confirmationDialog(confirm ?? "", isPresented: $asking, titleVisibility: .visible) {
            Button(title, role: role) { Task { await runner.run(action) } }
            Button("action.cancel", role: .cancel) {}
        }
    }

    private var button: some View {
        Button(role: role) {
            if confirm != nil { asking = true } else { Task { await runner.run(action) } }
        } label: {
            if prominent {
                Text(title).font(KursbulFont.button).frame(maxWidth: .infinity, minHeight: KursbulSpacing.s6)
            } else {
                Text(title)
            }
        }
    }
}

// MARK: Loading one value

/// Loads a value and shows it; a parent changes `id` to load again.
struct LoadingView<Value: Sendable, Content: View>: View {
    @State private var model: ResourceModel<Value>
    private let content: (Value, @escaping () async -> Void) -> Content

    init(fetch: @escaping @Sendable () async throws -> Value,
         @ViewBuilder content: @escaping (Value, _ reload: @escaping () async -> Void) -> Content) {
        _model = State(initialValue: ResourceModel(fetch: fetch))
        self.content = content
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(KursbulColor.background)
            case .forbidden(let code):
                ContentUnavailableView { Text(forbiddenText(code)) }
            case .failed:
                ContentUnavailableView {
                    Text("page.failed")
                } actions: {
                    Button("action.retry") { Task { await model.load() } }
                }
            case .loaded(let value):
                content(value) { await model.load() }
            }
        }
        .navyBar()
        .task { await model.loadIfNeeded() }
    }
}

/// Paged rows for items without their own id (rows keyed by position).
struct IndexedPagedRows<Item: Decodable & Sendable, Row: View>: View {
    private let fetch: @Sendable (Int) async throws -> PagedResponse<Item>
    private let row: (Item) -> Row
    private let empty: LocalizedStringKey
    private let action: (LocalizedStringKey, () -> Void)?
    private let isBlank: Binding<Bool>?

    init(empty: LocalizedStringKey = "page.empty", action: (LocalizedStringKey, () -> Void)? = nil, isBlank: Binding<Bool>? = nil,
         fetch: @escaping @Sendable (Int) async throws -> PagedResponse<Item>, @ViewBuilder row: @escaping (Item) -> Row) {
        self.empty = empty
        self.action = action
        self.isBlank = isBlank
        self.fetch = fetch
        self.row = row
    }

    var body: some View {
        let fetch = self.fetch
        PagedRows(empty: empty, action: action, isBlank: isBlank, fetch: { page in
            let answer = try await fetch(page)
            let items = answer.items.enumerated().map { Indexed(id: page * 1000 + $0.offset, value: $0.element) }
            return PagedResponse(items: items, page: answer.page, size: answer.size,
                                 totalElements: answer.totalElements, totalPages: answer.totalPages)
        }) { indexed in
            row(indexed.value)
        }
    }
}

struct Indexed<Value: Sendable & Decodable>: Identifiable, Sendable, Decodable {
    let id: Int
    let value: Value
}

// MARK: Texts

/// Older catalog keys that already name some API enums (`courseType.SPORTS`, ...).
private let enumKeyPrefixes: [String: String] = [
    "CourseType": "courseType", "LessonFormat": "lessonFormat", "CourseGender": "gender", "CourseLevel": "level",
    "CourseDisabilityApproach": "disability", "PeriodType": "period", "BillingPeriod": "billing",
    "ProviderType": "providerType", "LocationMode": "locationMode", "AccessibilityFeature": "access",
    "DayOfWeek": "weekday", "FeatureKey": "feature", "RejectionReason": "rejection", "ApplicationStatus": "status.app",
]

/// The label of an API enum value: the older key when there is one, else `enum.<Type>.<VALUE>`, else the value
/// in words (a value newer than this app).
func enumText<Value: RawRepresentable>(_ value: Value?) -> String where Value.RawValue == String {
    guard let value else { return "" }
    let type = String(describing: Value.self)
    return catalogText("\(enumKeyPrefixes[type] ?? "enum.\(type)").\(value.rawValue)", fallback: value.rawValue)
}

/// A key built at run time; a missing key shows the raw value in words, never the key itself.
func catalogText(_ key: String, fallback: String) -> String {
    let text = String(localized: String.LocalizationValue(key))
    if text != key { return text }
    return fallback.replacingOccurrences(of: "_", with: " ").lowercased().capitalized
}

func fullName(_ first: String?, _ last: String?) -> String {
    [first, last].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
}

func moneyText(_ amount: Decimal?, currency: String? = "TRY") -> String {
    guard let amount else { return "" }
    // Whole amounts without ",00", as on the web.
    let digits = amount == amount.rounded(0) ? 0 : 2
    return amount.formatted(.currency(code: currency ?? "TRY").precision(.fractionLength(digits)).locale(.app))
}

func dayText(_ date: LocalDate?) -> String {
    guard let date else { return "" }
    return date.date.appText(date: .abbreviated, time: .omitted)
}

/// "06.12.2026", the day as the name of something.
func numericDay(_ day: LocalDate) -> String {
    [day.day, day.month].map { $0 < 10 ? "0\($0)" : "\($0)" }.joined(separator: ".") + ".\(day.year)"
}

/// The same for a plain "2026-12-27" text from the API; the text itself when it is not a date.
func dayText(iso text: String?) -> String? {
    text.map { value in LocalDate(isoString: value).map { dayText($0) } ?? value }
}

extension LocalDate {
    /// Midday of this day in the device time zone (safe for date pickers).
    var date: Date {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = 12
        return Calendar.current.date(from: parts) ?? Date()
    }

    static var today: LocalDate { LocalDate(Date(), in: .current) }
}

/// "label  value" only when there is a value.
struct InfoRow: View {
    let label: LocalizedStringKey
    let value: String?

    var body: some View {
        if let value, !value.isEmpty {
            ValueRow(label: label, value: value)
        }
    }
}

// MARK: Form fields

extension Binding where Value == String? {
    /// Empty text means nil.
    var orEmpty: Binding<String> {
        Binding<String>(get: { wrappedValue ?? "" }, set: { wrappedValue = $0.isEmpty ? nil : $0 })
    }
}

extension Binding where Value == Int? {
    var asText: Binding<String> {
        Binding<String>(get: { wrappedValue.map(String.init) ?? "" }, set: { wrappedValue = Int($0.filter(\.isNumber)) })
    }
}

extension Binding where Value == Bool? {
    var orFalse: Binding<Bool> {
        Binding<Bool>(get: { wrappedValue ?? false }, set: { wrappedValue = $0 })
    }
}

extension Binding where Value == LocalDate {
    var asDate: Binding<Date> {
        Binding<Date>(get: { wrappedValue.date }, set: { wrappedValue = LocalDate($0, in: .current) })
    }
}

extension Binding where Value == LocalDate? {
    var asDate: Binding<Date> {
        Binding<Date>(get: { (wrappedValue ?? .today).date }, set: { wrappedValue = LocalDate($0, in: .current) })
    }
}

/// A picker over every known value of an API enum (the `unknown` case left out).
struct EnumPicker<Value: UnknownCaseCodable & CaseIterable>: View where Value.AllCases: RandomAccessCollection {
    let title: LocalizedStringKey
    @Binding var selection: Value

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(Array(Value.allCases.filter { $0 != Value.unknown }), id: \.self) { value in
                Text(enumText(value)).tag(value)
            }
        }
    }
}

/// The same with "any" as the first choice.
struct OptionalEnumPicker<Value: UnknownCaseCodable & CaseIterable>: View where Value.AllCases: RandomAccessCollection {
    let title: LocalizedStringKey
    var none: LocalizedStringKey = "common.any"
    @Binding var selection: Value?

    var body: some View {
        Picker(title, selection: $selection) {
            Text(none).tag(Value?.none)
            ForEach(Array(Value.allCases.filter { $0 != Value.unknown }), id: \.self) { value in
                Text(enumText(value)).tag(Value?.some(value))
            }
        }
    }
}

/// Several values of an API enum, as toggles.
struct EnumMultiSelect<Value: UnknownCaseCodable & CaseIterable>: View where Value.AllCases: RandomAccessCollection {
    @Binding var selection: [Value]?

    var body: some View {
        ForEach(Array(Value.allCases.filter { $0 != Value.unknown }), id: \.self) { value in
            Toggle(enumText(value), isOn: Binding(
                get: { selection?.contains(value) ?? false },
                set: { on in
                    var list = selection ?? []
                    list.removeAll { $0 == value }
                    if on { list.append(value) }
                    selection = list.isEmpty ? nil : list
                }))
        }
    }
}

/// The values of an API enum this app knows.
func knownCases<Value: UnknownCaseCodable & CaseIterable>(_ type: Value.Type) -> [Value] {
    Value.allCases.filter { $0 != Value.unknown }
}

/// Several choices in one row: a native menu that stays open while picking; the picked ones show on the right.
struct MultiChoiceRow<Value: Hashable>: View {
    let title: LocalizedStringKey
    var none: LocalizedStringResource = "common.any"
    let options: [Value]
    let name: (Value) -> String
    @Binding var selection: [Value]?

    var body: some View {
        LabeledContent {
            Menu {
                ForEach(options, id: \.self) { value in
                    Toggle(name(value), isOn: Binding(
                        get: { selection?.contains(value) ?? false },
                        set: { on in
                            // Kept in the order of the options.
                            let list = options.filter { $0 == value ? on : selection?.contains($0) ?? false }
                            selection = list.isEmpty ? nil : list
                        }))
                }
            } label: {
                HStack(spacing: KursbulSpacing.s1) {
                    Text(picked).multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.up.chevron.down").imageScale(.small).accessibilityHidden(true)
                }
                .foregroundStyle(KursbulColor.primary)
            }
            .menuActionDismissBehavior(.disabled)
            .accessibilityLabel(Text(title))
            .accessibilityValue(picked)
        } label: {
            Text(title).foregroundStyle(KursbulColor.ink)
        }
    }

    private var picked: String {
        guard let selection, !selection.isEmpty else { return String(localized: none) }
        return selection.map(name).joined(separator: ", ")
    }
}

// MARK: Files

/// Asks the API for a file (Excel, CSV, PDF) and opens the share sheet with it. The file lives in the temporary
/// folder only while the sheet is open (doc 24: no files kept after sharing).
struct DownloadButton: View {
    let title: LocalizedStringKey
    let runner: ActionRunner
    let fetch: @MainActor () async throws -> DownloadedFile
    @State private var fileURL: URL?

    var body: some View {
        Button {
            Task {
                await runner.run { fileURL = try await fetch().temporaryURL() }
            }
        } label: {
            Label(title, systemImage: "square.and.arrow.down")
        }
        .disabled(runner.isBusy)
        .shareFile($fileURL)
    }
}

extension DownloadedFile {
    /// Puts the file in the temporary folder so it can be shared; `shareFile` deletes it afterwards.
    func temporaryURL() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName ?? "kursbul-export")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

extension View {
    /// Opens the share sheet for the file and deletes the file when it closes. Put it outside a `Menu`.
    func shareFile(_ url: Binding<URL?>) -> some View {
        modifier(ShareFile(url: url))
    }
}

private struct ShareFile: ViewModifier {
    @Binding var url: URL?

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { url.map(SharedFile.init) }, set: { if $0 == nil { remove() } })) { shared in
            ShareSheet(items: [shared.url]) { remove() }
        }
    }

    private func remove() {
        if let url { try? FileManager.default.removeItem(at: url) }
        url = nil
    }
}

private struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let done: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in done() }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Picks a photo and hands it over as a JPEG (HEIC is converted, doc 25 accepts JPEG and PNG only).
struct PhotoUploadButton: View {
    /// A resource, not a key: the picker's label closure is `@Sendable`.
    let title: LocalizedStringResource
    let runner: ActionRunner
    let upload: @MainActor (UploadFile) async throws -> Void
    @State private var item: PhotosPickerItem?

    var body: some View {
        let title = self.title
        PhotosPicker(selection: $item, matching: .images) {
            Label { Text(title) } icon: { Image(systemName: "photo.badge.plus") }
        }
        .disabled(runner.isBusy)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            item = nil
            Task {
                await runner.run {
                    guard let data = try await picked.loadTransferable(type: Data.self),
                          let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.85)
                    else { throw APIError.invalidResponse }
                    try await upload(UploadFile(data: jpeg, fileName: "photo.jpg", mimeType: "image/jpeg"))
                }
            }
        }
    }
}

/// Picks a spreadsheet file (equipment upload, doc 34).
struct FileUploadButton: View {
    let title: LocalizedStringKey
    let runner: ActionRunner
    let upload: @MainActor (UploadFile) async throws -> Void
    @State private var picking = false

    var body: some View {
        Button { picking = true } label: { Label(title, systemImage: "doc.badge.plus") }
            .disabled(runner.isBusy)
            .fileImporter(isPresented: $picking,
                          allowedContentTypes: [UTType(filenameExtension: "xlsx") ?? .data, .commaSeparatedText]) { result in
                guard case .success(let url) = result else { return }
                Task {
                    await runner.run {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let data = try Data(contentsOf: url)
                        let csv = url.pathExtension.lowercased() == "csv"
                        try await upload(UploadFile(
                            data: data, fileName: url.lastPathComponent,
                            mimeType: csv ? "text/csv" : "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"))
                    }
                }
            }
    }
}

/// A remote picture from the API (`https` only).
struct RemoteImage: View {
    let url: String?

    var body: some View {
        if let text = url, let url = URL(string: text), url.scheme == "https" {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                KursbulColor.sunk
            }
            .accessibilityHidden(true)
        }
    }
}

/// Opens an `https` link from the API (same rule as the web `safeUrl`).
func safeURL(_ text: String?) -> URL? {
    guard let text, let url = URL(string: text), url.scheme == "https" else { return nil }
    return url
}

extension View {
    /// The title of a page. Made into text here, because the system's bar keeps an old title when only the language changes.
    func pageTitle(_ key: String.LocalizationValue) -> some View { modifier(PageTitle(key: key)) }
}

private struct PageTitle: ViewModifier {
    let key: String.LocalizationValue

    func body(content: Content) -> some View { content.navigationTitle(Text(verbatim: String(localized: key))) }
}

// MARK: Leaving a form

extension View {
    /// A pushed form with changes asks before the way back.
    func asksBeforeLeaving(hasChanges: Bool) -> some View { modifier(LeaveGuard(hasChanges: hasChanges, isSheet: false)) }

    /// The same for a form in a sheet: its own "Vazgeç", and no swipe down while something would be lost.
    func asksBeforeClosing(hasChanges: Bool) -> some View { modifier(LeaveGuard(hasChanges: hasChanges, isSheet: true)) }
}

private struct LeaveGuard: ViewModifier {
    let hasChanges: Bool
    let isSheet: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var asks = false

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(!isSheet && hasChanges)
            .interactiveDismissDisabled(isSheet && hasChanges)
            .toolbar {
                if isSheet {
                    ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { if hasChanges { asks = true } else { dismiss() } } }
                } else if hasChanges {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { asks = true } label: { Image(systemName: "chevron.backward").fontWeight(.semibold) }.accessibilityLabel(Text("form.back"))
                    }
                }
            }
            .alert("form.leave.title", isPresented: $asks) {
                Button("form.leave", role: .destructive) { dismiss() }
                Button("form.stay", role: .cancel) {}
            } message: { Text("form.leave.message") }
    }
}
