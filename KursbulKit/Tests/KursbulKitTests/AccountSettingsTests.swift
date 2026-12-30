import Foundation
import XCTest
@testable import KursbulKit

@MainActor
final class AccountSettingsTests: XCTestCase {
    private let accountId = Fixture.accountId

    private func client(_ handler: @escaping @Sendable (URLRequest) -> (Int, Data)) -> (APIClient, FakeTransport) {
        let transport = FakeTransport { request in
            if request.url?.path.hasSuffix("/auth/refresh") == true { return (200, Fixture.authJSON(access: "A", refresh: "R"), [:]) }
            let (status, data) = handler(request)
            return (status, data, [:])
        }
        return (APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: InMemoryTokenStore(refreshToken: "R1"),
                          deviceLabel: "iOS app (iPhone)"), transport)
    }

    private func account(phone: String? = nil) -> AccountResponse {
        try! JSONCoding.makeDecoder().decode(AccountResponse.self, from: Fixture.accountJSON())
    }

    func testProfileSavesAFullReplaceAndKeepsTheHomeLocation() async {
        let (api, transport) = client { _ in
            (200, Data("""
            {"id":"\(Fixture.accountId.uuidString.lowercased())","accountType":"USER","email":"veli@example.com","emailVerified":true,
             "firstName":"Ada","lastName":"Yılmaz","phone":"+905321234567","status":"ACTIVE","hasPassword":true,"homeCityId":34,
             "language":"TR","createdAt":"2026-12-01T08:00:00Z","legalUpdateRequired":false}
            """.utf8))
        }
        let model = ProfileFormModel(api: api, account: account())
        model.firstName = "  ada "
        model.lastName = "Yılmaz"
        model.phone = " 0532 123 45 67 "
        XCTAssertTrue(model.hasChanges)
        await model.save()
        XCTAssertTrue(model.saved)
        XCTAssertEqual(model.phone, "+905321234567")
        let put = transport.requests(toPath: "/api/v1/accounts/\(accountId.uuidString.lowercased())/profile")
        XCTAssertEqual(put.first?.httpMethod, "PUT")
        let body = Fixture.body(of: put[0])
        XCTAssertEqual(body["phone"] as? String, "0532 123 45 67")
        XCTAssertNil(body["language"], "the language is left out so the API keeps it")
    }

    func testProfileSendsANewLanguageAndAHomeLocationOnlyWhenComplete() async {
        let (api, transport) = client { _ in (200, Fixture.accountJSON()) }
        let path = "/api/v1/accounts/\(accountId.uuidString.lowercased())/profile"
        let model = ProfileFormModel(api: api, account: account())
        model.homeCityId = 34
        XCTAssertTrue(model.homeLocationIncomplete)
        await model.save()
        XCTAssertTrue(transport.requests(toPath: path).isEmpty, "a city without a district is not sent")

        model.homeDistrictId = 7
        model.language = .en
        await model.save()
        let body = Fixture.body(of: transport.requests(toPath: path)[0])
        XCTAssertEqual(body["homeCityId"] as? Int, 34)
        XCTAssertEqual(body["homeDistrictId"] as? Int, 7)
        XCTAssertEqual(body["language"] as? String, "EN")
    }

    func testProfileWithABadNameSendsNothing() async {
        let (api, transport) = client { _ in (200, Fixture.accountJSON()) }
        let model = ProfileFormModel(api: api, account: account())
        model.firstName = ""
        await model.save()
        XCTAssertEqual(model.firstNameIssue, .nameRequired)
        XCTAssertTrue(transport.requests(toPath: "/api/v1/accounts/\(accountId.uuidString.lowercased())/profile").isEmpty)
    }

    func testSwitchesDefaultToOnAndSaveOnlyTheShownOnes() async {
        let (api, transport) = client { request in
            if request.httpMethod == "PUT" { return (200, Data(#"{"preferences":[]}"#.utf8)) }
            return (200, Data(#"{"preferences":[{"type":"NEW_MESSAGE","channel":"EMAIL","enabled":false},{"type":"NEW_MESSAGE","channel":"PUSH","enabled":true}]}"#.utf8))
        }
        let model = NotificationSwitchesModel(api: api, accountId: accountId, accountType: .providerManager)
        await model.loadIfNeeded()
        XCTAssertEqual(model.types, ["NEW_APPLICATION", "APPLICATION_STATUS", "NEW_MESSAGE"])
        XCTAssertEqual(model.enabled["NEW_APPLICATION"], true)
        XCTAssertEqual(model.enabled["NEW_MESSAGE"], false)
        XCTAssertFalse(model.hasChanges)
        model.enabled["NEW_APPLICATION"] = false
        XCTAssertTrue(model.hasChanges)
        await model.save()
        XCTAssertTrue(model.saved)
        XCTAssertFalse(model.hasChanges)
        let put = transport.requests(toPath: "/api/v1/accounts/\(accountId.uuidString.lowercased())/notification-preferences").last { $0.httpMethod == "PUT" }
        let list = Fixture.body(of: put!)["preferences"] as? [[String: Any]]
        XCTAssertEqual(list?.count, 3)
        XCTAssertEqual(list?.first?["channel"] as? String, "EMAIL")
    }

    func testWeeklyNewCoursesIsAPushSwitchThatStartsOnForUsers() async {
        let (api, transport) = client { _ in (200, Data(#"{"preferences":[]}"#.utf8)) }
        let model = NotificationSwitchesModel(api: api, accountId: accountId, accountType: .user)
        await model.loadIfNeeded()
        XCTAssertEqual(model.enabled[NotificationSwitches.weekly], true)
        model.enabled[NotificationSwitches.weekly] = false
        XCTAssertTrue(model.hasChanges)
        await model.save()
        let put = transport.requests(toPath: "/api/v1/accounts/\(accountId.uuidString.lowercased())/notification-preferences").last { $0.httpMethod == "PUT" }
        let list = Fixture.body(of: put!)["preferences"] as? [[String: Any]]
        let weekly = list?.first { $0["type"] as? String == "NEW_COURSE_MATCH" }
        XCTAssertEqual(list?.count, 4)
        XCTAssertEqual(weekly?["channel"] as? String, "PUSH")
        XCTAssertEqual(weekly?["enabled"] as? Bool, false)
    }

    func testInterestsStopAtTwentyAndDropUnlistedBranches() async {
        let branches = (1...25).map { #"{"id":\#($0),"slug":"b\#($0)","type":"SPORTS","nameTr":"B\#($0)","nameEn":"B\#($0)"}"# }.joined(separator: ",")
        let (api, transport) = client { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/reference/branches") { return (200, Data("[\(branches)]".utf8)) }
            if request.httpMethod == "PUT" { return (200, Data(#"[{"id":2,"slug":"b2","nameTr":"B2","nameEn":"B2","type":"SPORTS"}]"#.utf8)) }
            return (200, Data(#"[{"id":2,"slug":"b2","nameTr":"B2","nameEn":"B2","type":"SPORTS"},{"id":999,"slug":"gone","nameTr":"G","nameEn":"G","type":"SPORTS"}]"#.utf8))
        }
        let model = InterestsModel(api: api, accountId: accountId)
        await model.loadIfNeeded()
        XCTAssertEqual(model.selected, [2], "a branch that is no longer listed is left out, so saving clears it")
        XCTAssertTrue(model.hasChanges, "saving would clear the unlisted branch")
        for id in 1...25 { model.toggle(id) }
        XCTAssertEqual(model.selected.count, InterestsModel.maxInterests)
        XCTAssertTrue(model.limitHit)
        model.toggle(1)
        XCTAssertFalse(model.limitHit)
        await model.save()
        XCTAssertTrue(model.saved)
        let put = transport.requests(toPath: "/api/v1/accounts/\(accountId.uuidString.lowercased())/branch-interests").last { $0.httpMethod == "PUT" }
        XCTAssertNotNil(put)
    }

    func testWeakNewPasswordSendsNothingAndSuccessFlagsDone() async {
        let (api, transport) = client { _ in (204, Data()) }
        let model = PasswordChangeModel(api: api, accountId: accountId)
        model.current = "old-password-1"
        model.new = "short"
        await model.submit()
        XCTAssertEqual(model.newIssue, .passwordWeak)
        XCTAssertFalse(model.done)
        XCTAssertTrue(transport.requests(toPath: "/api/v1/accounts/\(accountId.uuidString.lowercased())/password").isEmpty)
        model.new = "a-much-longer-password-1"
        await model.submit()
        XCTAssertTrue(model.done)
        XCTAssertEqual(model.current, "")
    }

    func testEmailChangeWithoutPasswordSendsTheCodeOfTheCurrentAddress() async {
        let (api, transport) = client { _ in (202, Data()) }
        let model = EmailChangeModel(api: api, accountId: accountId, hasPassword: false)
        await model.sendOldCode()
        XCTAssertTrue(model.oldCodeSent)
        model.newEmail = "new@example.com"
        model.secret = "123456"
        await model.request()
        XCTAssertEqual(model.stage, .confirm)
        let request = transport.requests(toPath: "/api/v1/accounts/\(accountId.uuidString.lowercased())/email-change").first
        let body = Fixture.body(of: request!)
        XCTAssertEqual(body["code"] as? String, "123456")
        XCTAssertNil(body["currentPassword"])
        XCTAssertFalse(EmailChangeModel.isCode("12345"))
        XCTAssertTrue(EmailChangeModel.isCode(" 123456 "))
    }

    func testManagedListReloadsAfterAnActionAndKeepsTheError() async {
        let (api, _) = client { request in
            if request.httpMethod == "DELETE" { return (409, Fixture.errorJSON("LAST_LOGIN_METHOD")) }
            return (200, Data("[]".utf8))
        }
        let id = accountId
        let model = ManagedListModel<IdentityResponse> { try await api.send(AccountAPI.identities(id)) }
        await model.loadIfNeeded()
        let ok = await model.run { _ = try await api.send(AccountAPI.unlinkIdentity(id, identityId: UUID())) }
        XCTAssertFalse(ok)
        XCTAssertEqual(model.actionError?.code, .lastLoginMethod)
    }

    func testDataExportKeepsTheJSONAndPrintsItReadable() async throws {
        let (api, _) = client { _ in (200, Data(#"{"account":{"email":"a@b.c","n":1,"ok":true,"x":null},"list":[1,2]}"#.utf8)) }
        let value = try await api.send(AccountSettingsAPI.dataExport(accountId))
        let text = String(decoding: try value.prettyData(), as: UTF8.self)
        XCTAssertTrue(text.contains("\"email\" : \"a@b.c\""))
        XCTAssertTrue(text.contains("\"x\" : null"))
    }
}
