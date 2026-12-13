import KursbulKit
import SwiftUI

// Sign-up, forgot password, verify email and the legal update step (API docs 13 and 26).

/// The texts a validation or API failure shows on the auth pages.
func authErrorText(_ error: APIError) -> LocalizedStringResource {
    switch error.code?.rawValue {
    case "INVALID_OR_EXPIRED_CODE": "auth.err.code"
    case "UNDER_AGE", "AGE_RESTRICTED": "auth.err.age"
    case "WEAK_PASSWORD", "INVALID_PASSWORD": "auth.err.password"
    case "LEGAL_VERSION_OUTDATED": "auth.err.legal"
    case "TOO_MANY_REQUESTS", "RATE_LIMITED": "signIn.tooManyRequests"
    default: panelErrorText(error)
    }
}

struct RegisterView: View {
    let appModel: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var birthDate = Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date()
    @State private var accountType: SignUpAccountType = .user
    @State private var acceptedTerms = false
    @State private var acceptedPrivacy = false
    @State private var versions: LegalVersions?
    @State private var error: APIError?
    @State private var isWorking = false

    var body: some View {
        Form {
            Section {
                TextField("signIn.email", text: $email)
                    .textContentType(.username).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("signIn.password", text: $password).textContentType(.newPassword)
                Text("register.passwordHint").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                TextField("social.firstName", text: $firstName).textContentType(.givenName)
                TextField("social.lastName", text: $lastName).textContentType(.familyName)
                DatePicker("social.birthDate", selection: $birthDate, in: ...Date(), displayedComponents: .date)
                Picker("social.accountType", selection: $accountType) {
                    Text("social.accountType.user").tag(SignUpAccountType.user)
                    Text("social.accountType.provider").tag(SignUpAccountType.providerManager)
                }
            }
            Section {
                LegalToggle(title: "social.terms", isOn: $acceptedTerms, document: versions?.terms)
                LegalToggle(title: "social.privacy", isOn: $acceptedPrivacy, document: versions?.privacy)
            }
            if let error { Text(authErrorText(error)).foregroundStyle(KursbulColor.error) }
            Button {
                Task { await submit() }
            } label: {
                if isWorking { ProgressView() } else { Text("register.submit") }
            }
            .disabled(!canSubmit)
        }
        .navigationTitle("register.title")
        .toolbar { CloseToolbarItem() }
        .task { versions = try? await appModel.api.send(LegalAPI.versions()) }
    }

    private var canSubmit: Bool {
        !isWorking && email.contains("@") && password.count >= 8 && !firstName.isEmpty && !lastName.isEmpty
            && acceptedTerms && acceptedPrivacy && versions != nil
    }

    private func submit() async {
        guard let versions else { return }
        isWorking = true
        defer { isWorking = false }
        error = nil
        do {
            let trimmed = email.trimmingCharacters(in: .whitespaces)
            _ = try await appModel.api.send(AuthAPI.register(RegisterRequest(
                email: trimmed, password: password,
                firstName: firstName.trimmingCharacters(in: .whitespaces),
                lastName: lastName.trimmingCharacters(in: .whitespaces),
                birthDate: LocalDate(birthDate, in: .current), accountType: accountType,
                acceptedTermsVersion: versions.terms.version, acceptedPrivacyVersion: versions.privacy.version)))
            // 202 for new and existing emails alike: sign in right away (doc 13); a wrong password for an
            // existing email shows the normal sign-in error.
            let account = try await appModel.api.signIn(email: trimmed, password: password)
            dismiss()
            await appModel.didSignIn(account)
        } catch let apiError as APIError {
            error = apiError
        } catch {
            self.error = .invalidResponse
        }
    }
}

struct LegalToggle: View {
    let title: LocalizedStringKey
    @Binding var isOn: Bool
    let document: LegalDocument?

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading) {
                Text(title)
                if let document, let url = safeURL(Locale.current.language.languageCode?.identifier == "tr" ? document.urlTr : document.urlEn) {
                    Link("legal.read", destination: url).font(.caption)
                }
            }
        }
    }
}

struct ForgotPasswordView: View {
    let appModel: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var code = ""
    @State private var newPassword = ""
    @State private var codeSent = false
    @State private var done = false
    @State private var runner = ActionRunner()

    var body: some View {
        Form {
            Section {
                TextField("signIn.email", text: $email)
                    .textContentType(.username).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                AsyncButton(codeSent ? "forgot.resend" : "forgot.sendCode", runner: runner) {
                    _ = try await appModel.api.send(AuthAPI.requestPasswordReset(PasswordResetRequest(email: email)))
                    codeSent = true
                }
                .disabled(!email.contains("@"))
            }
            if codeSent {
                Section {
                    Text("forgot.codeSent").foregroundStyle(.secondary)
                    TextField("forgot.code", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                    SecureField("forgot.newPassword", text: $newPassword).textContentType(.newPassword)
                    AsyncButton("forgot.confirm", runner: runner) {
                        _ = try await appModel.api.send(AuthAPI.confirmPasswordReset(
                            PasswordResetConfirmRequest(email: email, code: code, newPassword: newPassword)))
                        done = true
                    }
                    .disabled(code.count < 6 || newPassword.count < 8)
                }
            }
        }
        .navigationTitle("forgot.title")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .alert("forgot.done", isPresented: $done) { Button("action.ok") { dismiss() } }
    }
}

/// Shown after sign-in while the email is not verified (doc 13).
struct VerifyEmailView: View {
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var code = ""
    @State private var runner = ActionRunner()
    @State private var resent = false

    var body: some View {
        Form {
            Section {
                Text("verify.message \(account.email)")
                TextField("forgot.code", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                AsyncButton("verify.confirm", runner: runner) {
                    _ = try await appModel.api.send(AccountAPI.confirmEmail(account.id, code: code))
                    await appModel.continueAfterGate()
                }
                .disabled(code.count < 6)
            }
            Section {
                AsyncButton("verify.resend", runner: runner) {
                    _ = try await appModel.api.send(AccountAPI.resendEmailVerification(account.id))
                    resent = true
                }
                Button("profile.signOut") { Task { await appModel.signOut() } }
            }
        }
        .navigationTitle("verify.title")
        .actionAlert(runner)
        .alert("verify.resent", isPresented: $resent) { Button("action.ok") {} }
    }
}

/// The terms or privacy text changed (doc 26): accept the new versions to go on.
struct LegalUpdateView: View {
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var versions: LegalVersions?
    @State private var terms = false
    @State private var privacy = false
    @State private var runner = ActionRunner()

    var body: some View {
        Form {
            Section {
                Text("legalUpdate.message")
                LegalToggle(title: "social.terms", isOn: $terms, document: versions?.terms)
                LegalToggle(title: "social.privacy", isOn: $privacy, document: versions?.privacy)
            }
            Section {
                AsyncButton("legalUpdate.accept", runner: runner) {
                    guard let versions else { return }
                    _ = try await appModel.api.send(AccountAPI.acceptLegal(account.id, AcceptLegalRequest(
                        termsVersion: versions.terms.version, privacyVersion: versions.privacy.version)))
                    await appModel.continueAfterGate()
                }
                .disabled(!terms || !privacy || versions == nil)
                Button("profile.signOut") { Task { await appModel.signOut() } }
            }
        }
        .navigationTitle("legalUpdate.title")
        .actionAlert(runner)
        .task { versions = try? await appModel.api.send(LegalAPI.versions()) }
    }
}
