import KursbulKit
import SwiftUI

/// Last step of a Google sign-up: the person confirms their name, birth date and account type and accepts the legal texts.
struct SocialSignupView: View {
    @State private var model: SocialSignupViewModel
    private let appModel: AppModel

    init(appModel: AppModel, prefill: SignupPrefill) {
        self.appModel = appModel
        _model = State(initialValue: SocialSignupViewModel(
            prefill: prefill, api: appModel.api, deviceLabel: AppConfig.deviceLabel,
            onSignedIn: { account in await appModel.didSignIn(account) }
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KursbulSpacing.s3) {
                Text("social.title")
                    .font(KursbulFont.title)
                    .foregroundStyle(KursbulColor.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, KursbulSpacing.s7)
                if let email = model.email {
                    Text(email)
                        .font(KursbulFont.body)
                        .foregroundStyle(KursbulColor.muted)
                }

                TextField("social.firstName", text: $model.firstName)
                    .textContentType(.givenName)
                    .textFieldStyle(.roundedBorder)
                TextField("social.lastName", text: $model.lastName)
                    .textContentType(.familyName)
                    .textFieldStyle(.roundedBorder)
                DatePicker("social.birthDate", selection: $model.birthDate, in: ...Date(), displayedComponents: .date)

                Picker("social.accountType", selection: $model.accountType) {
                    Text("social.accountType.user").tag(SignUpAccountType.user)
                    Text("social.accountType.provider").tag(SignUpAccountType.providerManager)
                }
                .pickerStyle(.segmented)

                consent("social.terms", isOn: $model.acceptedTerms, document: model.versions?.terms)
                consent("social.privacy", isOn: $model.acceptedPrivacy, document: model.versions?.privacy)

                if let failure = model.failure {
                    Text(failure.message)
                        .font(KursbulFont.small)
                        .foregroundStyle(KursbulColor.error)
                        .accessibilityIdentifier("social.error")
                }

                Button {
                    Task { await model.submit() }
                } label: {
                    Group {
                        if model.isWorking { ProgressView() } else { Text("social.submit") }
                    }
                    .frame(maxWidth: .infinity, minHeight: KursbulSpacing.tapTarget)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isWorking)

                Button("social.cancel") { appModel.cancelSocialSignup() }
                    .frame(maxWidth: .infinity)
            }
            .padding(KursbulSpacing.s5)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(KursbulColor.background)
        .task { await model.loadLegal() }
    }

    private func consent(_ title: LocalizedStringKey, isOn: Binding<Bool>, document: LegalDocument?) -> some View {
        HStack {
            Toggle(title, isOn: isOn)
            if let document, let url = URL(string: Locale.current.language.languageCode?.identifier == "tr" ? document.urlTr : document.urlEn) {
                Link(destination: url) { Image(systemName: "doc.text") }
                    .accessibilityLabel(Text("social.readDocument"))
            }
        }
    }
}

extension SocialSignupFailure {
    var message: LocalizedStringResource {
        switch self {
        case .invalid(let issue): issue.message
        case .consentsMissing: "social.error.consents"
        case .signupExpired: "social.error.expired"
        case .accountExists: "social.error.exists"
        case .legalOutdated: "social.error.legal"
        case .offline: "signIn.offline"
        case .other: "signIn.other"
        }
    }
}
