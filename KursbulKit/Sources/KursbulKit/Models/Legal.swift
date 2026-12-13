import Foundation

// API doc 26: legal documents. Public, no sign-in needed.

public struct LegalDocument: Decodable, Sendable, Equatable {
    public let version: String
    public let urlTr: String
    public let urlEn: String
}

/// `GET /legal/versions`: the current version and link of each legal text.
public struct LegalVersions: Decodable, Sendable, Equatable {
    public let terms: LegalDocument
    public let privacy: LegalDocument
    public let healthConsent: LegalDocument
    public let guardian: LegalDocument
    public let cookies: LegalDocument
}

public enum LegalAPI {
    public static func versions() -> Endpoint<LegalVersions> {
        Endpoint(.get, ["legal", "versions"], requiresAuth: false)
    }
}
