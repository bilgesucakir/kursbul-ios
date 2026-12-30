import KursbulKit
import SwiftUI

/// The shared bodies of the Kurum paneli pages: one answer (`ResourceSection`) or a paged list (`PagedRows`).
/// A parent re-creates them with `.id(token)` to filter or refresh.

struct ResourceSection<Value: Sendable, Content: View>: View {
    @State private var model: ResourceModel<Value>
    private let title: LocalizedStringKey?
    private let content: (Value) -> Content

    init(title: LocalizedStringKey? = nil, fetch: @escaping @Sendable () async throws -> Value,
         @ViewBuilder content: @escaping (Value) -> Content) {
        _model = State(initialValue: ResourceModel(fetch: fetch))
        self.title = title
        self.content = content
    }

    var body: some View {
        Group { stateBody }
            .task { await model.loadIfNeeded() }
    }

    @ViewBuilder private var stateBody: some View {
        switch model.state {
        case .loading:
            Section { ProgressView().frame(maxWidth: .infinity) } header: { header }
        case .loaded(let value):
            if title == nil {
                content(value)
            } else {
                Section { content(value) } header: { header }
            }
        case .forbidden(let code):
            Section { Text(forbiddenText(code)).font(KursbulFont.body).foregroundStyle(KursbulColor.muted) } header: { header }
        case .failed:
            Section {
                Text("page.failed").font(KursbulFont.body)
                Button("action.retry") { Task { await model.load() } }
            } header: { header }
        }
    }

    @ViewBuilder private var header: some View {
        if let title { SectionHeading(title) }
    }
}

/// A string looked up by a key built at run time (an enum name from the API).
func localizedValue(_ key: String) -> String {
    String(localized: String.LocalizationValue(key))
}

func forbiddenText(_ code: ErrorCode) -> LocalizedStringKey {
    switch code.rawValue {
    case "OWNER_ONLY": "page.forbidden.owner"
    case "PLAN_FEATURE_NOT_INCLUDED": "page.forbidden.plan"
    default: "page.forbidden"
    }
}

struct PagedRows<Item: Decodable & Sendable & Identifiable, Row: View>: View {
    @State private var model: PagedListModel<Item>
    private let row: (Item) -> Row
    private let empty: LocalizedStringKey
    private let action: (title: LocalizedStringKey, run: () -> Void)?
    private let isBlank: Binding<Bool>?

    /// `action`: the way out of an empty list. `isBlank`: told when there is nothing at all; pass it only while no search or filter is on.
    init(empty: LocalizedStringKey = "page.empty", action: (LocalizedStringKey, () -> Void)? = nil, isBlank: Binding<Bool>? = nil,
         fetch: @escaping @Sendable (Int) async throws -> PagedResponse<Item>, @ViewBuilder row: @escaping (Item) -> Row) {
        self.empty = empty
        self.action = action.map { (title: $0.0, run: $0.1) }
        self.isBlank = isBlank
        _model = State(initialValue: PagedListModel(fetch: fetch))
        self.row = row
    }

    var body: some View {
        Group {
            ForEach(model.items) { item in
                row(item).task { if item.id == model.items.last?.id { await model.loadMore() } }
            }
            if let code = model.forbidden {
                Text(forbiddenText(code)).font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
            } else if model.failed {
                Text("page.failed").font(KursbulFont.body)
                Button("action.retry") { Task { await model.loadMore() } }
            } else if model.isLoading {
                ProgressView().frame(maxWidth: .infinity)
            } else if model.items.isEmpty {
                Text(empty).font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                if let action { FilledButton(action.title, action: action.run) }
            }
        }
        // Not `.task`: the first row is replaced as soon as the load starts, and that would cancel it.
        .onAppear {
            Task {
                await model.loadIfNeeded()
                if model.isKnownEmpty { isBlank?.wrappedValue = true }
            }
        }
    }
}

/// A list is read again when its query or its reload number changes.
struct ListKey<Query: Hashable>: Hashable {
    let query: Query
    let reload: Int

    init(_ query: Query, _ reload: Int) {
        self.query = query
        self.reload = reload
    }
}

func shortDate(_ date: Date?) -> String {
    date?.appText(date: .abbreviated, time: .omitted) ?? ""
}

/// "label  value" row.
/// "Label … value": the value is what people read, so it is the darker of the two.
struct ValueRow: View {
    private let label: Text
    private let value: String

    init(label: LocalizedStringKey, value: String) {
        self.label = Text(label)
        self.value = value
    }

    init(verbatim label: String, value: String) {
        self.label = Text(verbatim: label)
        self.value = value
    }

    var body: some View {
        LabeledContent {
            Text(value).foregroundStyle(KursbulColor.ink).multilineTextAlignment(.trailing)
        } label: {
            label.foregroundStyle(KursbulColor.muted)
        }
        .font(KursbulFont.body)
    }
}

/// A list opened a detail and came back: read it again, because the detail may have changed it.
private struct ReloadOnReturn: ViewModifier {
    @Binding var token: Int
    @State private var appeared = false

    func body(content: Content) -> some View {
        content.onAppear {
            if appeared { token += 1 }
            appeared = true
        }
    }
}

extension View {
    func reloadOnReturn(_ token: Binding<Int>) -> some View { modifier(ReloadOnReturn(token: token)) }
}
