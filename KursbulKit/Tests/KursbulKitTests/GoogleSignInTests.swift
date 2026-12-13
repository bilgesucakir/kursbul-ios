import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import KursbulKit

final class GoogleSignInTests: XCTestCase {
    private let clientID = "123456-abcdef.apps.googleusercontent.com"

    private func config() throws -> GoogleOAuthConfig { try XCTUnwrap(GoogleOAuthConfig(clientID: clientID)) }

    func testPKCEChallengeMatchesRFC7636Example() {
        let pair = PKCEPair(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        XCTAssertEqual(pair.challenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testGeneratedPKCEIsUrlSafeAndFresh() {
        let a = PKCEPair.make(), b = PKCEPair.make()
        XCTAssertNotEqual(a.verifier, b.verifier)
        XCTAssertGreaterThanOrEqual(a.verifier.count, 43)
        XCTAssertNil(a.verifier.rangeOfCharacter(from: CharacterSet(charactersIn: "+/=")))
    }

    func testConfigRejectsOtherIds() {
        XCTAssertNil(GoogleOAuthConfig(clientID: ""))
        XCTAssertNil(GoogleOAuthConfig(clientID: "abc"))
        XCTAssertNil(GoogleOAuthConfig(clientID: ".apps.googleusercontent.com"))
    }

    func testRedirectSchemeIsTheReversedClientId() throws {
        let config = try config()
        XCTAssertEqual(config.redirectScheme, "com.googleusercontent.apps.123456-abcdef")
        XCTAssertEqual(config.redirectURI, "com.googleusercontent.apps.123456-abcdef:/oauth2redirect")
    }

    func testAuthorizationURLCarriesPKCEAndNoSecret() throws {
        let pkce = PKCEPair(verifier: "v")
        let url = try config().authorizationURL(pkce: pkce, state: "S1")
        let items = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(url.host, "accounts.google.com")
        XCTAssertEqual(items["client_id"], clientID)
        XCTAssertEqual(items["response_type"], "code")
        XCTAssertEqual(items["code_challenge_method"], "S256")
        XCTAssertEqual(items["code_challenge"], pkce.challenge)
        XCTAssertEqual(items["state"], "S1")
        XCTAssertNil(items["code_verifier"])
        XCTAssertNil(items["client_secret"])
    }

    func testCallbackParsing() throws {
        let config = try config()
        let ok = URL(string: "\(config.redirectURI)?code=abc&state=S1")!
        XCTAssertEqual(try config.authorizationCode(from: ok, expectedState: "S1"), "abc")

        let wrongState = URL(string: "\(config.redirectURI)?code=abc&state=OTHER")!
        XCTAssertThrowsError(try config.authorizationCode(from: wrongState, expectedState: "S1")) {
            XCTAssertEqual($0 as? GoogleOAuthError, .stateMismatch)
        }
        let denied = URL(string: "\(config.redirectURI)?error=access_denied&state=S1")!
        XCTAssertThrowsError(try config.authorizationCode(from: denied, expectedState: "S1")) {
            XCTAssertEqual($0 as? GoogleOAuthError, .accessDenied)
        }
        let noCode = URL(string: "\(config.redirectURI)?state=S1")!
        XCTAssertThrowsError(try config.authorizationCode(from: noCode, expectedState: "S1")) {
            XCTAssertEqual($0 as? GoogleOAuthError, .missingCode)
        }
    }

    // MARK: the whole flow, no network

    private func makeFlow(googleAnswer: @escaping @Sendable () -> (Int, Data), tokenAnswer: (Int, Data) = (200, Data(#"{"id_token":"G-ID-TOKEN"}"#.utf8)),
                          transportRef: (FakeTransport) -> Void = { _ in }) throws -> (GoogleSignInFlow, FakeTransport) {
        let transport = FakeTransport { request in
            if request.url?.host == "oauth2.googleapis.com" { return (tokenAnswer.0, tokenAnswer.1, [:]) }
            let (status, data) = googleAnswer()
            return (status, data, [:])
        }
        let api = APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: InMemoryTokenStore(), deviceLabel: "iOS app (iPhone)")
        let config = try config()
        let flow = GoogleSignInFlow(config: config, transport: transport, api: api) { url, scheme in
            XCTAssertEqual(scheme, config.redirectScheme)
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "state" }?.value ?? ""
            return URL(string: "\(config.redirectURI)?code=CODE1&state=\(state)")!
        }
        return (flow, transport)
    }

    func testFlowSignsIn() async throws {
        let (flow, transport) = try makeFlow(googleAnswer: { (200, Data(#"{"result":"SESSION","accessToken":"A","refreshToken":"R","accessTokenExpiresIn":900,"accountId":"11111111-2222-4333-8444-555555555555","emailVerified":true}"#.utf8)) })
        let outcome = try await flow.run()
        XCTAssertEqual(outcome, .signedIn(SignedInAccount(accountId: Fixture.accountId, emailVerified: true)))

        let token = try XCTUnwrap(transport.requests.first { $0.url?.host == "oauth2.googleapis.com" })
        let form = String(decoding: token.httpBody ?? Data(), as: UTF8.self)
        XCTAssertTrue(form.contains("grant_type=authorization_code"))
        XCTAssertTrue(form.contains("code=CODE1"))
        XCTAssertTrue(form.contains("code_verifier="))
        XCTAssertFalse(form.contains("client_secret"))

        let api = try XCTUnwrap(transport.requests(toPath: "/api/v1/auth/google").first)
        XCTAssertEqual(Fixture.body(of: api)["idToken"] as? String, "G-ID-TOKEN")
        XCTAssertEqual(Fixture.body(of: api)["deviceLabel"] as? String, "iOS app (iPhone)")
    }

    func testFlowAsksForSignupWhenTheAccountIsNew() async throws {
        let (flow, _) = try makeFlow(googleAnswer: { (200, Data(#"{"result":"SIGNUP_REQUIRED","signupToken":"T","email":"a@example.com","firstName":"Ayşe","lastName":null}"#.utf8)) })
        let outcome = try await flow.run()
        XCTAssertEqual(outcome, .signupRequired(SignupPrefill(signupToken: "T", email: "a@example.com", firstName: "Ayşe", lastName: nil)))
    }

    func testFlowFailsWhenGoogleRefusesTheCode() async throws {
        let (flow, transport) = try makeFlow(googleAnswer: { (200, Data()) }, tokenAnswer: (400, Data(#"{"error":"invalid_grant"}"#.utf8)))
        do {
            _ = try await flow.run()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? GoogleOAuthError, .tokenExchangeFailed)
        }
        XCTAssertTrue(transport.requests(toPath: "/api/v1/auth/google").isEmpty, "no ID token, no API call")
    }

    func testFlowPassesApiErrorsOn() async throws {
        let (flow, _) = try makeFlow(googleAnswer: { (503, Fixture.errorJSON("PROVIDER_NOT_CONFIGURED")) })
        do {
            _ = try await flow.run()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual((error as? APIError)?.code, .providerNotConfigured)
        }
    }
}

@MainActor
final class GoogleSignInViewModelTests: XCTestCase {
    private let account = SignedInAccount(accountId: Fixture.accountId, emailVerified: true)

    private func model(google: (@Sendable () async throws -> SocialOutcome)?, signedIn: @escaping @MainActor (SignedInAccount) async -> Void = { _ in },
                       signup: @escaping @MainActor (SignupPrefill) -> Void = { _ in }) -> SignInViewModel {
        SignInViewModel(signIn: { _, _ in throw APIError.notSignedIn }, google: google, onSignedIn: signedIn, onSignupRequired: signup)
    }

    func testButtonHiddenWithoutGoogle() {
        XCTAssertFalse(model(google: nil).canUseGoogle)
        XCTAssertTrue(model(google: { .signedIn(SignedInAccount(accountId: Fixture.accountId, emailVerified: true)) }).canUseGoogle)
    }

    func testSignedInCallsBack() async {
        var received: SignedInAccount?
        let account = self.account
        let vm = model(google: { .signedIn(account) }, signedIn: { received = $0 })
        await vm.signInWithGoogle()
        XCTAssertEqual(received, account)
        XCTAssertNil(vm.failure)
    }

    func testSignupRequiredHandsOverThePrefill() async {
        var received: SignupPrefill?
        let prefill = SignupPrefill(signupToken: "T", email: "a@example.com", firstName: nil, lastName: nil)
        let vm = model(google: { .signupRequired(prefill) }, signup: { received = $0 })
        await vm.signInWithGoogle()
        XCTAssertEqual(received, prefill)
    }

    func testCancelShowsNothingAndDenyShowsAMessage() async {
        let cancelled = model(google: { throw GoogleOAuthError.cancelled })
        await cancelled.signInWithGoogle()
        XCTAssertNil(cancelled.failure)

        let denied = model(google: { throw GoogleOAuthError.accessDenied })
        await denied.signInWithGoogle()
        XCTAssertEqual(denied.failure, .googleDenied)
    }

    func testApiCodesMap() async {
        let cases: [(ErrorCode, SignInFailure)] = [(.providerNotConfigured, .googleNotConfigured), (.accountExistsUnverified, .accountExistsUnverified),
                                                   (.accountDisabled, .accountDisabled)]
        for (code, expected) in cases {
            let error = APIError.server(ServerError(status: 409, code: code))
            let vm = model(google: { throw error })
            await vm.signInWithGoogle()
            XCTAssertEqual(vm.failure, expected, "\(code)")
        }
    }
}

final class AppleSignInTests: XCTestCase {
    func testNonceHashIsLowercaseHexSHA256() {
        // SHA-256("abc")
        XCTAssertEqual(AppleNonce(raw: "abc").hashed, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertNotEqual(AppleNonce.make().raw, AppleNonce.make().raw)
    }

    private func flow(_ answer: @escaping @Sendable () -> (Int, Data)) -> (AppleSignInFlow, FakeTransport) {
        let transport = FakeTransport { _ in let (s, d) = answer(); return (s, d, [:]) }
        let api = APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: InMemoryTokenStore(), deviceLabel: "iOS app (iPhone)")
        return (AppleSignInFlow(api: api), transport)
    }

    func testSendsRawNonceAndNames() async throws {
        let (flow, transport) = flow { (200, Data(#"{"result":"SIGNUP_REQUIRED","signupToken":"T","email":null,"firstName":"Ayşe","lastName":null}"#.utf8)) }
        let nonce = AppleNonce(raw: "RAW")
        let outcome = try await flow.complete(AppleCredential(identityToken: "ID", authorizationCode: "AC", firstName: "Ayşe", lastName: nil), nonce: nonce)
        XCTAssertEqual(outcome, .signupRequired(SignupPrefill(signupToken: "T", email: nil, firstName: "Ayşe", lastName: nil)))
        let body = Fixture.body(of: try XCTUnwrap(transport.requests(toPath: "/api/v1/auth/apple").first))
        XCTAssertEqual(body["identityToken"] as? String, "ID")
        XCTAssertEqual(body["rawNonce"] as? String, "RAW")
        XCTAssertEqual(body["authorizationCode"] as? String, "AC")
    }

    @MainActor
    func testViewModelFlow() async {
        var signedIn: SignedInAccount?
        let account = SignedInAccount(accountId: Fixture.accountId, emailVerified: true)
        let vm = SignInViewModel(signIn: { _, _ in throw APIError.notSignedIn },
                                 apple: { _, nonce in
                                     XCTAssertEqual(nonce.hashed.count, 64)
                                     return .signedIn(account)
                                 },
                                 onSignedIn: { signedIn = $0 })
        XCTAssertTrue(vm.canUseApple)
        let hashed = vm.prepareApple()
        XCTAssertEqual(hashed.count, 64)
        await vm.finishApple(.success(AppleCredential(identityToken: "ID", authorizationCode: nil, firstName: nil, lastName: nil)))
        XCTAssertEqual(signedIn, account)

        // The nonce is single-use.
        signedIn = nil
        await vm.finishApple(.success(AppleCredential(identityToken: "ID", authorizationCode: nil, firstName: nil, lastName: nil)))
        XCTAssertNil(signedIn)
    }

    @MainActor
    func testCancelIsSilentAndNotConfiguredIsApple() async {
        let vm = SignInViewModel(signIn: { _, _ in throw APIError.notSignedIn },
                                 apple: { _, _ in throw APIError.server(ServerError(status: 503, code: .providerNotConfigured)) },
                                 onSignedIn: { _ in })
        _ = vm.prepareApple()
        await vm.finishApple(.failure(AppleSignInError.cancelled))
        XCTAssertNil(vm.failure)
        _ = vm.prepareApple()
        await vm.finishApple(.success(AppleCredential(identityToken: "ID", authorizationCode: nil, firstName: nil, lastName: nil)))
        XCTAssertEqual(vm.failure, .appleNotConfigured)
    }
}
