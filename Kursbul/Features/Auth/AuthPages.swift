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
    private enum Field { case email, password, firstName, lastName }

    let appModel: AppModel
    @FocusState private var focus: Field?
    @State private var showsProblems = false
    @State private var email = ""
    @State private var password = ""
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var birthDate: LocalDate?
    @State private var accountType: SignUpAccountType = .user
    @State private var acceptedTerms = false
    @State private var acceptedPrivacy = false
    @State private var versions: LegalVersions?
    @State private var error: APIError?
    @State private var isWorking = false

    var body: some View {
        AuthPage(lead: accountType.lead) {
            TextField("signIn.email", text: $email, prompt: fieldPrompt("signIn.email"))
                .textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($focus, equals: .email).submitLabel(.next).onSubmit { focus = .password }
                .authField()
            problem(FormValidation.checkEmail(email))

            SecureField("signIn.password", text: $password, prompt: fieldPrompt("signIn.password"))
                .textContentType(.newPassword)
                .focused($focus, equals: .password).submitLabel(.next).onSubmit { focus = .firstName }
                .authField()
            if showsProblems, let issue = FormValidation.checkNewPassword(password) {
                FieldProblem(text: issue.message)
            } else {
                Text("register.passwordHint").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                    .padding(.horizontal, KursbulSpacing.s4)
            }

            TextField("social.firstName", text: $firstName, prompt: fieldPrompt("social.firstName"))
                .textContentType(.givenName)
                .focused($focus, equals: .firstName).submitLabel(.next).onSubmit { focus = .lastName }
                .authField()
            problem(FormValidation.checkName(firstName))

            TextField("social.lastName", text: $lastName, prompt: fieldPrompt("social.lastName"))
                .textContentType(.familyName)
                .focused($focus, equals: .lastName).submitLabel(.done)
                .authField()
            problem(FormValidation.checkName(lastName))

            BirthDateAndTypeFields(birthDate: $birthDate, accountType: $accountType)
            problem(FormValidation.checkBirthDate(birthDate, today: .today))

            LegalToggle(title: "social.terms", isOn: $acceptedTerms, document: versions?.terms)
            LegalToggle(title: "social.privacy", isOn: $acceptedPrivacy, document: versions?.privacy)
            if showsProblems, !acceptedTerms || !acceptedPrivacy { FieldProblem(text: "social.error.consents") }

            FieldProblem(text: error.map(authErrorText))
            AuthSubmitButton("register.submit", isWorking: isWorking) { await submit() }
        } footer: {}
        .pageTitle("register.title")
        .task { versions = try? await appModel.api.send(LegalAPI.versions()) }
    }

    /// Problems show after the first press on the button, then follow the typing.
    @ViewBuilder
    private func problem(_ issue: ValidationIssue?) -> some View {
        if showsProblems { FieldProblem(text: issue?.message) }
    }

    private var isValid: Bool {
        FormValidation.checkEmail(email) == nil && FormValidation.checkNewPassword(password) == nil
            && FormValidation.checkName(firstName) == nil && FormValidation.checkName(lastName) == nil
            && FormValidation.checkBirthDate(birthDate, today: .today) == nil
            && acceptedTerms && acceptedPrivacy
    }

    private func submit() async {
        showsProblems = true
        guard !isWorking, isValid, let birthDate else { return }
        isWorking = true
        defer { isWorking = false }
        error = nil
        do {
            // The texts may not have loaded yet (no connection when the page opened).
            let versions = if let loaded = self.versions { loaded } else { try await appModel.api.send(LegalAPI.versions()) }
            self.versions = versions
            let trimmed = email.trimmingCharacters(in: .whitespaces)
            _ = try await appModel.api.send(AuthAPI.register(RegisterRequest(
                email: trimmed, password: password,
                firstName: firstName.trimmingCharacters(in: .whitespaces),
                lastName: lastName.trimmingCharacters(in: .whitespaces),
                birthDate: birthDate, accountType: accountType,
                acceptedTermsVersion: versions.terms.version, acceptedPrivacyVersion: versions.privacy.version)))
            // 202 for new and existing emails alike: sign in right away (doc 13); a wrong password for an
            // existing email shows the normal sign-in error.
            let account = try await appModel.api.signIn(email: trimmed, password: password)
            await appModel.didSignIn(account)
        } catch let apiError as APIError {
            error = apiError
        } catch {
            self.error = .invalidResponse
        }
    }
}

extension SignUpAccountType {
    /// The line at the top of sign-up follows the chosen account type (owner, 2026-12-28).
    var lead: LocalizedStringKey { self == .providerManager ? "register.lead.provider" : "register.lead" }
}

/// Birth date and account type, the native pickers in the same boxes as the fields.
struct BirthDateAndTypeFields: View {
    @Binding var birthDate: LocalDate?
    @Binding var accountType: SignUpAccountType

    var body: some View {
        // Empty at first: a date that is already there is easy to send by mistake.
        OptionalDateRow(title: "social.birthDate", date: $birthDate, start: LocalDate(year: LocalDate.today.year - 25, month: 1, day: 1) ?? .today)
            .authField()
        HStack {
            Text("social.accountType").accessibilityHidden(true)
            Spacer(minLength: 0)
            Picker("social.accountType", selection: $accountType) {
                Text("social.accountType.user").tag(SignUpAccountType.user)
                Text("social.accountType.provider").tag(SignUpAccountType.providerManager)
            }
            .labelsHidden()
            .fixedSize()
        }
        .authField()
    }
}

/// A tick-box sentence; the name of the text in it is the link (owner 2026-12-28). `title` + ".name" holds the linked words.
struct LegalToggle: View {
    let title: String
    @Binding var isOn: Bool
    let document: LegalDocument?

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(sentence).font(KursbulFont.small).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var sentence: AttributedString {
        var text = AttributedString(localizedValue(title))
        if let document, let url = safeURL(Locale.app.isTurkish ? document.urlTr : document.urlEn),
           let name = text.range(of: localizedValue(title + ".name")) {
            text[name].link = url
            text[name].underlineStyle = .single
        }
        return text
    }
}

struct ForgotPasswordView: View {
    let appModel: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var code = ""
    @State private var newPassword = ""
    @State private var codeSent = false
    @State private var resendAt: Date?
    @State private var showsProblems = false
    @State private var done = false
    @State private var runner = ActionRunner()

    var body: some View {
        AuthPage(lead: codeSent ? "forgot.codeSent" : "forgot.lead") {
            TextField("signIn.email", text: $email, prompt: fieldPrompt("signIn.email"))
                .textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .authField()
            if showsProblems { FieldProblem(text: FormValidation.checkEmail(email)?.message) }

            if codeSent {
                TextField("forgot.code", text: $code, prompt: fieldPrompt("forgot.code"))
                    .keyboardType(.numberPad).textContentType(.oneTimeCode)
                    .authField()
                SecureField("forgot.newPassword", text: $newPassword, prompt: fieldPrompt("forgot.newPassword"))
                    .textContentType(.newPassword)
                    .authField()
                Text("register.passwordHint").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                    .padding(.horizontal, KursbulSpacing.s4)
                AuthSubmitButton("forgot.confirm", isWorking: runner.isBusy) { await confirm() }
                    .disabled(code.count < 6 || FormValidation.checkNewPassword(newPassword) != nil)
                ResendButton("forgot.resend", until: resendAt, isBusy: runner.isBusy) { await sendCode() }
            } else {
                AuthSubmitButton("forgot.sendCode", isWorking: runner.isBusy) { await sendCode() }
            }
        } footer: {}
        .pageTitle("forgot.title")
        .actionAlert(runner)
        .alert("forgot.done", isPresented: $done) { Button("action.ok") { dismiss() } }
    }

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func sendCode() async {
        showsProblems = true
        guard FormValidation.checkEmail(email) == nil else { return }
        await runner.run {
            _ = try await appModel.api.send(AuthAPI.requestPasswordReset(PasswordResetRequest(email: trimmedEmail)))
            codeSent = true
            resendAt = ResendButton.next()
        }
        resendAt = ResendButton.wait(runner.error) ?? resendAt
    }

    private func confirm() async {
        await runner.run {
            _ = try await appModel.api.send(AuthAPI.confirmPasswordReset(
                PasswordResetConfirmRequest(email: trimmedEmail, code: code, newPassword: newPassword)))
            done = true
        }
    }
}

/// "Kodu tekrar gönder": counts down first, as the API refuses a new code for a while.
struct ResendButton: View {
    private let title: LocalizedStringKey
    private let until: Date?
    private let isBusy: Bool
    private let action: () async -> Void

    init(_ title: LocalizedStringKey, until: Date?, isBusy: Bool, action: @escaping () async -> Void) {
        self.title = title
        self.until = until
        self.isBusy = isBusy
        self.action = action
    }

    /// When a new code can be asked for after one was sent.
    static func next(_ seconds: Int = 60) -> Date { Date().addingTimeInterval(TimeInterval(seconds)) }

    /// The API said to wait.
    static func wait(_ error: APIError?) -> Date? {
        guard case .server(let answer)? = error, answer.code == .codeCooldown else { return nil }
        return next(answer.retryAfter ?? 60)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = until.map { Int($0.timeIntervalSince(context.date).rounded(.up)) } ?? 0
            Button { Task { await action() } } label: {
                Text(left > 0 ? "auth.resendIn \(left)" : title)
                    .font(KursbulFont.button)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, minHeight: KursbulSpacing.tapTarget)
            }
            .disabled(isBusy || left > 0)
        }
    }
}

/// Shown after sign-in while the email is not verified (doc 13).
struct VerifyEmailView: View {
    let account: AccountResponse
    @Environment(AppModel.self) private var appModel
    @State private var code = ""
    @State private var runner = ActionRunner()
    @State private var resent = false
    @State private var resendAt: Date?

    var body: some View {
        AuthPage(lead: "verify.message \(account.email)") {
            TextField("forgot.code", text: $code, prompt: fieldPrompt("forgot.code"))
                .keyboardType(.numberPad).textContentType(.oneTimeCode)
                .authField()
            AuthSubmitButton("verify.confirm", isWorking: runner.isBusy) {
                await runner.run {
                    _ = try await appModel.api.send(AccountAPI.confirmEmail(account.id, code: code))
                    await appModel.continueAfterGate()
                }
            }
            .disabled(code.count < 6)
            ResendButton("verify.resend", until: resendAt, isBusy: runner.isBusy) {
                await runner.run {
                    _ = try await appModel.api.send(AccountAPI.resendEmailVerification(account.id))
                    resent = true
                    resendAt = ResendButton.next()
                }
                resendAt = ResendButton.wait(runner.error) ?? resendAt
            }
        } footer: {
            signOutButton(appModel)
        }
        .pageTitle("verify.title")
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
        AuthPage(lead: "legalUpdate.message") {
            LegalToggle(title: "social.terms", isOn: $terms, document: versions?.terms)
            LegalToggle(title: "social.privacy", isOn: $privacy, document: versions?.privacy)
            AuthSubmitButton("legalUpdate.accept", isWorking: runner.isBusy) {
                guard let versions else { return }
                await runner.run {
                    _ = try await appModel.api.send(AccountAPI.acceptLegal(account.id, AcceptLegalRequest(
                        termsVersion: versions.terms.version, privacyVersion: versions.privacy.version)))
                    await appModel.continueAfterGate()
                }
            }
            .disabled(!terms || !privacy || versions == nil)
        } footer: {
            signOutButton(appModel)
        }
        .pageTitle("legalUpdate.title")
        .actionAlert(runner)
        .task { versions = try? await appModel.api.send(LegalAPI.versions()) }
    }
}

@MainActor
private func signOutButton(_ appModel: AppModel) -> some View {
    Button("profile.signOut") { Task { await appModel.signOut() } }
        .font(KursbulFont.button)
        .frame(minHeight: KursbulSpacing.tapTarget)
        .padding(.top, KursbulSpacing.s4)
}
