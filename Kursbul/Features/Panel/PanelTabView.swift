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
    @State private var plan = PanelPlan()

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { SearchView() }
                .tabItem { TabLabel("tab.kursAra", symbol: "magnifyingglass", selected: selection == .search) }
                .tag(Tab.search)
            NavigationStack { PanelOverviewView(account: account) }
                .tabItem { TabLabel("tab.panel", symbol: "building.2", selected: selection == .panel) }
                .tag(Tab.panel)
            NavigationStack { KurumNotificationsView(account: account) }
                .tabItem { TabLabel("tab.notifications", symbol: "bell", selected: selection == .notifications) }
                .badge(badge.count)
                .tag(Tab.notifications)
            NavigationStack { ProfileView(showsUserPages: false) }
                .tabItem { TabLabel("tab.profile", symbol: "person", selected: selection == .profile) }
                .tag(Tab.profile)
        }
        .opensPushes(manager: true, badge: badge) { AnyView(KurumPushPage(target: $0, account: account)) }
        .environment(saved)
        .environment(badge)
        .environment(plan)
        .environment(\.publicActions, PublicActions(canSaveAndApply: false))
        .task { await badge.poll(appModel.api) }
        .task { await AppPermissions.askNotifications() }
    }
}

/// The panel page a notification opens.
@MainActor
private func panelDestination(_ target: NotificationTarget, provider: ProviderSummary) -> PanelRouteView? {
    switch target {
    case .application(let id): PanelRouteView(route: .application(id), provider: provider)
    case .conversation(let id): PanelRouteView(route: .thread(id), provider: provider)
    case .course(let id), .courseSpace(let id, _): PanelRouteView(route: .course(id), provider: provider)
    // Only users follow branches.
    case .search: nil
    }
}

/// The panel page of a tapped push; it reads the account's kurum first.
private struct KurumPushPage: View {
    let target: NotificationTarget
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var provider: ProviderSummary?
    @State private var failed = false

    var body: some View {
        Group {
            if let provider {
                panelDestination(target, provider: provider)
                    .navigationDestination(for: PanelRoute.self) { PanelRouteView(route: $0, provider: provider) }
            } else {
                KursbulList {
                    if failed {
                        Section {
                            Text("panel.failed")
                            Button("action.retry") { Task { await load() } }
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard provider == nil else { return }
        failed = false
        provider = try? await appModel.api.send(ProviderAPI.forAccount(account.id))
        failed = provider == nil
    }
}

/// Bildirimler on the Kurum side: links open the panel pages of the account's kurum.
private struct KurumNotificationsView: View {
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var provider: ProviderSummary?

    var body: some View {
        // Captured here, so the rows become links as soon as the kurum is read.
        NotificationsView { [provider] target in
            provider.flatMap { panelDestination(target, provider: $0) }.map { AnyView($0) }
        }
        .navigationDestination(for: PanelRoute.self) { route in
            if let provider { PanelRouteView(route: route, provider: provider) }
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
    @Environment(PanelPlan.self) private var plan
    @State private var model: PanelOverviewModel?

    var body: some View {
        KursbulList {
            if let model {
                content(model)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            if readyProvider != nil {
                pages("panel.pages.manage", PanelPageID.manage)
                pages("panel.pages.kurum", PanelPageID.kurum)
            }
        }
        .navigationDestination(for: PanelRoute.self) { route in
            if let provider = readyProvider { PanelRouteView(route: route, provider: provider) }
        }
        .pageTitle("panel.title")
        .task {
            let created = model ?? PanelOverviewModel(accountId: account.id, api: appModel.api)
            model = created
            await created.load()
            if let provider = readyProvider { await plan.load(appModel.api, provider.id) }
        }
        .refreshable {
            await model?.load()
            if let provider = readyProvider { await plan.load(appModel.api, provider.id) }
        }
    }

    private func pages(_ title: LocalizedStringKey, _ list: [PanelPageID]) -> some View {
        Section {
            ForEach(list.filter { PlanRules.shows($0, role: readyProvider?.myRole, in: plan.membership) }) { page in
                NavigationLink(value: PanelRoute.page(page)) {
                    Label { Text(page.title).foregroundStyle(KursbulColor.ink) } icon: {
                        Image(systemName: page.systemImage).foregroundStyle(KursbulColor.primary)
                    }
                    .font(KursbulFont.body)
                    .rowCount(page == .applications ? newApplications : 0)
                }
                .compactRow()
            }
        } header: { SectionHeading(title) }
    }

    private var newApplications: Int {
        (model?.lines(in: .waiting) ?? []).lazy.compactMap { if case .newApplications(let n) = $0.fact { n } else { nil } }.first ?? 0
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
            Section {
                HStack(spacing: KursbulSpacing.s3) {
                    LogoSquare(name: provider.name, url: provider.logo?.urls?.small, color: kurumColor(provider.id))
                    VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                        Text(provider.name).font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                        if let role = provider.myRole { Text(role.title).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                    }
                }
                .accessibilityElement(children: .combine)
                if let code = plan.membership?.planCode, plan.membership?.state != MembershipState.none {
                    NavigationLink(value: PanelRoute.page(.membership)) {
                        LabeledContent("panel.plan") { Text(verbatim: catalogText("membership.plan." + code, fallback: code)) }
                    }
                    .compactRow()
                }
            }
            ForEach(PanelGroup.allCases, id: \.self) { group in
                groupSection(group, model)
            }
            if model.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                        Text("panel.empty.title").font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                        Text("panel.empty.hint").font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func groupSection(_ group: PanelGroup, _ model: PanelOverviewModel) -> some View {
        let lines = model.lines(in: group)
        if !lines.isEmpty || model.hasFailed(group) || model.isLoading(group) {
            Section {
                ForEach(lines) { line in
                    NavigationLink(value: line.destination.route) {
                        line.fact.text
                            .font(KursbulFont.body)
                            .foregroundStyle(KursbulColor.ink)
                    }
                    .compactRow()
                    .accessibilityHint(Text(line.action.title))
                }
                if model.isLoading(group) { ProgressView().frame(maxWidth: .infinity) }
                if model.hasFailed(group) {
                    Text("panel.sectionFailed").font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                }
            } header: { SectionHeading(group.title) }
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
        func day(_ date: Date) -> String { date.appText(date: .long, time: .omitted) }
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
    var placement: ToolbarItemPlacement = .cancellationAction

    var body: some ToolbarContent {
        ToolbarItem(placement: placement) {
            CloseButton()
        }
    }
}
