import AuthenticationServices
import KursbulKit

/// Maps the result of Apple's sheet to our types.
enum AppleAuth {
    static func credential(from result: Result<ASAuthorization, Error>) -> Result<AppleCredential, Error> {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return .failure(AppleSignInError.cancelled) }
            return .failure(error)
        case .success(let authorization):
            guard let apple = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = apple.identityToken,
                  let token = String(data: tokenData, encoding: .utf8)
            else { return .failure(AppleSignInError.missingToken) }
            let code = apple.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            return .success(AppleCredential(
                identityToken: token, authorizationCode: code,
                firstName: apple.fullName?.givenName, lastName: apple.fullName?.familyName))
        }
    }
}
