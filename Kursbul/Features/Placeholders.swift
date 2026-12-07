import SwiftUI

// Empty screens of step iOS 0. Each moves to its own feature folder (Search/, MyCourses/, …) with its
// `@Observable` model when it is built (STATUS steps iOS 3 and iOS 4).

/// Keşfet / Kurs ara: filters, list, map, course page.
struct SearchView: View {
    var body: some View {
        PlaceholderScreen(title: "tab.discover", systemImage: "magnifyingglass")
    }
}

/// Kurslarım and each course's Kurs alanı.
struct MyCoursesView: View {
    var body: some View {
        PlaceholderScreen(title: "tab.myCourses", systemImage: "books.vertical")
    }
}

/// Başvurularım.
struct ApplicationsView: View {
    var body: some View {
        PlaceholderScreen(title: "tab.myApplications", systemImage: "doc.text")
    }
}

/// Mesajlar (both sides).
struct MessagesView: View {
    var body: some View {
        PlaceholderScreen(title: "tab.messages", systemImage: "bubble.left.and.bubble.right")
    }
}

/// Profilim. On the user side it also holds Kaydettiklerim and Kampanyalar.
struct ProfileView: View {
    let showsUserPages: Bool
    @Environment(AppModel.self) private var appModel

    var body: some View {
        List {
            if showsUserPages {
                Section {
                    NavigationLink {
                        PlaceholderScreen(title: "profile.saved", systemImage: "bookmark")
                    } label: {
                        Label("profile.saved", systemImage: "bookmark")
                    }
                    NavigationLink {
                        PlaceholderScreen(title: "profile.promotions", systemImage: "tag")
                    } label: {
                        Label("profile.promotions", systemImage: "tag")
                    }
                }
            }
            Section {
                Button("profile.signOut") {
                    Task { await appModel.signOut() }
                }
                .frame(minHeight: KursbulSpacing.tapTarget)
            }
        }
        .font(KursbulFont.body)
        .navigationTitle("tab.profile")
    }
}
