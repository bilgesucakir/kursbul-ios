import KursbulKit
import SwiftUI

/// The Kurum dock: Kurs ara, Kurum paneli (landing), Bildirimler, Profil.
struct PanelTabView: View {
    enum Tab: Hashable {
        case search, panel, notifications, profile
    }

    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var selection: Tab = .panel
    @State private var saved = SavedCourses()
    @State private var badge = UnreadBadge()

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { SearchView() }
                .tabItem { Label("tab.kursAra", systemImage: "magnifyingglass") }
                .tag(Tab.search)
            NavigationStack { PanelOverviewView(account: account) }
                .tabItem { Label("tab.panel", systemImage: "building.2") }
                .tag(Tab.panel)
            NavigationStack { KurumNotificationsView(account: account) }
                .tabItem { Label("tab.notifications", systemImage: "bell") }
                .badge(badge.count)
                .tag(Tab.notifications)
            NavigationStack { ProfileView(showsUserPages: false) }
                .tabItem { Label("tab.profile", systemImage: "person.crop.circle") }
                .tag(Tab.profile)
        }
        .environment(saved)
        .environment(badge)
        .environment(\.publicActions, PublicActions(canSaveAndApply: false))
        .task { await badge.poll(appModel.api) }
    }
}

/// Bildirimler on the Kurum side: links open the panel pages of the account's kurum.
private struct KurumNotificationsView: View {
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var provider: ProviderSummary?

    var body: some View {
        NotificationsView { target in
            guard let provider else { return nil }
            switch target {
            case .application(let id): return AnyView(PanelRouteView(route: .application(id), provider: provider))
            case .conversation(let id): return AnyView(PanelRouteView(route: .thread(id), provider: provider))
            case .course(let id), .courseSpace(let id): return AnyView(PanelRouteView(route: .course(id), provider: provider))
            }
        }
        .task {
            guard provider == nil else { return }
            provider = try? await appModel.api.send(ProviderAPI.forAccount(account.id))
        }
    }
}

/// Kurum Paneli landing: the provider name, then what needs attention, then the provider pages.
struct PanelOverviewView: View {
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var model: PanelOverviewModel?

    var body: some View {
        List {
            if let model {
                content(model)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            if readyProvider != nil {
                Section("panel.pages") {
                    ForEach(PanelPageID.allCases) { page in
                        NavigationLink(value: PanelRoute.page(page)) {
                            Label(page.title, systemImage: page.systemImage)
                                .font(KursbulFont.body)
                                .frame(minHeight: KursbulSpacing.tapTarget)
                        }
                    }
                }
            }
        }
        .navigationDestination(for: PanelRoute.self) { route in
            if let provider = readyProvider { PanelRouteView(route: route, provider: provider) }
        }
        .navigationTitle("panel.title")
        .task {
            let created = model ?? PanelOverviewModel(accountId: account.id, api: appModel.api)
            model = created
            await created.load()
        }
        .refreshable { await model?.load() }
    }

    private var readyProvider: ProviderSummary? {
        if case .ready(let provider)? = model?.provider { return provider }
        return nil
    }

    @ViewBuilder
    private func content(_ model: PanelOverviewModel) -> some View {
        switch model.provider {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed:
            Section {
                Text("panel.failed")
                Button("action.retry") { Task { await model.load() } }
            }
        case .noProvider:
            Section {
                ContentUnavailableView("panel.noProvider.title", systemImage: "building.2",
                                       description: Text("panel.noProvider.message"))
            }
            NoProviderActions { await model.load() }
        case .ready(let provider):
            Section { Text(provider.name).font(KursbulFont.body.bold()) }
            ForEach(PanelGroup.allCases, id: \.self) { group in
                groupSection(group, model)
            }
            if model.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("panel.empty.title").font(KursbulFont.body.bold())
                        Text("panel.empty.hint").font(KursbulFont.body).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func groupSection(_ group: PanelGroup, _ model: PanelOverviewModel) -> some View {
        let lines = model.lines(in: group)
        if !lines.isEmpty || model.hasFailed(group) || model.isLoading(group) {
            Section(group.title) {
                ForEach(lines) { line in
                    NavigationLink(value: line.destination.route) {
                        VStack(alignment: .leading, spacing: 4) {
                            line.fact.text.font(KursbulFont.body)
                            Text(line.action.title).font(KursbulFont.body).foregroundStyle(.tint)
                        }
                        .frame(minHeight: KursbulSpacing.tapTarget, alignment: .leading)
                    }
                }
                if model.isLoading(group) { ProgressView().frame(maxWidth: .infinity) }
                if model.hasFailed(group) {
                    Text("panel.sectionFailed").font(KursbulFont.body).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private extension PanelGroup {
    var title: LocalizedStringKey {
        switch self {
        case .waiting: "panel.group.waiting"
        case .courses: "panel.group.courses"
        case .provider: "panel.group.provider"
        }
    }
}

private extension OverviewAction {
    var title: LocalizedStringKey {
        switch self {
        case .toApplications: "action.toApplications"
        case .toMessages: "action.toMessages"
        case .finish: "action.finish"
        case .open: "action.open"
        case .toCourses: "action.toCourses"
        case .fix: "action.fix"
        case .toLocations: "action.toLocations"
        case .toMembership: "action.toMembership"
        }
    }
}

private extension OverviewFact {
    var text: Text {
        func day(_ date: Date) -> String { date.formatted(date: .long, time: .omitted) }
        switch self {
        case .newApplications(let n): return Text("fact.newApplications \(n)")
        case .tryouts(let n): return Text("fact.tryouts \(n)")
        case .unreadThreads(let n, let more): return more ? Text("fact.unreadMore \(n)") : Text("fact.unread \(n)")
        case .draftCourse(let name): return Text("fact.draftCourse \(name)")
        case .draftCourses(let n): return Text("fact.draftCourses \(n)")
        case .notAccepting(let name): return Text("fact.notAccepting \(name)")
        case .notAcceptingMany(let n): return Text("fact.notAcceptingMany \(n)")
        case .noPin(let name): return Text("fact.noPin \(name)")
        case .noPins(let n): return Text("fact.noPins \(n)")
        case .freePeriodEnds(let date): return Text("fact.freePeriodEnds \(day(date))")
        case .membershipEnds(let date): return Text("fact.membershipEnds \(day(date))")
        case .membershipGrace: return Text("fact.membershipGrace")
        case .noMembership: return Text("fact.noMembership")
        }
    }
}

/// "Kapat" for a screen shown in a sheet.
private struct CloseButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button("action.close") { dismiss() }
    }
}

struct CloseToolbarItem: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            CloseButton()
        }
    }
}
