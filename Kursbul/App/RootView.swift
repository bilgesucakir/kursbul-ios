import SwiftUI

/// Picks the screen for the session: signed out, the user side or the Kurum paneli.
struct RootView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        Group {
            switch appModel.phase {
            case .launching:
                ProgressView()
                    .accessibilityLabel(Text("launch.loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(KursbulColor.background)
            case .signedOut:
                SignedOutView()
            case .userSide:
                UserTabView()
            case .kurumSide:
                PanelTabView()
            case .unsupportedAccount:
                UnsupportedAccountView()
            case .offline:
                OfflineView()
            }
        }
        .animation(nil, value: appModel.phase)
    }
}

private struct OfflineView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        ContentUnavailableView {
            Label("offline.title", systemImage: "wifi.slash")
        } description: {
            Text("offline.message")
        } actions: {
            Button("action.retry") {
                Task { await appModel.restore() }
            }
            .buttonStyle(.borderedProminent)
        }
        .background(KursbulColor.background)
    }
}

private struct UnsupportedAccountView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        ContentUnavailableView {
            Label("unsupportedAccount.title", systemImage: "person.badge.shield.checkmark")
        } description: {
            Text("unsupportedAccount.message")
        } actions: {
            Button("profile.signOut") {
                Task { await appModel.signOut() }
            }
        }
        .background(KursbulColor.background)
    }
}
