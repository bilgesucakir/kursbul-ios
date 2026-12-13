import KursbulKit
import SwiftUI

// Profil, Bildirim ayarları, İlgi alanlarım, Engellenen kurumlar (web `AccountProfileView`, `AccountNotificationsView`,
// `AccountInterestsView`, `AccountBlockedView`).

struct ProfileEditPage: View {
    @State private var model: ProfileFormModel
    @State private var cities: [City] = []
    @State private var districts: [DistrictResponse] = []
    @State private var neighborhoods: [NeighborhoodResponse] = []
    @Environment(\.openURL) private var openURL
    private let api: APIClient
    private let email: String
    private let verified: Bool

    init(api: APIClient, account: AccountResponse) {
        self.api = api
        _model = State(initialValue: ProfileFormModel(api: api, account: account))
        email = account.email
        verified = account.emailVerified
    }

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                TextField("acct.firstName", text: $model.firstName)
                    .textContentType(.givenName)
                if let issue = model.firstNameIssue { Text(issue.message).foregroundStyle(.red) }
                TextField("acct.lastName", text: $model.lastName)
                    .textContentType(.familyName)
                if let issue = model.lastNameIssue { Text(issue.message).foregroundStyle(.red) }
                TextField("acct.phone", text: $model.phone, prompt: Text("0532 123 45 67"))
                    .textContentType(.telephoneNumber)
                    .keyboardType(.phonePad)
            }
            Section {
                Picker("acct.home.city", selection: $model.homeCityId) {
                    Text("common.none").tag(Int?.none)
                    ForEach(cities) { Text($0.name).tag(Int?.some($0.id)) }
                }
                if model.homeCityId != nil {
                    Picker("acct.home.district", selection: $model.homeDistrictId) {
                        Text("common.choose").tag(Int?.none)
                        ForEach(districts, id: \.id) { Text($0.name ?? "").tag($0.id) }
                    }
                }
                if model.homeDistrictId != nil, !neighborhoods.isEmpty {
                    Picker("acct.home.neighborhood", selection: $model.homeNeighborhoodId) {
                        Text("common.none").tag(Int?.none)
                        ForEach(neighborhoods, id: \.id) { Text($0.name ?? "").tag($0.id) }
                    }
                }
                if model.homeLocationIncomplete {
                    Text("acct.home.incomplete").font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("acct.home")
            } footer: {
                Text("acct.home.hint")
            }
            Section {
                Picker("acct.language.email", selection: $model.language) {
                    Text(verbatim: "Türkçe").tag(AccountLanguage.tr)
                    Text(verbatim: "English").tag(AccountLanguage.en)
                }
                Button("acct.language.app") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .frame(minHeight: KursbulSpacing.tapTarget)
            } header: {
                Text("acct.language")
            } footer: {
                Text("acct.language.hint")
            }
            Section("acct.email") {
                Text(email)
                VerifiedPill(verified: verified)
                Text("acct.emailChangeHint").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                AccountErrorText(error: model.error)
                if model.saved { Text("acct.saved").foregroundStyle(.green) }
                Button {
                    Task { await model.save() }
                } label: {
                    if model.isSaving { ProgressView() } else { Text("acct.save") }
                }
                .frame(minHeight: KursbulSpacing.tapTarget)
                .disabled(model.isSaving || !model.hasChanges)
            }
        }
        .font(KursbulFont.body)
        .navigationTitle("acct.profile")
        .navigationBarTitleDisplayMode(.inline)
        .task { cities = (try? await api.send(ReferenceAPI.cities())) ?? [] }
        .task(id: model.homeCityId) {
            guard let cityId = model.homeCityId else { districts = []; model.homeDistrictId = nil; return }
            districts = (try? await api.send(ReferenceDataEndpoints.districts(cityId: cityId))) ?? []
            if let current = model.homeDistrictId, !districts.contains(where: { $0.id == current }) { model.homeDistrictId = nil }
        }
        .task(id: model.homeDistrictId) {
            guard let districtId = model.homeDistrictId else { neighborhoods = []; model.homeNeighborhoodId = nil; return }
            neighborhoods = (try? await api.send(ReferenceDataEndpoints.neighborhoods(districtId: districtId))) ?? []
            if let current = model.homeNeighborhoodId, !neighborhoods.contains(where: { $0.id == current }) { model.homeNeighborhoodId = nil }
        }
    }
}

struct NotificationSwitchesPage: View {
    @State private var model: NotificationSwitchesModel
    private let manager: Bool

    init(api: APIClient, account: AccountResponse) {
        _model = State(initialValue: NotificationSwitchesModel(api: api, accountId: account.id, accountType: account.accountType))
        manager = account.accountType == .providerManager
    }

    var body: some View {
        @Bindable var model = model
        Form {
            switch model.state {
            case .loading:
                Section { ProgressView().frame(maxWidth: .infinity) }
            case .forbidden, .failed:
                Section {
                    Text("page.failed")
                    Button("action.retry") { Task { await model.load() } }
                }
            case .loaded:
                Section("acct.notif.email") {
                    ForEach(model.types, id: \.self) { type in
                        Toggle(isOn: Binding(get: { model.enabled[type] ?? true }, set: { model.enabled[type] = $0 })) {
                            Text(verbatim: localizedValue("notif." + type + (manager ? ".manager" : ".user")))
                        }
                    }
                }
                Section {
                    AccountErrorText(error: model.error)
                    if model.saved { Text("acct.saved").foregroundStyle(.green) }
                    Button {
                        Task { await model.save() }
                    } label: {
                        if model.isSaving { ProgressView() } else { Text("acct.save") }
                    }
                    .frame(minHeight: KursbulSpacing.tapTarget)
                    .disabled(model.isSaving || !model.hasChanges)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("acct.notif.noteInApp")
                        Text("acct.notif.noteSecurity")
                    }
                }
            }
        }
        .font(KursbulFont.body)
        .navigationTitle("acct.notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.loadIfNeeded() }
    }
}

struct InterestsPage: View {
    @State private var model: InterestsModel
    @State private var query = ""

    init(api: APIClient, accountId: UUID) {
        _model = State(initialValue: InterestsModel(api: api, accountId: accountId))
    }

    private func name(_ branch: ReferenceBranch) -> String {
        Locale.current.language.languageCode?.identifier == "en" ? branch.nameEn : branch.nameTr
    }

    private func shown(_ type: String) -> [ReferenceBranch] {
        model.branches
            .filter { $0.type == type }
            .filter { query.isEmpty || name($0).localizedCaseInsensitiveContains(query) }
            .sorted { name($0).localizedCompare(name($1)) == .orderedAscending }
    }

    private var hintSection: some View {
        Section {
            Text("acct.interests.hint \(model.selected.count) \(InterestsModel.maxInterests)")
                .foregroundStyle(model.limitHit ? Color.red : Color.secondary)
            if model.limitHit { Text("acct.interests.limit").foregroundStyle(.red) }
            AccountErrorText(error: model.error)
            if model.saved { Text("acct.saved").foregroundStyle(.green) }
        }
    }

    @ViewBuilder private func typeSection(_ type: String) -> some View {
        let branches = shown(type)
        if !branches.isEmpty {
            Section {
                ForEach(branches) { branch in branchRow(branch) }
            } header: {
                Text(verbatim: localizedValue("courseType." + type))
            }
        }
    }

    private func branchRow(_ branch: ReferenceBranch) -> some View {
        let isOn = model.selected.contains(branch.id)
        return Button {
            model.toggle(branch.id)
        } label: {
            HStack {
                Text(name(branch))
                Spacer()
                if isOn { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .frame(minHeight: KursbulSpacing.tapTarget)
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    var body: some View {
        List {
            switch model.state {
            case .loading:
                Section { ProgressView().frame(maxWidth: .infinity) }
            case .forbidden(let code):
                Section { Text(forbiddenText(code)).foregroundStyle(.secondary) }
            case .failed:
                Section {
                    Text("page.failed")
                    Button("action.retry") { Task { await model.load() } }
                }
            case .loaded:
                hintSection
                ForEach(InterestsModel.courseTypes, id: \.self) { type in
                    typeSection(type)
                }
            }
        }
        .font(KursbulFont.body)
        .searchable(text: $query, prompt: Text("acct.interests.search"))
        .navigationTitle("acct.interests")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("acct.save") { Task { await model.save() } }
                    .disabled(model.isSaving || !model.hasChanges)
            }
        }
        .task { await model.loadIfNeeded() }
    }
}

struct BlockedPage: View {
    @State private var model: ManagedListModel<BlockedProvider>
    private let api: APIClient
    private let accountId: UUID

    init(api: APIClient, accountId: UUID) {
        self.api = api
        self.accountId = accountId
        _model = State(initialValue: ManagedListModel { try await api.send(AccountSettingsAPI.blocks(accountId)) })
    }

    var body: some View {
        List {
            ManagedListSection(title: "acct.blocked", empty: "acct.blocked.empty", model: model) { row in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.providerName)
                        Text(shortDate(row.blockedAt)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("thread.unblock") {
                        let id = accountId
                        let thread = row.conversationId
                        let api = api
                        Task { await model.run { _ = try await api.send(AccountSettingsAPI.unblock(id, conversationId: thread)) } }
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.isBusy)
                }
                .frame(minHeight: KursbulSpacing.tapTarget)
            }
        }
        .font(KursbulFont.body)
        .navigationTitle("acct.blocked")
        .navigationBarTitleDisplayMode(.inline)
    }
}
