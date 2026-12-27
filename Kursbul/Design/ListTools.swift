import KursbulKit
import SwiftUI

// The search, filter and Sırala of a list the API reads page by page (names: docs/filter-names.md).

extension View {
    /// Filter and Sırala at the top left. `filters` are pickers; they apply at once.
    func listTools<Filters: View, Sort: Hashable & RawRepresentable>(
        isFiltered: Bool, clear: @escaping () -> Void, sort: Binding<Sort>, sorts: [Sort], @ViewBuilder filters: @escaping () -> Filters
    ) -> some View where Sort.RawValue == String {
        toolbar {
            ToolbarItem(placement: .topBarLeading) { ListFilterMenu(isFiltered: isFiltered, clear: clear, filters: filters) }
            ToolbarItem(placement: .topBarLeading) { ListSortMenu(sort: sort, sorts: sorts) }
        }
    }

    /// The search under the title. It searches while the person types, after a short pause.
    func listSearch(_ query: Binding<String>, prompt: String.LocalizationValue) -> some View {
        modifier(ListSearch(query: query, prompt: prompt))
    }
}

struct ListFilterMenu<Filters: View>: View {
    let isFiltered: Bool
    let clear: () -> Void
    @ViewBuilder let filters: () -> Filters

    var body: some View {
        Menu {
            filters().pickerStyle(.menu)
            if isFiltered { Section { Button("filter.clear", systemImage: "xmark", action: clear) } }
        } label: { FilterSymbol(on: isFiltered) }
    }
}

struct ListSortMenu<Sort: Hashable & RawRepresentable>: View where Sort.RawValue == String {
    @Binding var sort: Sort
    let sorts: [Sort]

    var body: some View {
        Menu {
            Picker("filter.sort", selection: $sort) {
                ForEach(sorts, id: \.self) { Text(verbatim: enumText($0)).tag($0) }
            }
        } label: { SortSymbol() }
            .accessibilityValue(enumText(sort))
    }
}

/// One choice of the filter menu; nil is `all`.
struct FilterPicker<Value: Hashable>: View {
    let title: LocalizedStringKey
    var all: LocalizedStringKey = "apps.filter.all"
    @Binding var selection: Value?
    let options: [(value: Value, name: String)]

    var body: some View {
        Picker(title, selection: $selection) {
            Text(all).tag(Value?.none)
            ForEach(options, id: \.value) { Text(verbatim: $0.name).tag(Value?.some($0.value)) }
        }
    }
}

private struct ListSearch: ViewModifier {
    @Binding var query: String
    let prompt: String.LocalizationValue
    @State private var text = ""

    private var wanted: String { String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100)) }

    func body(content: Content) -> some View {
        content
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(verbatim: String(localized: prompt)))
            .onSubmit(of: .search) { query = wanted }
            .task(id: text) {
                guard wanted != query else { return }
                if !wanted.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
                if !Task.isCancelled { query = wanted }
            }
            .onChange(of: query) { _, new in if new != wanted { text = new } }
    }
}

/// Two days, both included.
struct DayRange: Hashable {
    var from: LocalDate
    var to: LocalDate

    var text: String { "\(dayText(from)) – \(dayText(to))" }
}

/// The filter "between two days": a row of the filter menu that opens this sheet (a menu cannot hold a calendar).
struct DayRangeSheet: View {
    let title: LocalizedStringKey
    @Binding var range: DayRange?
    @Environment(\.dismiss) private var dismiss
    @State private var from = LocalDate.today.adding(days: -30)
    @State private var to = LocalDate.today

    var body: some View {
        NavigationStack {
            KursbulForm {
                Section {
                    DatePicker("range.from", selection: day($from), in: ...to.date, displayedComponents: .date)
                    DatePicker("range.to", selection: day($to), in: from.date..., displayedComponents: .date)
                }
                Section {
                    Button("range.apply") { range = DayRange(from: from, to: to); dismiss() }
                    if range != nil { Button("filter.clear") { range = nil; dismiss() } }
                }
            }
            .navigationTitle(title)
            .toolbar { CloseToolbarItem() }
        }
        .presentationDetents([.medium])
        .onAppear { if let range { from = range.from; to = range.to } }
    }

    private func day(_ value: Binding<LocalDate>) -> Binding<Date> {
        Binding(get: { value.wrappedValue.date }, set: { value.wrappedValue = LocalDate($0, in: .current) })
    }
}

/// "Mart – Mayıs 2026" for a term of whole months; nil for any other days.
func termText(_ start: LocalDate, _ end: LocalDate, locale: Locale = .app) -> String? {
    guard start == start.monthStart, end == end.monthEnd, start < end else { return nil }
    let month = Date.FormatStyle(locale: locale).month(.wide)
    let last = end.date.formatted(month.year())
    if start.months(until: end) == 0 { return last }
    return "\(start.date.formatted(start.year == end.year ? month : month.year())) – \(last)"
}

/// "Mayıs 2026", "2026", "Mart – Mayıs 2026" or the days of a payment period.
func periodText(_ billing: BillingPeriod?, _ start: LocalDate?, _ end: LocalDate? = nil, label: String? = nil) -> String {
    if let label, !label.isEmpty { return label }
    guard let start else { return "" }
    switch billing {
    case .monthly: return start.date.formatted(.dateTime.locale(.app).month(.wide).year())
    case .yearly:
        // A course year seldom starts in January, so the days are shown when both are known.
        guard let end, end != start else { return String(start.year) }
        return "\(dayText(start)) – \(dayText(end))"
    default:
        guard let end, end != start else { return dayText(start) }
        if billing == .perTerm, let months = termText(start, end) { return months }
        return "\(dayText(start)) – \(dayText(end))"
    }
}

extension View {
    /// The switch between two lists at the top of a page: on the page colour, without a card of its own.
    func listSwitch() -> some View {
        listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
    }
}

extension View {
    /// The main action for what is ticked in a list: it stands over the end of the list, however long that is.
    func bottomAction(_ title: LocalizedStringKey, isShown: Bool, action: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if isShown {
                Button(action: action) { Text(title).font(KursbulFont.button).frame(maxWidth: .infinity, minHeight: KursbulSpacing.s6) }
                    .filledStyle()
                    .padding(.horizontal)
                    .padding(.vertical, KursbulSpacing.s2)
            }
        }
    }
}
