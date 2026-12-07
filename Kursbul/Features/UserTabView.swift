import SwiftUI

/// The user side (web `docs/sides/user.md` section 3): Keşfet, Kurslarım, Başvurularım, Mesajlar, Profilim.
/// Kaydettiklerim and Kampanyalar are inside Profilim. Each tab has its own navigation stack.
struct UserTabView: View {
    enum Tab: Hashable {
        case discover, myCourses, applications, messages, profile
    }

    @State private var selection: Tab = .discover

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { SearchView() }
                .tabItem { Label("tab.discover", systemImage: "magnifyingglass") }
                .tag(Tab.discover)
            NavigationStack { MyCoursesView() }
                .tabItem { Label("tab.myCourses", systemImage: "books.vertical") }
                .tag(Tab.myCourses)
            NavigationStack { ApplicationsView() }
                .tabItem { Label("tab.myApplications", systemImage: "doc.text") }
                .tag(Tab.applications)
            NavigationStack { MessagesView() }
                .tabItem { Label("tab.messages", systemImage: "bubble.left.and.bubble.right") }
                .tag(Tab.messages)
            NavigationStack { ProfileView(showsUserPages: true) }
                .tabItem { Label("tab.profile", systemImage: "person.crop.circle") }
                .tag(Tab.profile)
        }
    }
}
