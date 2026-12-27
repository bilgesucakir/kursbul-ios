import KursbulKit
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
                GuestRootView()
            case .socialSignup(let prefill):
                SocialSignupView(appModel: appModel, prefill: prefill)
            case .verifyEmail(let account):
                NavigationStack { VerifyEmailView(account: account) }
            case .legalUpdate(let account):
                NavigationStack { LegalUpdateView(account: account) }
            case .userSide:
                UserTabView()
            case .kurumSide(let account):
                PanelTabView(account: account)
            case .unsupportedAccount:
                UnsupportedAccountView()
            case .offline:
                OfflineView()
            }
        }
        .animation(nil, value: appModel.phase)
    }
}

/// Signed out: the sign-in screen, with a "Kurslara göz at" link that opens Ara in a sheet (owner 2026-12-13).
/// Guests get no tab bar. Save, apply and message in the sheet close it and leave the person on sign-in.
private struct GuestRootView: View {
    @Environment(AppModel.self) private var appModel
    @State private var browsing = false

    var body: some View {
        SignedOutView(appModel: appModel, onBrowse: { browsing = true })
            .sheet(isPresented: $browsing) { GuestBrowseView() }
            .onChange(of: appModel.authPrompt) { _, prompt in
                guard prompt != nil else { return }
                browsing = false
                appModel.authPrompt = nil
            }
    }
}

/// Ara for a guest, in a sheet: filters on the left, Kapat on the right, the search field at the bottom.
/// Course and kurum pages are public; save, apply and message show a popup (Giriş yap / Vazgeç), and
/// Giriş yap closes the sheet back to the sign-in screen. Şikayet et is not shown to guests.
private struct GuestBrowseView: View {
    private static func message(_ action: AppModel.GuestAction) -> LocalizedStringKey {
        switch action {
        case .save: "guest.save"
        case .apply: "guest.apply"
        case .message: "guest.message"
        }
    }

    @Environment(AppModel.self) private var appModel
    @State private var saved = SavedCourses()

    var body: some View {
        @Bindable var appModel = appModel
        NavigationStack {
            SearchView().toolbar { CloseToolbarItem(placement: .topBarTrailing) }
        }
        .alert(item: $appModel.guestAction) { action in
            Alert(title: Text(Self.message(action)),
                  primaryButton: .default(Text("signIn.submit")) { appModel.askToSignIn(.signIn) },
                  secondaryButton: .cancel(Text("action.cancel")))
        }
        .environment(saved)
        .environment(\.publicActions, PublicActions(canSaveAndApply: false, isGuest: true))
        .environment(\.lively, true)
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
            .filledStyle()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KursbulColor.background)
    }
}
