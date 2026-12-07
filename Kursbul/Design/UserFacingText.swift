import Foundation
import KursbulKit

// Our own texts for errors and form problems (string catalog). Server messages are never shown.

extension ValidationIssue {
    var message: LocalizedStringResource {
        switch self {
        case .nameRequired: "validation.nameRequired"
        case .nameTooLong: "validation.nameTooLong"
        case .nameInvalid: "validation.nameInvalid"
        case .emailRequired: "validation.emailRequired"
        case .emailInvalid: "validation.emailInvalid"
        case .passwordWeak: "validation.passwordWeak"
        case .birthDateRequired: "validation.birthDateRequired"
        case .birthDateInvalid: "validation.birthDateInvalid"
        case .underage: "validation.underage"
        }
    }
}

extension APIError {
    /// A general text for any call. Screens add texts for the codes they expect (e.g. `INVALID_CREDENTIALS`).
    var message: LocalizedStringResource {
        switch self {
        case .network(.offline): "error.offline"
        case .network(.timedOut): "error.timedOut"
        case .network: "error.network"
        case .notSignedIn: "error.sessionExpired"
        case .server(let error):
            switch error.code {
            case .tooManyRequests, .codeCooldown: "error.tooManyRequests"
            case .serverBusy: "error.serverBusy"
            case .staleVersion: "error.staleVersion"
            case .emailNotVerified: "error.emailNotVerified"
            case .forbidden: "error.forbidden"
            default: "error.generic"
            }
        case .decoding, .invalidResponse: "error.generic"
        }
    }
}
