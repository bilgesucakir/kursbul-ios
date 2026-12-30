import KursbulKit
import SwiftUI

// Hesap (web `views/account/*`): the hub and what every page of the area shares.

/// A text for the errors the account pages expect; anything else gets the general text.
func accountErrorText(_ error: APIError) -> LocalizedStringResource {
    switch error.code?.rawValue {
    case "INVALID_CREDENTIALS", "REAUTHENTICATION_FAILED": "acct.err.password"
    case "WEAK_PASSWORD": "validation.passwordWeak"
    case "INVALID_OR_EXPIRED_CODE": "acct.err.code"
    case "PASSWORD_REAUTH_REQUIRED": "acct.err.reauth"
    case "IDENTITY_IN_USE": "acct.err.identityInUse"
    case "METHOD_ALREADY_LINKED": "acct.err.alreadyLinked"
    case "LAST_LOGIN_METHOD": "acct.err.lastMethod"
    case "PASSWORD_NOT_UNLINKABLE": "acct.err.passwordNotUnlinkable"
    case "SOLE_PROVIDER_OWNER": "acct.err.soleOwner"
    case "INVALID_PHONE": "acct.err.phone"
    case "UNKNOWN_BRANCH": "acct.err.branch"
    case "INVALID_SOCIAL_TOKEN": "acct.err.social"
    case "HOME_LOCATION_INCOMPLETE": "acct.home.incomplete"
    case "UNKNOWN_CITY", "UNKNOWN_DISTRICT": "act.err.unknownPlace"
    default: error.message
    }
}

/// The error line under a form.
struct AccountErrorText: View {
    let error: APIError?

    var body: some View {
        if let error {
            Text(accountErrorText(error)).font(KursbulFont.body).foregroundStyle(KursbulColor.error)
        }
    }
}

/// A list with actions (sessions, sign-in methods, blocked kurums): the same loading, failure and error rows everywhere.
struct ManagedListSection<Item: Sendable & Identifiable, Row: View>: View where Item.ID: Hashable {
    /// Nil when the page's own title already says it.
    var title: LocalizedStringKey?
    let empty: LocalizedStringKey
    let model: ManagedListModel<Item>
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        Section {
            switch model.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .forbidden(let code):
                Text(forbiddenText(code)).font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
            case .failed:
                Text("page.failed").font(KursbulFont.body)
                Button("action.retry") { Task { await model.load() } }
            case .loaded(let items):
                if items.isEmpty {
                    Text(empty).font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                } else {
                    ForEach(items) { row($0) }
                }
            }
            AccountErrorText(error: model.actionError)
        } header: {
            if let title { SectionHeading(title) }
        }
        .task { await model.loadIfNeeded() }
    }
}

/// "Doğrulandı" / "Doğrulanmadı" next to the email.
struct VerifiedPill: View {
    let verified: Bool

    var body: some View {
        HStack(spacing: KursbulSpacing.s1) {
            Image(systemName: verified ? "checkmark.seal.fill" : "exclamationmark.triangle.fill").accessibilityHidden(true)
            Text(verified ? "acct.verified" : "acct.notVerified")
        }
            .font(KursbulFont.small)
            .foregroundStyle(verified ? KursbulColor.success : KursbulColor.warning)
    }
}

/// Profilim, as the account button opens it. On the user side it also holds Kaydettiklerim.
struct ProfileView: View {
    let showsUserPages: Bool
    @Environment(AppModel.self) private var appModel

    var body: some View {
        AccountHub(api: appModel.api, showsUserPages: showsUserPages)
    }
}

private struct AccountHub: View {
    let api: APIClient
    let showsUserPages: Bool
    @Environment(AppModel.self) private var appModel
    @State private var model: ResourceModel<AccountResponse>
    @State private var appeared = false
    @State private var legal: LegalVersions?

    init(api: APIClient, showsUserPages: Bool) {
        self.api = api
        self.showsUserPages = showsUserPages
        // The account id is in the session; the hub reads the account it belongs to.
        _model = State(initialValue: ResourceModel {
            guard let id = await api.session.account?.accountId else { throw APIError.notSignedIn }
            return try await api.send(AccountAPI.account(id))
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            if case .loaded(let account) = model.state { ProfileHead(account: account) }
            list
        }
        .background(KursbulColor.background)
        .pageTitle("tab.profile")
        .task { await model.loadIfNeeded() }
        .task { if legal == nil { legal = try? await api.send(LegalAPI.versions()) } }
        .onAppear {
            // Back from a page that may have changed the account (name, email).
            if appeared { Task { await model.load() } }
            appeared = true
        }
    }

    private var list: some View {
        KursbulList {
            switch model.state {
            case .loading:
                Section { ProgressView().frame(maxWidth: .infinity) }
            case .forbidden, .failed:
                Section {
                    Text("page.failed").font(KursbulFont.body)
                    Button("action.retry") { Task { await model.load() } }
                }
            case .loaded(let account):
                sections(account)
            }
            AppearanceSection()
            LegalSection(versions: legal)
            Section {
                Button("profile.signOut", role: .destructive) { Task { await appModel.signOut() } }
                    .compactRow()
            }
        }
        .refreshable { await model.load() }
    }

    @ViewBuilder private func sections(_ account: AccountResponse) -> some View {
        Section {
            if showsUserPages {
                NavigationLink { SavedCoursesView() } label: { MenuLabel("profile.saved", symbol: "heart", color: CourseType.art.color) }
            }
            NavigationLink { ProfileEditPage(api: api, account: account) } label: {
                MenuLabel("acct.profile", symbol: "person.text.rectangle", color: CourseType.education.color)
            }
            if account.accountType == .user {
                NavigationLink { InterestsPage(api: api, accountId: account.id) } label: {
                    MenuLabel("acct.interests", symbol: "star", color: CourseType.music.color)
                }
            }
            NavigationLink { NotificationSwitchesPage(api: api, account: account) } label: {
                MenuLabel("acct.notifications", symbol: "bell", color: CourseType.craftsHobbies.color)
            }
            if account.accountType == .user {
                NavigationLink { BlockedPage(api: api, accountId: account.id) } label: {
                    MenuLabel("acct.blocked", symbol: "nosign", color: CourseType.art.color)
                }
            }
        }
        Section {
            NavigationLink { SecurityPage(api: api, account: account) } label: {
                MenuLabel("acct.security", symbol: "lock", color: CourseType.sports.color)
            }
            NavigationLink { SignInMethodsPage(api: api, account: account) } label: {
                MenuLabel("acct.methods", symbol: "person.badge.key", color: CourseType.education.color)
            }
            NavigationLink { DataPage(api: api, account: account) } label: {
                MenuLabel("acct.data", symbol: "externaldrive", color: CourseType.craftsHobbies.color)
            }
        }
    }
}

/// Destek, then the terms and the privacy notice, open to read at any time (the App Store asks for the notice inside the app).
/// The addresses of the texts come from the API, as in the web's footer; without an answer their rows are left out.
private struct LegalSection: View {
    let versions: LegalVersions?

    var body: some View {
        Section {
            row("legal.support", symbol: "questionmark.circle", color: CourseType.education.color, WebPages.support)
            if let versions {
                row("legal.privacy", symbol: "hand.raised", color: CourseType.sports.color, address(versions.privacy))
                row("legal.terms", symbol: "doc.text", color: CourseType.music.color, address(versions.terms))
            }
        }
    }

    private func address(_ document: LegalDocument) -> URL? { safeURL(Locale.app.isTurkish ? document.urlTr : document.urlEn) }

    @ViewBuilder private func row(_ title: LocalizedStringKey, symbol: String, color: Color, _ url: URL?) -> some View {
        if let url {
            Link(destination: url) { MenuLabel(title, symbol: symbol, color: color) }
                .foregroundStyle(KursbulColor.ink)
        }
    }
}

/// The person on the navy head, as on the web's account area.
private struct ProfileHead: View {
    let account: AccountResponse
    @ScaledMetric(relativeTo: .headline) private var size = KursbulSpacing.logo

    var body: some View {
        let name = "\(account.firstName) \(account.lastName)"
        HStack(spacing: KursbulSpacing.s3) {
            Text(initials(name))
                .font(KursbulFont.item)
                .foregroundStyle(KursbulColor.onType)
                .frame(width: size, height: size)
                .background(CourseType.music.color, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                Text(name).font(KursbulFont.section)
                Text(account.email).font(KursbulFont.small).opacity(0.8)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, KursbulSpacing.s4)
        .padding(.top, KursbulSpacing.s2)
        .padding(.bottom, KursbulSpacing.s4)
        .background(KursbulColor.band)
        .accessibilityElement(children: .combine)
    }
}
