import Foundation
import XCTest
@testable import KursbulKit

@MainActor
final class PanelDetailsTests: XCTestCase {
    private let pid = UUID(uuidString: "aaaaaaaa-2222-4333-8444-555555555555")!
    private let appId = PanelDetailsTests.appIdValue
    private let courseId = PanelDetailsTests.courseIdValue
    private let threadId = PanelDetailsTests.threadIdValue
    nonisolated private static let appIdValue = UUID(uuidString: "bbbbbbbb-2222-4333-8444-555555555555")!
    nonisolated private static let courseIdValue = UUID(uuidString: "cccccccc-2222-4333-8444-555555555555")!
    nonisolated private static let threadIdValue = UUID(uuidString: "dddddddd-2222-4333-8444-555555555555")!

    private func client(_ handler: @escaping @Sendable (URLRequest) -> (Int, Data)) -> (APIClient, FakeTransport) {
        let transport = FakeTransport { request in
            if request.url?.path.hasSuffix("/auth/refresh") == true { return (200, Fixture.authJSON(access: "A", refresh: "R"), [:]) }
            let (status, data) = handler(request)
            return (status, data, [:])
        }
        return (APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: InMemoryTokenStore(refreshToken: "R1"),
                          deviceLabel: "iOS app (iPhone)"), transport)
    }

    /// A kurum made with only a name and a phone: the API sends every other field as null.
    func testAKurumWithOnlyANameAndAPhoneIsRead() async throws {
        let id = pid.uuidString.lowercased()
        let json = Data("""
        {"id":"\(id)","version":0,"active":true,"monthlySummaryEmail":true,"providerType":"CLUB","name":"Örnek Kulüp","description":null,
         "phone":"+905550000000","email":null,"website":null,"socialLinks":null,"workingHours":null,"workingHoursText":null,"ageMin":null,"ageMax":null,
         "activitiesText":null,"activeAthleteCount":null,"worksWithDisabilities":null,"disabilityApproach":null,"disabilityTypes":null,
         "disabilityOtherText":null,"staffExperienceText":null,"disabilityNotes":null,"keyPeople":null,"planCode":null,"logo":null,"myRole":"OWNER",
         "completeness":null,"createdAt":null,"updatedAt":null}
        """.utf8)
        let (api, _) = client { _ in (200, json) }
        let read = try await api.send(FullReadEndpoints.provider(pid))
        XCTAssertEqual(read.name, "Örnek Kulüp")
        XCTAssertNil(read.socialLinks)
        XCTAssertNil(read.keyPeople)
    }

    nonisolated private static func applicationJSON(status: String, version: Int) -> Data {
        Data("""
        {"id":"\(appIdValue.uuidString.lowercased())","version":\(version),"status":"\(status)","courseId":"\(courseIdValue.uuidString.lowercased())",
         "courseName":"Voleybol","providerName":"Kulüp","applicant":{"firstName":"Ada","lastName":"Y","birthDate":"2016-01-02","age":10,"gender":null,"phone":null,"grade":null},
         "relationship":"CHILD","guardian":{"firstName":"Ayşe","lastName":"Y","phone":"+905551112233","relationship":"MOTHER"},
         "notes":null,"healthWarningsAcknowledged":true,"health":null,"tryout":null,"rejectionReason":null,"rejectionNote":null,"removalNote":null,
         "submittedAt":"2026-12-01T10:00:00Z","updatedAt":"2026-12-01T10:00:00Z","firstResponseAt":null,"acceptedAt":null,"finalStatusAt":null,"conversationId":null}
        """.utf8)
    }

    nonisolated private static func courseJSON(status: String = "PUBLISHED", version: Int = 3, tryout: Bool) -> Data {
        Data("""
        {"id":"\(courseIdValue.uuidString.lowercased())","version":\(version),"status":"\(status)","type":"SPORTS","lessonFormat":"GROUP","name":"Voleybol",
         "tryoutRequired":\(tryout),"free":false,"priceAmount":500,"currency":"TRY","billingPeriod":"MONTHLY","acceptingApplications":true,"onAdminHold":false,
         "scheduleSlots":[{"dayOfWeek":1,"startTime":"17:00:00","endTime":"18:00:00"}],"updatedAt":"2026-12-01T10:00:00Z"}
        """.utf8)
    }

    private func threadRow(unread: Int = 0) -> ConversationRow {
        let json = """
        {"id":"\(threadId.uuidString.lowercased())","courseName":"Voleybol","userFirstName":"Ada","userLastName":"Y","lastMessageAt":null,"lastMessage":null,
         "unreadCount":\(unread),"blockedByMe":false,"canSend":true}
        """
        return try! JSONCoding.makeDecoder().decode(ConversationRow.self, from: Data(json.utf8))
    }

    nonisolated private static func messageJSON(_ id: String, own: Bool, text: String) -> String {
        #"{"id":"\#(id)","side":"\#(own ? "PROVIDER" : "USER")","own":\#(own),"senderName":null,"body":"\#(text)","kind":"TEXT","event":null,"courseId":null,"createdAt":"2026-12-01T10:00:00Z"}"#
    }

    func testActionsFollowTheStatusAndTheTryoutRule() {
        let early = ApplicationActions(status: .submitted, tryoutRequired: true)
        XCTAssertTrue(early.review)
        XCTAssertTrue(early.tryout)
        XCTAssertFalse(early.accept, "a tryout course is accepted only after the tryout")
        let direct = ApplicationActions(status: .inReview, tryoutRequired: false)
        XCTAssertFalse(direct.review)
        XCTAssertTrue(direct.accept)
        XCTAssertTrue(ApplicationActions(status: .tryoutPending, tryoutRequired: true).accept)
        XCTAssertTrue(ApplicationActions(status: .accepted, tryoutRequired: false).remove)
        XCTAssertFalse(ApplicationActions(status: .rejected, tryoutRequired: false).hasAny)
    }

    func testApplicationLoadsCourseRuleAndAcceptSendsTheVersion() async {
        let (api, transport) = client { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/accept") { return (200, Self.applicationJSON(status: "ACCEPTED", version: 8)) }
            if path.contains("/courses/") { return (200, Self.courseJSON(tryout: false)) }
            return (200, Self.applicationJSON(status: "SUBMITTED", version: 7))
        }
        let model = ApplicationDetailModel(api: api, providerId: pid, applicationId: appId)
        await model.loadIfNeeded()
        await model.loadIfNeeded()
        XCTAssertEqual(model.application?.applicant.firstName, "Ada")
        XCTAssertEqual(model.actions?.accept, true)
        XCTAssertEqual(transport.requests(toPath: "/api/v1/providers/\(pid.uuidString.lowercased())/applications/\(appId.uuidString.lowercased())").count, 1)

        await model.accept()
        XCTAssertEqual(model.application?.status, .accepted)
        let accept = transport.requests(toPath: "/api/v1/providers/\(pid.uuidString.lowercased())/applications/\(appId.uuidString.lowercased())/accept")
        XCTAssertEqual(accept.first?.httpMethod, "POST")
        XCTAssertEqual(Fixture.body(of: accept[0])["version"] as? Int, 7)
    }

    func testStaleVersionReloadsAndKeepsTheError() async {
        let (api, _) = client { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/review") { return (409, Fixture.errorJSON("STALE_VERSION")) }
            if path.contains("/courses/") { return (200, Self.courseJSON(tryout: false)) }
            return (200, Self.applicationJSON(status: "IN_REVIEW", version: 9))
        }
        let model = ApplicationDetailModel(api: api, providerId: pid, applicationId: appId)
        await model.load()
        await model.review()
        XCTAssertEqual(model.actionError?.code, .staleVersion)
        XCTAssertEqual(model.application?.version, 9)
    }

    func testRejectLeavesOutAnEmptyNote() async {
        let (api, transport) = client { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/reject") { return (200, Self.applicationJSON(status: "REJECTED", version: 8)) }
            if path.contains("/courses/") { return (200, Self.courseJSON(tryout: false)) }
            return (200, Self.applicationJSON(status: "SUBMITTED", version: 7))
        }
        let model = ApplicationDetailModel(api: api, providerId: pid, applicationId: appId)
        await model.load()
        await model.reject(reason: .courseFull, note: "   ")
        let call = transport.requests(toPath: "/api/v1/providers/\(pid.uuidString.lowercased())/applications/\(appId.uuidString.lowercased())/reject")
        let body = Fixture.body(of: call[0])
        XCTAssertEqual(body["reason"] as? String, "COURSE_FULL")
        XCTAssertNil(body["note"])
        XCTAssertEqual(model.application?.status, .rejected)
    }

    func testCoursePublishAndDelete() async {
        let (api, transport) = client { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "DELETE" { return (409, Fixture.errorJSON("COURSE_HAS_APPLICATIONS")) }
            if path.hasSuffix("/publish") { return (200, Self.courseJSON(status: "PUBLISHED", version: 4, tryout: false)) }
            return (200, Self.courseJSON(status: "DRAFT", tryout: false))
        }
        let model = CourseDetailModel(api: api, providerId: pid, courseId: courseId)
        await model.load()
        XCTAssertEqual(model.course?.status, .draft)
        await model.publish()
        XCTAssertEqual(model.course?.status, .published)
        XCTAssertEqual(model.course?.scheduleSlots?.first?.dayOfWeek, 1)
        await model.delete()
        XCTAssertEqual(model.actionError?.code?.rawValue, "COURSE_HAS_APPLICATIONS")
        XCTAssertFalse(model.isDeleted)
        XCTAssertEqual(transport.requests(toPath: "/api/v1/providers/\(pid.uuidString.lowercased())/courses/\(courseId.uuidString.lowercased())").count, 2, "the read and the delete")
    }

    func testThreadLoadsMarksReadSendsAndPollsOnlyNewMessages() async {
        let first = "11111111-2222-4333-8444-555555555555"
        let second = "22222222-2222-4333-8444-555555555555"
        let third = "33333333-2222-4333-8444-555555555555"
        let (api, transport) = client { request in
            let path = request.url?.path ?? ""
            let query = request.url?.query ?? ""
            if path.hasSuffix("/read") { return (200, Data(#"{"id":"\#(Self.threadIdValue.uuidString.lowercased())","userFirstName":"Ada","userLastName":"Y","unreadCount":0}"#.utf8)) }
            if path.hasSuffix("/messages"), request.httpMethod == "POST" { return (201, Data(Self.messageJSON(third, own: true, text: "Merhaba").utf8)) }
            if query.contains("after=") {
                return (200, Data(#"{"items":[\#(Self.messageJSON(second, own: false, text: "x")),\#(Self.messageJSON(third, own: true, text: "Merhaba"))],"hasMore":false}"#.utf8))
            }
            return (200, Data(#"{"items":[\#(Self.messageJSON(first, own: false, text: "Selam")),\#(Self.messageJSON(second, own: false, text: "x"))],"hasMore":true}"#.utf8))
        }
        let model = ThreadModel(api: api, providerId: pid, thread: threadRow(unread: 2))
        await model.loadIfNeeded()
        XCTAssertEqual(model.messages.count, 2)
        XCTAssertTrue(model.hasOlder)
        XCTAssertEqual(model.thread.unreadCount, 0)
        XCTAssertEqual(transport.requests(toPath: "/api/v1/providers/\(pid.uuidString.lowercased())/conversations/\(threadId.uuidString.lowercased())/read").count, 1)

        let sent = await model.send("  Merhaba ")
        XCTAssertTrue(sent)
        XCTAssertEqual(model.messages.last?.body, "Merhaba")
        await model.poll()
        XCTAssertEqual(model.messages.count, 3, "the sent message is not added twice")
    }

    func testBlockedThreadCannotSend() async {
        let json = """
        {"id":"\(threadId.uuidString.lowercased())","userFirstName":"Ada","userLastName":"Y","unreadCount":0,"blockedByMe":true,"canSend":false}
        """
        let row = try! JSONCoding.makeDecoder().decode(ConversationRow.self, from: Data(json.utf8))
        let (api, _) = client { _ in (500, Data()) }
        let model = ThreadModel(api: api, providerId: pid, thread: row)
        let sent = await model.send("hi")
        XCTAssertFalse(sent)
        XCTAssertTrue(model.isBlocked)
    }
}
