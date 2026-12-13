import AuthenticationServices
import KursbulKit
import UIKit

/// Opens Google's sign-in page in the system browser sheet and returns the redirect address.
/// The shared browser session lets the person reuse their Google login; the callback is matched by scheme.
@MainActor
enum GoogleWebAuth {
    static func authorize(url: URL, callbackScheme: String) async throws -> URL {
        let presenter = PresentationContext()
        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { callback, error in
                if let callback {
                    continuation.resume(returning: callback)
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: GoogleOAuthError.cancelled)
                } else {
                    continuation.resume(throwing: error ?? GoogleOAuthError.cancelled)
                }
                _ = presenter
            }
            session.presentationContextProvider = presenter
            if !session.start() {
                continuation.resume(throwing: GoogleOAuthError.cancelled)
            }
        }
    }

    private final class PresentationContext: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}
