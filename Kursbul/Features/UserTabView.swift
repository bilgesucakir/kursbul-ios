import SwiftUI

/// The user side (web `docs/sides/user.md` section 3): Ara, Kurslarım, Başvurularım, Mesajlar, Profil.
/// Kaydettiklerim and Kampanyalar are inside Profil; Bildirimler opens from the bell on Ara and Kurslarım.
/// Each tab has its own navigation stack.
struct UserTabView: View {
    enum Tab: Hashable {
        case search, myCourses, applications, messages, profile
    }

    @Environment(AppModel.self) private var appModel
    @State private var selection: Tab = .search
    @State private var saved = SavedCourses()
    @State private var badge = UnreadBadge()

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack {
                SearchView().toolbar { ToolbarItem(placement: .topBarLeading) { NotificationBell(destination: userDestination) } }
            }
            .tabItem { Label("tab.search", systemImage: "magnifyingglass") }
            .tag(Tab.search)
            NavigationStack {
                MyCoursesView().toolbar { ToolbarItem(placement: .topBarLeading) { NotificationBell(destination: userDestination) } }
            }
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
        .environment(saved)
        .environment(badge)
        .environment(\.publicActions, PublicActions(canSaveAndApply: true))
        .task { await badge.poll(appModel.api) }
    }
}

/// What a notification opens on the user side.
@MainActor
func userDestination(_ target: NotificationTarget) -> AnyView? {
    switch target {
    case .application(let id): AnyView(UserApplicationPage(applicationId: id))
    case .conversation(let id): AnyView(UserThreadScreen(conversationId: id))
    case .courseSpace(let id): AnyView(UserCourseSpaceView(courseId: id, courseName: ""))
    case .course(let id): AnyView(PublicCoursePage(courseId: id))
    }
}
