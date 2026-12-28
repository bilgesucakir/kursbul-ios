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
        NavigationStack {
            AuthPage(lead: model.accountType.lead) {
                if let email = model.email {
                    Text(email).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                }
                TextField("social.firstName", text: $model.firstName, prompt: fieldPrompt("social.firstName"))
                    .textContentType(.givenName)
                    .authField()
                TextField("social.lastName", text: $model.lastName, prompt: fieldPrompt("social.lastName"))
                    .textContentType(.familyName)
                    .authField()
                BirthDateAndTypeFields(birthDate: $model.birthDate, accountType: $model.accountType)
                LegalToggle(title: "social.terms", isOn: $model.acceptedTerms, document: model.versions?.terms)
                LegalToggle(title: "social.privacy", isOn: $model.acceptedPrivacy, document: model.versions?.privacy)
                FieldProblem(text: model.failure?.message)
                    .accessibilityIdentifier("social.error")
                AuthSubmitButton("social.submit", isWorking: model.isWorking) { await model.submit() }
            } footer: {}
            .pageTitle("social.title")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("social.cancel") { appModel.cancelSocialSignup() } }
            }
        }
        .task { await model.loadLegal() }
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
