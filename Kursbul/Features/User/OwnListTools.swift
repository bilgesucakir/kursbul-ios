import KursbulKit
import SwiftUI

extension View {
    /// Search under the title, filter and Sırala at the top left, for a list the page has read whole.
    func ownListTools(_ query: Binding<OwnListQuery>, items: [some OwnListItem]?, sortName: @escaping (SearchSort) -> String = enumText) -> some View {
        searchable(text: query.text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(verbatim: String(localized: "ownList.search")))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { OwnListFilterMenu(query: query, choices: OwnListChoices(items ?? [])).disabled(items?.isEmpty ?? true) }
                ToolbarItem(placement: .topBarLeading) { OwnListSortMenu(sort: query.sort, name: sortName).disabled(items?.isEmpty ?? true) }
            }
    }
}

private struct OwnListFilterMenu: View {
    @Binding var query: OwnListQuery
    let choices: OwnListChoices

    var body: some View {
        Menu {
            if !choices.statuses.isEmpty { choice("apps.status", $query.status, choices.statuses) { enumText($0) } }
            choice("filter.type", $query.type, choices.types) { enumText($0) }
            choice("myCourses.student", $query.student, choices.students) { $0 }
            choice("myCourses.provider", $query.provider, choices.providers) { $0 }
            if query.hasFilters {
                Section { Button("filter.clear", systemImage: "xmark") { query.clearFilters() } }
            }
        } label: { FilterSymbol(on: query.hasFilters) }
    }

    private func choice<Value: Hashable>(_ title: LocalizedStringKey, _ selection: Binding<Value?>, _ values: [Value], name: @escaping (Value) -> String) -> some View {
        Picker(title, selection: selection) {
            Text("apps.filter.all").tag(Value?.none)
            ForEach(values, id: \.self) { Text(verbatim: name($0)).tag(Value?.some($0)) }
        }
        .pickerStyle(.menu)
    }
}

private struct OwnListSortMenu: View {
    @Binding var sort: SearchSort
    let name: (SearchSort) -> String

    var body: some View {
        Menu {
            Picker("filter.sort", selection: $sort) {
                ForEach(OwnListQuery.sorts, id: \.self) { Text(name($0)).tag($0) }
            }
        } label: { SortSymbol() }
            .accessibilityValue(name(sort))
    }
}

/// The rows that fit the search, or why there are none.
struct OwnListRows<Item: OwnListItem, Row: View>: View {
    let items: [Item]?
    let failed: Bool
    @Binding var query: OwnListQuery
    let empty: LocalizedStringKey
    let nothingFound: LocalizedStringKey
    let retry: () -> Void
    @ViewBuilder let row: (Item) -> Row
    @Environment(\.openSearch) private var openSearch

    var body: some View {
        if let items {
            let shown = query.apply(to: items)
            if shown.isEmpty {
                Text(items.isEmpty ? empty : nothingFound).foregroundStyle(KursbulColor.muted)
                if !items.isEmpty {
                    Button("search.clearAll") { query.text = ""; query.clearFilters() }.compactRow()
                } else if let openSearch {
                    FilledButton("apps.find", action: openSearch)
                }
            }
            ForEach(Array(shown.enumerated()), id: \.offset) { row($0.element) }
        } else if failed {
            Text("page.failed")
            Button("action.retry", action: retry).compactRow()
        } else {
            ProgressView().frame(maxWidth: .infinity)
        }
    }
}
