import XCTest
@testable import KursbulKit

final class CodingTests: XCTestCase {
    // MARK: Instants

    func testParsesInstantsWithAndWithoutFraction() throws {
        let plain = try XCTUnwrap(InstantFormat.parse("2026-12-07T09:15:30Z"))
        XCTAssertEqual(plain.timeIntervalSince1970, 1_796_634_930, accuracy: 0.000_001)

        let micro = try XCTUnwrap(InstantFormat.parse("2026-12-07T09:15:30.123456Z"))
        XCTAssertEqual(micro.timeIntervalSince1970, 1_796_634_930.123456, accuracy: 0.000_001)

        let milli = try XCTUnwrap(InstantFormat.parse("2026-12-07T09:15:30.5Z"))
        XCTAssertEqual(milli.timeIntervalSince1970, 1_796_634_930.5, accuracy: 0.000_001)

        let offset = try XCTUnwrap(InstantFormat.parse("2026-12-07T12:15:30+03:00"))
        XCTAssertEqual(offset, plain)
    }

    func testRefusesBrokenInstants() {
        for text in ["", "2026-12-07", "2026-12-07T09:15:30", "2026-02-30T00:00:00Z", "2026-12-07T24:00:00Z",
                     "2026-12-07T09:15:30.Z", "2026-12-07 09:15:30Z", "2026-12-07T09:15:30Zjunk"] {
            XCTAssertNil(InstantFormat.parse(text), text)
        }
    }

    func testFormatRoundTrips() throws {
        let date = try XCTUnwrap(InstantFormat.parse("2026-12-07T09:15:30.250Z"))
        XCTAssertEqual(InstantFormat.format(date), "2026-12-07T09:15:30.250Z")
        XCTAssertEqual(InstantFormat.format(Date(timeIntervalSince1970: 0)), "1970-01-01T00:00:00.000Z")
    }

    // MARK: LocalDate

    func testLocalDate() throws {
        XCTAssertEqual(LocalDate(isoString: "1990-05-17"), LocalDate(year: 1990, month: 5, day: 17))
        XCTAssertNil(LocalDate(isoString: "1990-02-30"))
        XCTAssertNil(LocalDate(isoString: "17.05.1990"))
        XCTAssertNil(LocalDate(isoString: "1990-5-17"))
        XCTAssertEqual(LocalDate(isoString: "2024-02-29")?.isoString, "2024-02-29")
        XCTAssertTrue(LocalDate(year: 2026, month: 1, day: 1)! < LocalDate(year: 2026, month: 1, day: 2)!)

        let encoded = try JSONCoding.makeEncoder().encode(["birthDate": LocalDate(year: 2001, month: 3, day: 4)!])
        XCTAssertEqual(String(decoding: encoded, as: UTF8.self), #"{"birthDate":"2001-03-04"}"#)
    }

    func testTodayInIstanbulUsesTheIstanbulDay() throws {
        // 2026-12-06T22:30:00Z is already 7 December in Istanbul (UTC+3).
        let now = try XCTUnwrap(InstantFormat.parse("2026-12-06T22:30:00Z"))
        XCTAssertEqual(LocalDate.todayInIstanbul(now: now), LocalDate(year: 2026, month: 12, day: 7))
    }

    // MARK: Models

    func testDecodesAccountWithUnknownEnumValues() throws {
        let json = Data("""
        {
          "id": "11111111-2222-4333-8444-555555555555", "accountType": "SOMETHING_NEW", "email": "veli@example.com",
          "emailVerified": true, "firstName": "Deniz", "lastName": "Örnek", "phone": null,
          "birthDate": "1990-05-17", "status": "ACTIVE", "hasPassword": true,
          "homeCityId": 34, "homeCityName": "İstanbul", "homeDistrictId": null, "homeDistrictName": null,
          "homeNeighborhoodId": null, "homeNeighborhoodName": null, "language": "TR",
          "createdAt": "2026-12-01T08:00:00.123456Z",
          "acceptedTermsVersion": "2026-12-01", "acceptedPrivacyVersion": "2026-12-01",
          "legalUpdateRequired": false, "aFieldAddedLater": 1
        }
        """.utf8)
        let account = try JSONCoding.makeDecoder().decode(AccountResponse.self, from: json)
        XCTAssertEqual(account.accountType, .unknown)
        XCTAssertEqual(account.status, .active)
        XCTAssertEqual(account.language, .tr)
        XCTAssertEqual(account.birthDate, LocalDate(year: 1990, month: 5, day: 17))
        XCTAssertNil(account.phone)
        XCTAssertFalse(account.legalUpdateRequired)
    }

    func testDecodesSocialSignInResponses() throws {
        let session = Data("""
        {"result":"SESSION","accessToken":"a","refreshToken":"r","accessTokenExpiresIn":900,
         "accountId":"11111111-2222-4333-8444-555555555555","emailVerified":true}
        """.utf8)
        guard case .session(let auth) = try JSONCoding.makeDecoder().decode(SocialSignInResponse.self, from: session) else {
            return XCTFail("expected a session")
        }
        XCTAssertEqual(auth.accessTokenExpiresIn, 900)

        let signup = Data(#"{"result":"SIGNUP_REQUIRED","signupToken":"s","email":"veli@example.com"}"#.utf8)
        guard case .signupRequired(let prefill) = try JSONCoding.makeDecoder().decode(SocialSignInResponse.self, from: signup) else {
            return XCTFail("expected sign-up")
        }
        XCTAssertNil(prefill.firstName)

        let other = Data(#"{"result":"SOMETHING_ELSE"}"#.utf8)
        XCTAssertEqual(try JSONCoding.makeDecoder().decode(SocialSignInResponse.self, from: other), .unknown)
    }

    func testSecretsAreHiddenFromDescriptions() {
        let auth = AuthResponse(accessToken: "secret-a", refreshToken: "secret-r", accessTokenExpiresIn: 900,
                                accountId: Fixture.accountId, emailVerified: true)
        XCTAssertFalse(String(describing: auth).contains("secret"))
        XCTAssertFalse(String(reflecting: auth).contains("secret"))
        XCTAssertFalse(String(describing: LoginRequest(email: "e", password: "secret-p", deviceLabel: nil)).contains("secret"))
    }

    func testProfileUpdateLeavesOutNilFields() throws {
        let request = UpdateProfileRequest(firstName: "Deniz", lastName: "Örnek")
        let json = String(decoding: try JSONCoding.makeEncoder().encode(request), as: UTF8.self)
        XCTAssertEqual(json, #"{"firstName":"Deniz","lastName":"Örnek"}"#)
    }

    // MARK: Errors

    func testServerErrorKeepsCodeAndFieldErrorsButNotMessage() {
        let data = Data(#"{"status":400,"code":"VALIDATION_FAILED","message":"x","fieldErrors":[{"field":"email","code":"Email"}]}"#.utf8)
        let error = ServerError.from(status: 400, data: data, retryAfterHeader: nil)
        XCTAssertEqual(error.code, .validationFailed)
        XCTAssertEqual(error.fieldErrors, [FieldError(field: "email", code: "Email")])

        let plain = ServerError.from(status: 429, data: Fixture.errorJSON("TOO_MANY_REQUESTS"), retryAfterHeader: "60")
        XCTAssertEqual(plain.code, .tooManyRequests)
        XCTAssertEqual(plain.retryAfter, 60)
        XCTAssertEqual(plain.fieldErrors, [])

        let empty = ServerError.from(status: 502, data: Data("<html>".utf8), retryAfterHeader: nil)
        XCTAssertEqual(empty.code, .unknown)
        XCTAssertEqual(empty.status, 502)
    }

    func testVersionConflict() {
        XCTAssertTrue(APIError.server(ServerError(status: 409, code: .staleVersion)).isVersionConflict)
        XCTAssertFalse(APIError.server(ServerError(status: 409, code: .savedCoursesLimit)).isVersionConflict)
    }
}
