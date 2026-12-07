import SwiftUI

/// A screen that is not built yet: its title and a short note. Replaced feature by feature.
struct PlaceholderScreen: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text("placeholder.message")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KursbulColor.background)
        .navigationTitle(title)
    }
}
