import Foundation
import XCTest
@testable import KursbulKit

final class ReferenceAndLegalTests: XCTestCase {
    private func makeClient(_ transport: FakeTransport) -> APIClient {
        APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: InMemoryTokenStore(), deviceLabel: "test")
    }

    func testLegalVersionsDecodesAndSendsNoBearer() async throws {
        let json = Data("""
        {"terms":{"version":"2026-12-01","urlTr":"https://x.test/a","urlEn":"https://x.test/b"},
         "privacy":{"version":"2026-12-02","urlTr":"u","urlEn":"u"},
         "healthConsent":{"version":"v","urlTr":"u","urlEn":"u"},
         "guardian":{"version":"v","urlTr":"u","urlEn":"u"},
         "cookies":{"version":"v","urlTr":"u","urlEn":"u"}}
        """.utf8)
        let transport = FakeTransport { _ in (200, json, [:]) }
        let versions = try await makeClient(transport).send(LegalAPI.versions())
        XCTAssertEqual(versions.terms.version, "2026-12-01")
        XCTAssertEqual(versions.privacy.version, "2026-12-02")
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.url?.path, "/api/v1/legal/versions")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testCitiesDecode() async throws {
        let json = Data(#"[{"id":6,"slug":"ankara","name":"Ankara","plateCode":6},{"id":34,"slug":"istanbul","name":"İstanbul","plateCode":34}]"#.utf8)
        let transport = FakeTransport { _ in (200, json, [:]) }
        let cities = try await makeClient(transport).send(ReferenceAPI.cities())
        XCTAssertEqual(cities.map(\.name), ["Ankara", "İstanbul"])
        XCTAssertEqual(cities.last?.plateCode, 34)
        XCTAssertEqual(transport.requests.first?.url?.path, "/api/v1/reference/cities")
    }
}

@MainActor
final class SignInViewModelTests: XCTestCase {
    private let signedIn = SignedInAccount(accountId: Fixture.accountId, emailVerified: true)

    private func serverError(_ code: ErrorCode, status: Int) -> APIError {
        .server(ServerError(status: status, code: code, fieldErrors: []))
    }

    func testSuccessCallsBackAndClearsPassword() async {
        var received: SignedInAccount?
        let signedIn = self.signedIn
        let model = SignInViewModel(signIn: { _, _ in signedIn }, onSignedIn: { received = $0 })
        model.email = "  veli@example.com "
        model.password = "kursbul2026"
        await model.submit()
        XCTAssertEqual(received, signedIn)
        XCTAssertNil(model.failure)
        XCTAssertEqual(model.password, "")
        XCTAssertFalse(model.isWorking)
    }

    func testInvalidEmailStopsBeforeTheCall() async {
        let calls = CallCounter()
        let model = SignInViewModel(signIn: { _, _ in calls.increment(); throw APIError.notSignedIn }, onSignedIn: { _ in })
        model.email = "not-an-email"
        model.password = "x"
        await model.submit()
        XCTAssertEqual(model.failure, .emailInvalid)
        XCTAssertEqual(calls.value, 0)
    }

    func testServerCodesMapToFailures() async {
        let cases: [(ErrorCode, Int, SignInFailure)] = [
            (.invalidCredentials, 401, .invalidCredentials),
            (.emailNotVerified, 403, .emailNotVerified),
            (.accountDisabled, 403, .accountDisabled),
            (.tooManyRequests, 429, .tooManyRequests),
            ("SOMETHING_NEW", 500, .other),
        ]
        for (code, status, expected) in cases {
            let error = serverError(code, status: status)
            let model = SignInViewModel(signIn: { _, _ in throw error }, onSignedIn: { _ in })
            model.email = "veli@example.com"
            model.password = "x"
            await model.submit()
            XCTAssertEqual(model.failure, expected, "\(code)")
            XCTAssertEqual(model.password, "x", "password kept after failure")
        }
    }

    func testNetworkFailureIsOffline() async {
        let model = SignInViewModel(signIn: { _, _ in throw APIError.network(.offline) }, onSignedIn: { _ in })
        model.email = "veli@example.com"
        model.password = "x"
        await model.submit()
        XCTAssertEqual(model.failure, .offline)
    }
}

final class CallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func increment() { lock.lock(); count += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return count }
}
