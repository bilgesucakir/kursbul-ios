import Foundation
import XCTest
@testable import KursbulKit

/// Talks to a real, local API. Skipped unless `KURSBUL_INTEGRATION_API` is set, e.g.
/// `KURSBUL_INTEGRATION_API=http://localhost:8080 swift test --filter IntegrationTests`.
/// Only made-up data. Never point this at a shared or production API: it registers an account.
final class IntegrationTests: XCTestCase {
    private func makeClient() throws -> (APIClient, InMemoryTokenStore) {
        guard let text = ProcessInfo.processInfo.environment["KURSBUL_INTEGRATION_API"],
              let url = URL(string: text) else {
            throw XCTSkip("KURSBUL_INTEGRATION_API not set")
        }
        let store = InMemoryTokenStore()
        let client = APIClient(baseURL: url, transport: URLSessionTransport.makeDefault(), tokenStore: store,
                               deviceLabel: "integration test")
        return (client, store)
    }

    func testLegalVersions() async throws {
        let (client, _) = try makeClient()
        let versions = try await client.send(LegalAPI.versions())
        XCTAssertFalse(versions.terms.version.isEmpty)
        XCTAssertTrue(versions.privacy.urlTr.hasPrefix("https://"))
    }

    func testCitiesAreTurkishProvinces() async throws {
        let (client, _) = try makeClient()
        let cities = try await client.send(ReferenceAPI.cities())
        XCTAssertEqual(cities.count, 81)
        XCTAssertEqual(cities.first(where: { $0.plateCode == 6 })?.name, "Ankara")
    }

    func testWrongPasswordIsInvalidCredentials() async throws {
        let (client, _) = try makeClient()
        do {
            _ = try await client.signIn(email: "nobody-\(UUID().uuidString.prefix(8))@example.com", password: "Wrong-Password-1")
            XCTFail("expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error.code, .invalidCredentials)
            XCTAssertEqual(error.status, 401)
        }
    }

    func testRegisterSignInAndReadAccount() async throws {
        let (client, store) = try makeClient()
        let versions = try await client.send(LegalAPI.versions())
        let email = "swift.it.\(UUID().uuidString.prefix(8).lowercased())@example.com"
        let password = "Kursbul-It-\(UUID().uuidString.prefix(6))!"

        _ = try await client.send(AuthAPI.register(RegisterRequest(
            email: email, password: password, firstName: "Deniz", lastName: "Örnek",
            birthDate: LocalDate(year: 1990, month: 1, day: 15)!, accountType: .user,
            acceptedTermsVersion: versions.terms.version, acceptedPrivacyVersion: versions.privacy.version)))

        let signedIn = try await client.signIn(email: email, password: password)
        XCTAssertFalse(signedIn.emailVerified, "the code was never entered")
        XCTAssertNotNil(try store.readRefreshToken())

        let account = try await client.send(AccountAPI.account(signedIn.accountId))
        XCTAssertEqual(account.email, email)
        XCTAssertEqual(account.accountType, .user)
        XCTAssertEqual(account.firstName, "Deniz")
        XCTAssertFalse(account.legalUpdateRequired)

        await client.signOut()
        XCTAssertNil(try store.readRefreshToken())
    }
}
