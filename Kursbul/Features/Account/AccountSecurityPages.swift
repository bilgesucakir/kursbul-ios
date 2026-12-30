import AuthenticationServices
import KursbulKit
import SwiftUI

// Güvenlik, Giriş yöntemleri, Verilerim ve hesabı silme (web `AccountSecurityView`, `AccountLoginsView`, `AccountDataView`).

struct SecurityPage: View {
    let api: APIClient
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var password: PasswordChangeModel
    @State private var email: EmailChangeModel
    @State private var resendAt: Date?
    @State private var sessions: ManagedListModel<SessionResponse>

    init(api: APIClient, account: AccountResponse) {
        self.api = api
        self.account = account
        let id = account.id
        _password = State(initialValue: PasswordChangeModel(api: api, accountId: id))
        _email = State(initialValue: EmailChangeModel(api: api, accountId: id, hasPassword: account.hasPassword))
        _sessions = State(initialValue: ManagedListModel { try await api.send(AccountAPI.sessions(id)) })
    }

    var body: some View {
        KursbulList {
            passwordSection
            emailSection
            ManagedListSection(title: "acct.sessions", empty: "acct.sessions.empty", model: sessions) { row in
                sessionRow(row)
            }
            Section {
                Button("acct.sessions.endAll", role: .destructive) {
                    let id = account.id
                    let api = api
                    Task {
                        if await sessions.run({ _ = try await api.send(AccountAPI.revokeAllSessions(id)) }) {
                            await appModel.signOut()
                        }
                    }
                }
                .compactRow()
                .disabled(sessions.isBusy)
            } footer: {
                Text("acct.sessions.endAllHint")
            }
        }
        .font(KursbulFont.body)
        .pageTitle("acct.security")
        .onChange(of: password.done) { _, done in
            // The API ended every session, this one too.
            if done { Task { await appModel.signOut() } }
        }
    }

    @ViewBuilder private var passwordSection: some View {
        @Bindable var password = password
        Section {
            if account.hasPassword {
                SecureField("acct.password.current", text: $password.current).textContentType(.password)
                if password.currentMissing { Text("acct.password.currentRequired").foregroundStyle(KursbulColor.error) }
                SecureField("acct.password.new", text: $password.new).textContentType(.newPassword)
                if let issue = password.newIssue { Text(issue.message).foregroundStyle(KursbulColor.error) }
                AccountErrorText(error: password.error)
                FilledButton("acct.password.change", isBusy: password.isSaving) { Task { await password.submit() } }
            } else {
                Text("acct.password.none").foregroundStyle(KursbulColor.muted)
            }
        } header: {
            SectionHeading("acct.password", isFirst: true)
        } footer: {
            if account.hasPassword { Text("acct.password.endsSessions") }
        }
    }

    @ViewBuilder private var emailSection: some View {
        @Bindable var email = email
        Section {
            Text(account.email)
            if email.changed { Text("acct.email.done").foregroundStyle(KursbulColor.success) }
            switch email.stage {
            case .request:
                TextField("acct.email.new", text: $email.newEmail)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if let issue = email.emailIssue { Text(verbatim: String(localized: issue.message)).foregroundStyle(KursbulColor.error) }
                if email.hasPassword {
                    SecureField("acct.password.current", text: $email.secret).textContentType(.password)
                } else {
                    Button("acct.email.sendOldCode") { Task { await email.sendOldCode() } }
                        .compactRow()
                        .disabled(email.isBusy)
                    if email.oldCodeSent {
                        Text("acct.email.oldCodeSent").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                        TextField("acct.code", text: $email.secret).keyboardType(.numberPad).textContentType(.oneTimeCode)
                    }
                }
                AccountErrorText(error: email.error)
                FilledButton("acct.email.sendCode") { Task { await email.request() } }
                    .disabled(email.isBusy || email.secret.isEmpty || email.newEmail.isEmpty)
            case .confirm:
                Text("acct.email.newCodeSent").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                TextField("acct.code", text: $email.newCode).keyboardType(.numberPad).textContentType(.oneTimeCode)
                AccountErrorText(error: email.error)
                FilledButton("acct.email.confirm") { Task { await email.confirm() } }
                    .disabled(email.isBusy || !EmailChangeModel.isCode(email.newCode))
                if email.canResend {
                    ResendButton("acct.email.resend", until: resendAt, isBusy: email.isBusy) {
                        if await email.resend() { resendAt = ResendButton.next() }
                        resendAt = ResendButton.wait(email.error) ?? resendAt
                    }
                    .onAppear { resendAt = ResendButton.next() }
                }
                Button("action.cancel", role: .cancel) { email.restart() }
            }
        } header: {
            SectionHeading("acct.email.change")
        }
    }

    private func sessionRow(_ row: SessionResponse) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(row.deviceLabel ?? String(localized: "acct.sessions.unknownDevice")).font(KursbulFont.item)
                    if row.current { Text("acct.sessions.current").font(KursbulFont.small).foregroundStyle(KursbulColor.success) }
                }
                if let last = dateTimeText(row.lastUsedAt) {
                    Text("acct.sessions.lastUsed \(last)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
            }
            Spacer()
            if !row.current {
                Button("acct.sessions.end") {
                    let id = account.id
                    let sid = row.id
                    let api = api
                    Task { await sessions.run { _ = try await api.send(AccountAPI.revokeSession(id, sessionId: sid)) } }
                }
                .buttonStyle(.bordered)
                .disabled(sessions.isBusy)
            }
        }
        .frame(minHeight: KursbulSpacing.tapTarget)
    }
}

struct SignInMethodsPage: View {
    let api: APIClient
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var model: ManagedListModel<IdentityResponse>
    @State private var toUnlink: IdentityResponse?
    @State private var appleNonce: AppleNonce?
    @State private var linked = false

    init(api: APIClient, account: AccountResponse) {
        self.api = api
        self.account = account
        let id = account.id
        _model = State(initialValue: ManagedListModel { try await api.send(AccountAPI.identities(id)) })
    }

    private func has(_ method: AuthMethod) -> Bool {
        guard case .loaded(let items) = model.state else { return true }
        return items.contains { $0.method == method }
    }

    private func name(_ method: AuthMethod) -> LocalizedStringKey {
        switch method {
        case .google: "acct.methods.google"
        case .apple: "acct.methods.apple"
        default: "acct.methods.password"
        }
    }

    var body: some View {
        KursbulList {
            ManagedListSection(empty: "acct.methods.empty", model: model) { row in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name(row.method)).font(KursbulFont.item)
                        if let mail = row.providerEmail { Text(mail).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                        if let used = dateTimeText(row.lastUsedAt) {
                            Text("acct.methods.lastUsed \(used)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                        }
                    }
                    Spacer()
                    if row.method == .google || row.method == .apple {
                        Button("acct.methods.unlink", role: .destructive) { toUnlink = row }
                            .buttonStyle(.bordered)
                            .disabled(model.isBusy)
                    }
                }
                .frame(minHeight: KursbulSpacing.tapTarget)
            }
            if linked { Section { Text("acct.methods.linked").foregroundStyle(KursbulColor.success) } }
            if !has(.google) || !has(.apple) {
                KursbulSection("acct.methods.add") {
                    // One row: a row each would put the list's own space between them.
                    VStack(spacing: KursbulSpacing.s3) {
                        if !has(.google), let flow = appModel.googleFlow {
                            GoogleSignInButton(title: "acct.methods.linkGoogle") {
                                link { id, api in _ = try await api.send(AccountSettingsAPI.linkGoogle(id, idToken: try await flow.idToken())) }
                            }
                            .disabled(model.isBusy)
                        }
                        if !has(.apple) {
                            SignInWithAppleButton(.continue) { request in
                                let nonce = AppleNonce.make()
                                appleNonce = nonce
                                request.requestedScopes = [.email]
                                request.nonce = nonce.hashed
                            } onCompletion: { result in
                                guard let nonce = appleNonce, case .success(let credential) = AppleAuth.credential(from: result) else { return }
                                appleNonce = nil
                                link { id, api in _ = try await api.send(AccountSettingsAPI.linkApple(id, credential: credential, nonce: nonce)) }
                            }
                            .signInWithAppleButtonStyle(.white)
                            .frame(height: AuthShape.height)
                            .providerButton()
                            .disabled(model.isBusy)
                        }
                    }
                }
            }
        }
        .font(KursbulFont.body)
        .pageTitle("acct.methods")
        .confirmationDialog("acct.methods.unlink.title", isPresented: Binding(get: { toUnlink != nil }, set: { if !$0 { toUnlink = nil } }),
                            titleVisibility: .visible, presenting: toUnlink) { row in
            Button("acct.methods.unlink", role: .destructive) {
                let id = account.id
                let api = api
                Task {
                    if await model.run({ _ = try await api.send(AccountAPI.unlinkIdentity(id, identityId: row.id)) }) { linked = false }
                }
            }
        } message: { _ in
            Text("acct.methods.unlink.message")
        }
    }

    private func link(_ action: @escaping @Sendable (UUID, APIClient) async throws -> Void) {
        let id = account.id
        let api = api
        Task {
            if await model.run({ try await action(id, api) }) { linked = true }
        }
    }
}

struct DataPage: View {
    let api: APIClient
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var exportURL: URL?
    @State private var exporting = false
    @State private var exportError: APIError?
    @State private var delete: DeleteAccountModel
    @State private var showDelete = false

    init(api: APIClient, account: AccountResponse) {
        self.api = api
        self.account = account
        _delete = State(initialValue: DeleteAccountModel(api: api, accountId: account.id, hasPassword: account.hasPassword))
    }

    var body: some View {
        KursbulList {
            Section {
                Text("acct.data.text")
                if let exportURL {
                    ShareLink(item: exportURL) { Label("acct.data.share", systemImage: "square.and.arrow.up") }
                        .compactRow()
                    Text("acct.data.downloaded").font(KursbulFont.small).foregroundStyle(KursbulColor.success)
                }
                AccountErrorText(error: exportError)
                Button {
                    Task { await export() }
                } label: {
                    if exporting { ProgressView() } else { Text("acct.data.download") }
                }
                .compactRow()
                .disabled(exporting)
            } header: {
                SectionHeading("acct.data.downloadTitle", isFirst: true)
            }
            Section {
                Text("acct.delete.text")
                if account.accountType == .providerManager { Text("acct.delete.soleOwner").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                Button("acct.delete.button", role: .destructive) { showDelete = true }
                    .compactRow()
            } header: {
                SectionHeading("acct.delete.title")
            }
        }
        .font(KursbulFont.body)
        .pageTitle("acct.data")
        .sheet(isPresented: $showDelete) { DeleteAccountSheet(model: delete) }
        .onChange(of: delete.deleted) { _, deleted in
            if deleted { Task { await appModel.signOut() } }
        }
        .onDisappear { removeExport() }
    }

    private func export() async {
        exporting = true
        exportError = nil
        removeExport()
        defer { exporting = false }
        do {
            let data = try await api.send(AccountSettingsAPI.dataExport(account.id)).prettyData()
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("kursbul-data-\(Date.now.formatted(.iso8601.year().month().day())).json")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            exportURL = url
        } catch let error as APIError {
            exportError = error
        } catch {}
    }

    /// The file holds personal data: it does not stay in the temporary folder.
    private func removeExport() {
        if let exportURL { try? FileManager.default.removeItem(at: exportURL) }
        exportURL = nil
    }
}

private struct DeleteAccountSheet: View {
    @State var model: DeleteAccountModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            KursbulForm {
                Section {
                    Text("acct.delete.warning")
                    if model.hasPassword {
                        SecureField("acct.password.current", text: $model.secret).textContentType(.password)
                    } else {
                        Button("acct.delete.sendCode") { Task { await model.sendCode() } }
                            .disabled(model.isBusy)
                        if model.codeSent {
                            Text("acct.delete.codeSent").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                            TextField("acct.code", text: $model.secret).keyboardType(.numberPad).textContentType(.oneTimeCode)
                        }
                    }
                    AccountErrorText(error: model.error)
                }
                Section {
                    Button("acct.delete.confirm", role: .destructive) { Task { await model.confirm() } }
                        .compactRow()
                        .disabled(model.isBusy || model.secret.isEmpty)
                }
            }
            .font(KursbulFont.body)
            .pageTitle("acct.delete.title")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { dismiss() } }
            }
        }
    }
}
