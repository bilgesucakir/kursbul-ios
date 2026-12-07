import SwiftUI

/// The Kurum paneli (web `docs/sides/provider.md` section 7): Özet, Kurslar, Başvurular, Mesajlar, Kurum.
/// Profilim and Kurs ara are reached from the Özet screen.
struct PanelTabView: View {
    enum Tab: Hashable {
        case overview, courses, applications, messages, kurum
    }

    @State private var selection: Tab = .overview

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { PanelOverviewView() }
                .tabItem { Label("panel.tab.overview", systemImage: "rectangle.grid.2x2") }
                .tag(Tab.overview)
            NavigationStack { PlaceholderScreen(title: "panel.tab.courses", systemImage: "books.vertical") }
                .tabItem { Label("panel.tab.courses", systemImage: "books.vertical") }
                .tag(Tab.courses)
            NavigationStack { PlaceholderScreen(title: "panel.tab.applications", systemImage: "tray.full") }
                .tabItem { Label("panel.tab.applications", systemImage: "tray.full") }
                .tag(Tab.applications)
            NavigationStack { MessagesView() }
                .tabItem { Label("tab.messages", systemImage: "bubble.left.and.bubble.right") }
                .tag(Tab.messages)
            NavigationStack { KurumView() }
                .tabItem { Label("panel.tab.kurum", systemImage: "building.2") }
                .tag(Tab.kurum)
        }
    }
}

/// Özet, with the search icon (Kurs ara) and the avatar (Profilim) in the toolbar.
struct PanelOverviewView: View {
    @State private var showsSearch = false
    @State private var showsProfile = false

    var body: some View {
        PlaceholderScreen(title: "panel.tab.overview", systemImage: "rectangle.grid.2x2")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showsSearch = true
                    } label: {
                        Label("panel.searchCourses", systemImage: "magnifyingglass")
                    }
                    Button {
                        showsProfile = true
                    } label: {
                        Label("tab.profile", systemImage: "person.crop.circle")
                    }
                }
            }
            .sheet(isPresented: $showsSearch) {
                NavigationStack {
                    SearchView()
                        .toolbar { CloseToolbarItem() }
                }
            }
            .sheet(isPresented: $showsProfile) {
                NavigationStack {
                    ProfileView(showsUserPages: false)
                        .toolbar { CloseToolbarItem() }
                }
            }
    }
}

/// The Kurum tab: its pages plus İstatistikler, so the bar keeps five tabs.
struct KurumView: View {
    private struct Page: Identifiable {
        let id: String
        let title: LocalizedStringKey
        let systemImage: String
    }

    private let pages: [Page] = [
        Page(id: "info", title: "kurum.info", systemImage: "info.circle"),
        Page(id: "locations", title: "kurum.locations", systemImage: "mappin.and.ellipse"),
        Page(id: "team", title: "kurum.team", systemImage: "person.2"),
        Page(id: "membership", title: "kurum.membership", systemImage: "checkmark.seal"),
        Page(id: "settings", title: "kurum.settings", systemImage: "gearshape"),
        Page(id: "stats", title: "kurum.stats", systemImage: "chart.bar"),
    ]

    var body: some View {
        List(pages) { page in
            NavigationLink {
                PlaceholderScreen(title: page.title, systemImage: page.systemImage)
            } label: {
                Label(page.title, systemImage: page.systemImage)
                    .font(KursbulFont.body)
                    .frame(minHeight: KursbulSpacing.tapTarget)
            }
        }
        .navigationTitle("panel.tab.kurum")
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
