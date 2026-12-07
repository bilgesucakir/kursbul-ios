import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import KursbulKit

final class APIClientTests: XCTestCase {
    private func makeClient(store: InMemoryTokenStore, clock: TestClock = TestClock(), transport: FakeTransport) -> APIClient {
        APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: store, deviceLabel: "iOS app (iPhone)",
                  now: { clock.now })
    }

    func testLoginStoresRefreshTokenAndSendsBearerOnLaterCalls() async throws {
        let store = InMemoryTokenStore()
        let transport = FakeTransport { request in
            switch request.url!.path {
            case "/api/v1/auth/login": return (200, Fixture.authJSON(access: "A1", refresh: "R1"), [:])
            default: return (200, Fixture.accountJSON(), [:])
            }
        }
        let client = makeClient(store: store, transport: transport)

        let signedIn = try await client.signIn(email: "veli@example.com", password: "kursbul2026")
        XCTAssertEqual(signedIn.accountId, Fixture.accountId)
        XCTAssertEqual(try store.readRefreshToken(), "R1")

        let login = try XCTUnwrap(transport.requests(toPath: "/api/v1/auth/login").first)
        XCTAssertNil(login.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(Fixture.body(of: login)["deviceLabel"] as? String, "iOS app (iPhone)")

        let account = try await client.send(AccountAPI.account(Fixture.accountId))
        XCTAssertEqual(account.firstName, "Deniz")
        let get = try XCTUnwrap(transport.requests(toPath: "/api/v1/accounts/\(Fixture.accountId.uuidString.lowercased())").first)
        XCTAssertEqual(Fixture.bearer(of: get), "A1")
        XCTAssertEqual(get.httpMethod, "GET")
    }

    func testRefreshesOnceOn401AndRetries() async throws {
        let store = InMemoryTokenStore(refreshToken: "R1")
        let transport = FakeTransport { request in
            switch request.url!.path {
            case "/api/v1/auth/refresh":
                let old = Fixture.body(of: request)["refreshToken"] as? String
                return old == "R1"
                    ? (200, Fixture.authJSON(access: "A2", refresh: "R2"), [:])
                    : (401, Fixture.errorJSON("INVALID_REFRESH_TOKEN"), [:])
            default:
                return Fixture.bearer(of: request) == "A2"
                    ? (200, Fixture.accountJSON(), [:])
                    : (401, Fixture.errorJSON("UNAUTHENTICATED"), [:])
            }
        }
        let client = makeClient(store: store, transport: transport)
        // No access token in memory yet: the first call refreshes before sending.
        _ = try await client.send(AccountAPI.account(Fixture.accountId))
        XCTAssertEqual(transport.requests(toPath: "/api/v1/auth/refresh").count, 1)
        XCTAssertEqual(try store.readRefreshToken(), "R2", "rotation: the new refresh token is stored")
    }

    func testConcurrentCallsShareOneRefresh() async throws {
        let store = InMemoryTokenStore(refreshToken: "R1")
        let transport = FakeTransport { request in
            if request.url!.path == "/api/v1/auth/refresh" {
                try await Task.sleep(nanoseconds: 50_000_000)
                let old = Fixture.body(of: request)["refreshToken"] as? String
                // A second use of R1 would be theft for the API (doc 13 rotation).
                return old == "R1"
                    ? (200, Fixture.authJSON(access: "A2", refresh: "R2"), [:])
                    : (401, Fixture.errorJSON("INVALID_REFRESH_TOKEN"), [:])
            }
            return Fixture.bearer(of: request) == "A2"
                ? (200, Fixture.accountJSON(), [:])
                : (401, Fixture.errorJSON("UNAUTHENTICATED"), [:])
        }
        let client = makeClient(store: store, transport: transport)

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask { _ = try await client.send(AccountAPI.account(Fixture.accountId)) }
            }
            try await group.waitForAll()
        }
        XCTAssertEqual(transport.requests(toPath: "/api/v1/auth/refresh").count, 1)
        XCTAssertEqual(try store.readRefreshToken(), "R2")
    }

    func testRefusedRefreshEndsTheSession() async throws {
        let store = InMemoryTokenStore(refreshToken: "R-old")
        let transport = FakeTransport { _ in (401, Fixture.errorJSON("INVALID_REFRESH_TOKEN"), [:]) }
        let client = makeClient(store: store, transport: transport)

        do {
            _ = try await client.send(AccountAPI.account(Fixture.accountId))
            XCTFail("expected notSignedIn")
        } catch let error as APIError {
            XCTAssertEqual(error, .notSignedIn)
        }
        XCTAssertNil(try store.readRefreshToken())
        let restored = try await client.restoreSession()
        XCTAssertNil(restored)
    }

    func testRefreshesBeforeExpiry() async throws {
        let store = InMemoryTokenStore()
        let clock = TestClock()
        let transport = FakeTransport { request in
            switch request.url!.path {
            case "/api/v1/auth/login": return (200, Fixture.authJSON(access: "A1", refresh: "R1", expiresIn: 900), [:])
            case "/api/v1/auth/refresh": return (200, Fixture.authJSON(access: "A2", refresh: "R2"), [:])
            default: return (200, Fixture.accountJSON(), [:])
            }
        }
        let client = makeClient(store: store, clock: clock, transport: transport)
        try await client.signIn(email: "veli@example.com", password: "kursbul2026")

        clock.advance(by: 800)
        _ = try await client.send(AccountAPI.account(Fixture.accountId))
        XCTAssertEqual(transport.requests(toPath: "/api/v1/auth/refresh").count, 0)

        clock.advance(by: 80) // 880 s: inside the 30 s margin
        _ = try await client.send(AccountAPI.account(Fixture.accountId))
        XCTAssertEqual(transport.requests(toPath: "/api/v1/auth/refresh").count, 1)
    }

    func testNetworkFailureKeepsTheRefreshToken() async throws {
        let store = InMemoryTokenStore(refreshToken: "R1")
        let transport = FakeTransport { _ in throw URLError(.notConnectedToInternet) }
        let client = makeClient(store: store, transport: transport)
        do {
            _ = try await client.restoreSession()
            XCTFail("expected a network error")
        } catch let error as APIError {
            XCTAssertEqual(error, .network(.offline))
        }
        XCTAssertEqual(try store.readRefreshToken(), "R1")
    }

    func testServerErrorsAreMapped() async throws {
        let transport = FakeTransport { _ in (401, Fixture.errorJSON("INVALID_CREDENTIALS"), [:]) }
        let client = makeClient(store: InMemoryTokenStore(), transport: transport)
        do {
            try await client.signIn(email: "veli@example.com", password: "wrongpass1")
            XCTFail("expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error.code, .invalidCredentials)
            XCTAssertEqual(error.status, 401)
        }
        // A login 401 is not a session problem: no refresh attempt.
        XCTAssertEqual(transport.requests(toPath: "/api/v1/auth/refresh").count, 0)
    }

    func testSignOutRevokesAndForgets() async throws {
        let store = InMemoryTokenStore()
        let transport = FakeTransport { request in
            switch request.url!.path {
            case "/api/v1/auth/login": return (200, Fixture.authJSON(access: "A1", refresh: "R1"), [:])
            default: return (204, Data(), [:])
            }
        }
        let client = makeClient(store: store, transport: transport)
        try await client.signIn(email: "veli@example.com", password: "kursbul2026")
        await client.signOut()

        let logout = try XCTUnwrap(transport.requests(toPath: "/api/v1/auth/logout").first)
        XCTAssertEqual(Fixture.body(of: logout)["refreshToken"] as? String, "R1")
        XCTAssertEqual(Fixture.bearer(of: logout), "A1")
        XCTAssertNil(try store.readRefreshToken())
        let accountId = await client.session.accountId
        XCTAssertNil(accountId)
    }

    func testPathSegmentsAreEncoded() throws {
        let requester = Requester(baseURL: Fixture.baseURL, transport: FakeTransport { _ in (200, Data(), [:]) })
        let endpoint = Endpoint<EmptyResponse>(.get, ["courses", "a/b"], query: [QueryItem("q", "yüzme & tenis")])
        let request = try requester.makeRequest(endpoint, accessToken: nil)
        XCTAssertEqual(request.url?.absoluteString.hasPrefix("https://api.example.test/api/v1/courses/a%2Fb?"), true)
        XCTAssertEqual(Requester.encodeSegment(".."), "%2E%2E")
        XCTAssertEqual(Requester.encodeSegment("İpek"), "%C4%B0pek")
    }
}
