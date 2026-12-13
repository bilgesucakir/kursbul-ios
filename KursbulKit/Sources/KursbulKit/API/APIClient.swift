import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The one way the app talks to the API. Adds the access token, refreshes once on 401 and retries,
/// decodes the answer and maps every failure to `APIError`.
/// Never logs bodies, tokens or personal data.
public actor APIClient {
    /// The session that owns the tokens. Features read `accountId` from here.
    public nonisolated let session: AuthSession
    private let requester: Requester

    /// - Parameters:
    ///   - baseURL: `https://api.kursbul.app` in Release (doc 08); `/api/v1` is added here.
    ///   - deviceLabel: a coarse label such as "iOS app (iPhone)", sent at login and refresh (doc 13 "Sessions").
    ///     Never the user's own device name.
    public init(
        baseURL: URL,
        transport: any HTTPTransport,
        tokenStore: any TokenStore,
        deviceLabel: String,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        let requester = Requester(baseURL: baseURL, transport: transport)
        self.requester = requester
        self.session = AuthSession(tokenStore: tokenStore, deviceLabel: deviceLabel, now: now) { refreshToken in
            try await requester.perform(AuthAPI.refresh(RefreshRequest(refreshToken: refreshToken, deviceLabel: deviceLabel)), accessToken: nil)
        }
    }

    /// Sends one call. Throws `APIError` or `CancellationError`.
    public func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        guard endpoint.requiresAuth else {
            return try await requester.perform(endpoint, accessToken: nil)
        }
        let token = try await session.validAccessToken()
        do {
            return try await requester.perform(endpoint, accessToken: token)
        } catch APIError.server(let error) where error.status == 401 {
            let fresh = try await session.accessToken(afterRejectionOf: token)
            do {
                return try await requester.perform(endpoint, accessToken: fresh)
            } catch APIError.server(let error) where error.status == 401 {
                // A brand-new token was refused too: the account is gone, disabled or its tokens were revoked.
                await session.end(reason: .sessionExpired)
                throw APIError.notSignedIn
            }
        }
    }

    // MARK: Sign-in helpers (the token pair goes straight into the session, never to the caller)

    /// `POST /auth/login`, then starts the session. Returns who signed in.
    @discardableResult
    public func signIn(email: String, password: String) async throws -> SignedInAccount {
        let response = try await send(AuthAPI.login(LoginRequest(email: email, password: password, deviceLabel: session.deviceLabel)))
        return try await session.begin(with: response)
    }

    /// Starts the session from a `SESSION` answer of `/auth/google`, `/auth/apple` or `/auth/social/complete`.
    @discardableResult
    public func begin(with response: AuthResponse) async throws -> SignedInAccount {
        try await session.begin(with: response)
    }

    /// Tries the stored refresh token. Nil when there is none (signed out).
    public func restoreSession() async throws -> SignedInAccount? {
        try await session.restore()
    }

    /// `POST /auth/logout` (best effort), then forgets the tokens on this device.
    public func signOut() async {
        if let refreshToken = await session.storedRefreshToken() {
            _ = try? await send(AuthAPI.logout(LogoutRequest(refreshToken: refreshToken)))
        }
        await session.end(reason: .userRequested)
    }
}

/// Builds and performs one request. No state, so it can be shared with the refresh closure.
struct Requester: Sendable {
    let baseURL: URL
    let transport: any HTTPTransport

    func makeRequest<Response>(_ endpoint: Endpoint<Response>, accessToken: String?) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidResponse
        }
        var basePath = components.percentEncodedPath
        while basePath.hasSuffix("/") { basePath.removeLast() }
        let segments = ["api", "v1"] + endpoint.path
        components.percentEncodedPath = basePath + "/" + segments.map(Self.encodeSegment).joined(separator: "/")
        if !endpoint.query.isEmpty {
            components.queryItems = endpoint.query.map { URLQueryItem(name: $0.name, value: $0.value) }
            // `+` and `&` inside values must not be read as separators by the server.
            components.percentEncodedQuery = components.percentEncodedQuery?
                .replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = components.url else { throw APIError.invalidResponse }

        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        request.setValue(Response.self == DownloadedFile.self ? "*/*" : "application/json", forHTTPHeaderField: "Accept")
        if let body = endpoint.body {
            request.setValue(body.contentType, forHTTPHeaderField: "Content-Type")
            request.httpBody = try body.encode(JSONCoding.makeEncoder())
        }
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    /// Unreserved characters only (RFC 3986), so `/`, `?`, `#` and `..` tricks inside an id stay one segment.
    static func encodeSegment(_ segment: String) -> String {
        // ASCII only: `CharacterSet.alphanumerics` would let "ü" through unencoded.
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let encoded = segment.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return encoded == "." || encoded == ".." ? encoded.replacingOccurrences(of: ".", with: "%2E") : encoded
    }

    func perform<Response>(_ endpoint: Endpoint<Response>, accessToken: String?) async throws -> Response {
        let request: URLRequest
        do {
            request = try makeRequest(endpoint, accessToken: accessToken)
        } catch is EncodingError {
            throw APIError.invalidResponse
        }

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw APIError.network(NetworkFailure(error.code))
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.network(.other)
        }

        guard (200..<300).contains(response.statusCode) else {
            throw APIError.server(ServerError.from(
                status: response.statusCode,
                data: data,
                retryAfterHeader: response.value(forHTTPHeaderField: "Retry-After")
            ))
        }

        if Response.self == EmptyResponse.self, let empty = EmptyResponse() as? Response {
            return empty
        }
        if Response.self == DownloadedFile.self {
            let file = DownloadedFile(
                data: data,
                fileName: DownloadedFile.fileName(fromContentDisposition: response.value(forHTTPHeaderField: "Content-Disposition")),
                contentType: response.value(forHTTPHeaderField: "Content-Type")
            )
            if let file = file as? Response { return file }
        }
        do {
            return try JSONCoding.makeDecoder().decode(Response.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }
}

extension NetworkFailure {
    init(_ code: URLError.Code) {
        switch code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
             .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            self = .offline
        case .timedOut:
            self = .timedOut
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot, .appTransportSecurityRequiresSecureConnection:
            self = .insecureConnection
        default:
            self = .other
        }
    }
}
