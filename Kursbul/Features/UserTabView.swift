import KursbulKit
import SwiftUI

/// The user side (web `docs/sides/user.md` section 3): Ara, Kurslarım, Başvurularım, Mesajlar, Profil.
/// Kaydettiklerim is inside Profil; Bildirimler opens from the bell at the top right of every tab.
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
            NavigationStack { SearchView().withBell() }
            .tabItem { TabLabel("tab.search", symbol: "magnifyingglass", selected: selection == .search) }
            .tag(Tab.search)
            NavigationStack { MyCoursesView().withBell() }
            .tabItem { TabLabel("tab.myCourses", symbol: "book", selected: selection == .myCourses) }
            .tag(Tab.myCourses)
            NavigationStack { ApplicationsView().withBell() }
                .tabItem { TabLabel("tab.myApplications", symbol: "doc.text", selected: selection == .applications) }
                .tag(Tab.applications)
            NavigationStack { MessagesView().withBell() }
                .tabItem { TabLabel("tab.messages", symbol: "bubble.left", selected: selection == .messages) }
                .tag(Tab.messages)
            NavigationStack { ProfileView(showsUserPages: true).withBell() }
                .tabItem { TabLabel("tab.profile", symbol: "person", selected: selection == .profile) }
                .tag(Tab.profile)
        }
        .opensPushes(manager: false, badge: badge, destination: userDestination)
        .environment(saved)
        .environment(badge)
        .environment(\.publicActions, PublicActions(canSaveAndApply: true))
        .environment(\.lively, true)
        .environment(\.openSearch, { selection = .search })
        .task { await badge.poll(appModel.api) }
        .task { await AppPermissions.askOnce() }
    }
}

private extension View {
    /// The bell in the top right corner of every tab; the left one is for the page's filter (owner).
    func withBell() -> some View {
        toolbar { ToolbarItem(placement: .topBarTrailing) { NotificationBell(destination: userDestination) } }
    }
}

/// What a notification opens on the user side.
@MainActor
func userDestination(_ target: NotificationTarget) -> AnyView? {
    switch target {
    case .application(let id): AnyView(UserApplicationPage(applicationId: id))
    case .conversation(let id): AnyView(UserThreadScreen(conversationId: id))
    case .courseSpace(let id, let tab): AnyView(UserCourseSpaceView(courseId: id, courseName: "", tab: tab))
    case .course(let id): AnyView(PublicCoursePage(courseId: id))
    case .search(let branches, let city, let district):
        AnyView(SearchView(request: CourseSearchRequest(branchIds: branches, cityId: city, districtId: district)))
    }
}
