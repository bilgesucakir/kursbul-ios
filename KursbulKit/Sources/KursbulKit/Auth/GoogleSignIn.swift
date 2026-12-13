import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import CryptoKit

// Sign in with Google without a package: system browser (`ASWebAuthenticationSession`, in the app target)
// + authorization code with PKCE. The iOS client has no secret. The ID token goes to `POST /auth/google`.

public enum GoogleOAuthError: Error, Sendable, Equatable {
    /// The person closed the browser sheet.
    case cancelled
    case accessDenied
    case stateMismatch
    case missingCode
    case tokenExchangeFailed
}

/// PKCE (RFC 7636): the verifier stays in memory; only its SHA-256 goes into the address.
public struct PKCEPair: Sendable, Equatable {
    public let verifier: String
    public let challenge: String

    public init(verifier: String) {
        self.verifier = verifier
        self.challenge = Self.challenge(for: verifier)
    }

    public static func make() -> PKCEPair {
        PKCEPair(verifier: randomURLSafe(byteCount: 32))
    }

    static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func randomURLSafe(byteCount: Int) -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<byteCount).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return base64URL(Data(bytes))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// The iOS OAuth client of the Kursbul Google Cloud project. Public by design.
public struct GoogleOAuthConfig: Sendable, Equatable {
    public let clientID: String

    private static let idSuffix = ".apps.googleusercontent.com"

    /// Nil unless `clientID` looks like `<number>-<hash>.apps.googleusercontent.com`.
    public init?(clientID: String) {
        guard clientID.hasSuffix(Self.idSuffix), clientID.count > Self.idSuffix.count else { return nil }
        self.clientID = clientID
    }

    /// `com.googleusercontent.apps.<id>`: the callback scheme Google accepts for an iOS client.
    public var redirectScheme: String {
        "com.googleusercontent.apps." + clientID.dropLast(Self.idSuffix.count)
    }

    public var redirectURI: String { redirectScheme + ":/oauth2redirect" }

    public func authorizationURL(pkce: PKCEPair, state: String) -> URL {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        return components.url!
    }

    /// The code from the redirect, after the checks: no `error`, same `state`.
    public func authorizationCode(from callback: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") {
            throw error == "access_denied" ? GoogleOAuthError.accessDenied : GoogleOAuthError.tokenExchangeFailed
        }
        guard value("state") == expectedState else { throw GoogleOAuthError.stateMismatch }
        guard let code = value("code"), !code.isEmpty else { throw GoogleOAuthError.missingCode }
        return code
    }

    func tokenRequest(code: String, verifier: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "code_verifier", value: verifier),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
        ]
        request.httpBody = Data((form.percentEncodedQuery ?? "").utf8)
        return request
    }
}

private struct GoogleTokenResponse: Decodable {
    let id_token: String?
}

/// What a social sign-in leads to.
public enum SocialOutcome: Sendable, Equatable {
    case signedIn(SignedInAccount)
    case signupRequired(SignupPrefill)
}

/// Browser step -> code -> ID token -> `POST /auth/google`. The browser step is injected
/// (`authorize(url, callbackScheme)` returns the redirect address) so the flow runs under `swift test`.
public struct GoogleSignInFlow: Sendable {
    public typealias Authorize = @Sendable (_ url: URL, _ callbackScheme: String) async throws -> URL

    private let config: GoogleOAuthConfig
    private let transport: any HTTPTransport
    private let api: APIClient
    private let authorize: Authorize

    public init(config: GoogleOAuthConfig, transport: any HTTPTransport, api: APIClient, authorize: @escaping Authorize) {
        self.config = config
        self.transport = transport
        self.api = api
        self.authorize = authorize
    }

    /// The browser step and the code exchange; gives the ID token (also used to link Google to an account).
    public func idToken() async throws -> String {
        let pkce = PKCEPair.make()
        let state = PKCEPair.randomURLSafe(byteCount: 16)
        let callback = try await authorize(config.authorizationURL(pkce: pkce, state: state), config.redirectScheme)
        let code = try config.authorizationCode(from: callback, expectedState: state)
        return try await exchange(code: code, verifier: pkce.verifier)
    }

    public func run() async throws -> SocialOutcome {
        let idToken = try await idToken()
        let response = try await api.send(AuthAPI.google(GoogleSignInRequest(idToken: idToken, deviceLabel: api.session.deviceLabel)))
        switch response {
        case .session(let auth): return .signedIn(try await api.begin(with: auth))
        case .signupRequired(let prefill): return .signupRequired(prefill)
        case .unknown: throw APIError.decoding
        }
    }

    private func exchange(code: String, verifier: String) async throws -> String {
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(config.tokenRequest(code: code, verifier: verifier))
        } catch let error as APIError {
            throw error
        } catch {
            throw GoogleOAuthError.tokenExchangeFailed
        }
        guard (200..<300).contains(response.statusCode),
              let token = try? JSONDecoder().decode(GoogleTokenResponse.self, from: data).id_token, !token.isEmpty
        else { throw GoogleOAuthError.tokenExchangeFailed }
        return token
    }
}
