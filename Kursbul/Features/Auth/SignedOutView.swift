import AuthenticationServices
import KursbulKit
import SwiftUI

/// The signed-out start screen: sign-in with email + password, Apple or Google, and the links to
/// sign-up and forgot password (docs/architecture.md section 4).
struct SignedOutView: View {
    @State private var model: SignInViewModel
    @FocusState private var focus: Field?
    @Environment(\.colorScheme) private var colorScheme
    @State private var sheet: AuthSheet?
    private let appModel: AppModel

    /// Opens Ara for a guest ("Kurslara göz at").
    private let onBrowse: (() -> Void)?

    private enum AuthSheet: Identifiable {
        case register, forgot
        var id: Self { self }
    }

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
        GeometryReader { geometry in
        ScrollView {
            VStack(spacing: KursbulSpacing.s4) {
                Wordmark()
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, KursbulSpacing.s7)
                Text("signedOut.tagline")
                    .font(KursbulFont.body)
                    .foregroundStyle(KursbulColor.muted)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: KursbulSpacing.s3) {
                    TextField("signIn.email", text: $model.email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .email)
                        .onSubmit { focus = .password }
                        .textFieldStyle(.roundedBorder)
                    SecureField("signIn.password", text: $model.password)
                        .textContentType(.password)
                        .submitLabel(.go)
                        .focused($focus, equals: .password)
                        .onSubmit { Task { await model.submit() } }
                        .textFieldStyle(.roundedBorder)

                    if let failure = model.failure {
                        Text(failure.message)
                            .font(KursbulFont.small)
                            .foregroundStyle(KursbulColor.error)
                            .accessibilityIdentifier("signIn.error")
                    }

                    Button {
                        Task { await model.submit() }
                    } label: {
                        Group {
                            if model.isWorking {
                                ProgressView()
                            } else {
                                Text("signIn.submit")
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: KursbulSpacing.tapTarget)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canSubmit)

                    if model.canUseApple || model.canUseGoogle {
                        Text("signIn.or")
                            .font(KursbulFont.small)
                            .foregroundStyle(KursbulColor.muted)
                            .frame(maxWidth: .infinity)
                    }

                    // Same order and look as the web: Google first, then Apple, both white with a grey border.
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
                        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .whiteOutline)
                        .frame(height: KursbulSpacing.tapTarget)
                        .disabled(model.isWorking)
                        .accessibilityIdentifier("signIn.apple")
                    }
                }
                .padding(.top, KursbulSpacing.s5)

                // Forgot and register belong together, so they sit close.
                VStack(spacing: 0) {
                    Button("signIn.forgot") { sheet = .forgot }
                        .frame(minHeight: KursbulSpacing.tapTarget)
                    Button("signIn.register") { sheet = .register }
                        .frame(minHeight: KursbulSpacing.tapTarget)
                }
                if let onBrowse {
                    // Browsing is apart from signing in: at the bottom of the screen.
                    Spacer(minLength: KursbulSpacing.s5)
                    Button(action: onBrowse) {
                        Label("welcome.browse", systemImage: "magnifyingglass").font(KursbulFont.body.bold())
                    }
                    .frame(minHeight: KursbulSpacing.tapTarget)
                }
            }
            .padding(KursbulSpacing.s5)
            .frame(minHeight: geometry.size.height)
        }
        }
        .sheet(item: $sheet) { which in
            NavigationStack {
                switch which {
                case .register: RegisterView(appModel: appModel)
                case .forgot: ForgotPasswordView(appModel: appModel)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(KursbulColor.background)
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

/// Google's "Sign in with Google" button in its light theme (white, #747775 border, #1F1F1F text, the "G" logo
/// on the left and the text centred), the same as the button Google draws on the web. Same height and corners
/// as the system Apple button under it. The logo is `GoogleLogo` (Google's official "G").
struct GoogleSignInButton: View {
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ZStack {
                Text("signIn.google")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.12))
                    .padding(.horizontal, 44)
                HStack {
                    GoogleLogo().frame(width: 20, height: 20)
                    Spacer()
                }
                .padding(.leading, 14)
            }
            .frame(maxWidth: .infinity, minHeight: KursbulSpacing.tapTarget)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(red: 0.455, green: 0.467, blue: 0.459), lineWidth: 1))
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .frame(height: KursbulSpacing.tapTarget)
    }
}
