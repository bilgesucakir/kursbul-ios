import AuthenticationServices
import KursbulKit
import SwiftUI

/// The signed-out start screen: sign-in with email + password, Apple or Google, and the links to
/// sign-up and forgot password (docs/architecture.md section 4).
struct SignedOutView: View {
    @State private var model: SignInViewModel
    @FocusState private var focus: Field?
    private let appModel: AppModel

    /// Opens Ara for a guest ("Kurslara göz at").
    private let onBrowse: (() -> Void)?

    private enum AuthRoute: Hashable { case register, forgot }

    private enum Field { case email, password }

    init(appModel: AppModel, onBrowse: (() -> Void)? = nil) {
        self.appModel = appModel
        self.onBrowse = onBrowse
        _model = State(initialValue: SignInViewModel(
            api: appModel.api,
            google: appModel.googleFlow,
            apple: AppleSignInFlow(api: appModel.api),
            onSignedIn: { account in await appModel.didSignIn(account) },
            onSignupRequired: { prefill in appModel.showSocialSignup(prefill) }
        ))
    }

    var body: some View {
        NavigationStack {
            AuthPage(lead: "signedOut.tagline", isStart: true) {
                TextField("signIn.email", text: $model.email, prompt: fieldPrompt("signIn.email"))
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .email)
                    .onSubmit { focus = .password }
                    .authField()
                SecureField("signIn.password", text: $model.password, prompt: fieldPrompt("signIn.password"))
                    .textContentType(.password)
                    .submitLabel(.go)
                    .focused($focus, equals: .password)
                    .onSubmit { Task { await model.submit() } }
                    .authField()
                FieldProblem(text: model.failure?.message)
                    .accessibilityIdentifier("signIn.error")

                NavigationLink("signIn.forgot", value: AuthRoute.forgot)
                    .font(KursbulFont.small)
                    .frame(maxWidth: .infinity, minHeight: KursbulSpacing.tapTarget, alignment: .trailing)

                // Always on: a press with an empty field says what is missing.
                AuthSubmitButton("signIn.submit", isWorking: model.isWorking) { await model.submit() }

                if model.canUseApple || model.canUseGoogle { social }
            } footer: {
                NavigationLink("signIn.register", value: AuthRoute.register)
                    .font(KursbulFont.button)
                    .frame(minHeight: KursbulSpacing.tapTarget)
                    .padding(.top, KursbulSpacing.s4)
                if let onBrowse {
                    // Browsing is apart from signing in: at the bottom of the screen.
                    Spacer(minLength: KursbulSpacing.s4)
                    Button(action: onBrowse) {
                        Label("welcome.browse", systemImage: "magnifyingglass").font(KursbulFont.button)
                    }
                    .frame(minHeight: KursbulSpacing.tapTarget)
                }
            }
            .navigationDestination(for: AuthRoute.self) { route in
                switch route {
                case .register: RegisterView(appModel: appModel)
                case .forgot: ForgotPasswordView(appModel: appModel)
                }
            }
        }
    }

    /// Google first, then Apple, as on the web: both white with a grey border.
    @ViewBuilder
    private var social: some View {
        HStack(spacing: KursbulSpacing.s3) {
            KursbulColor.line.frame(height: 1)
            Text("signIn.or").font(KursbulFont.small).foregroundStyle(KursbulColor.muted).fixedSize()
            KursbulColor.line.frame(height: 1)
        }
        .padding(.vertical, KursbulSpacing.s1)

        if model.canUseGoogle {
            GoogleSignInButton {
                Task { await model.signInWithGoogle() }
            }
            .disabled(model.isWorking)
            .accessibilityIdentifier("signIn.google")
        }

        if model.canUseApple {
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName, .email]
                request.nonce = model.prepareApple()
            } onCompletion: { result in
                Task { await model.finishApple(AppleAuth.credential(from: result)) }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: AuthShape.height)
            .providerButton()
            .disabled(model.isWorking)
            .accessibilityIdentifier("signIn.apple")
        }
    }
}

extension SignInFailure {
    var message: LocalizedStringResource {
        switch self {
        case .emailInvalid: "signIn.emailInvalid"
        case .passwordMissing: "signIn.passwordMissing"
        case .invalidCredentials: "signIn.invalidCredentials"
        case .emailNotVerified: "signIn.emailNotVerified"
        case .accountDisabled: "signIn.accountDisabled"
        case .tooManyRequests: "signIn.tooManyRequests"
        case .offline: "signIn.offline"
        case .googleNotConfigured: "signIn.googleNotConfigured"
        case .appleNotConfigured: "signIn.appleNotConfigured"
        case .accountExistsUnverified: "signIn.accountExistsUnverified"
        case .googleDenied: "signIn.googleDenied"
        case .other: "signIn.other"
        }
    }
}

/// Google's "Sign in with Google" button in its light theme (white, grey border, #1F1F1F text, the "G" logo
/// on the left and the text centred). Same height and round shape as the Apple button under it. The logo is `GoogleLogo` (Google's official "G").
struct GoogleSignInButton: View {
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ZStack {
                Text("signIn.google")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.12))
                    .padding(.horizontal, 44)
                HStack {
                    GoogleLogo().frame(width: 20, height: 20)
                    Spacer()
                }
                .padding(.leading, KursbulSpacing.s4)
            }
            .frame(maxWidth: .infinity, minHeight: AuthShape.height)
            .background(Color.white)
            .providerButton()
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
    }
}
