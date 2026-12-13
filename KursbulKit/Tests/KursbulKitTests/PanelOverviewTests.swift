import Foundation
import XCTest
@testable import KursbulKit

final class OverviewLinesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func course(_ name: String, _ status: CourseStatus, accepting: Bool = true) -> CourseSummary {
        CourseSummary(id: UUID(), name: name, status: status, acceptingApplications: accepting)
    }

    private func location(_ label: String?, address: String? = nil, pin: Bool) -> ProviderLocation {
        ProviderLocation(id: UUID(), label: label, addressLine: address, districtName: "Kadıköy", hasCoordinates: pin)
    }

    func testCountsOnlyShowWhenPositive() {
        XCTAssertTrue(OverviewLines.applications(unseen: 0).isEmpty)
        XCTAssertEqual(OverviewLines.applications(unseen: 2).first?.fact, .newApplications(2))
        XCTAssertEqual(OverviewLines.tryouts(waiting: 1).first?.destination, .applications(status: "TRYOUT_PENDING"))
    }

    func testUnreadThreadsCountThreadsNotMessages() {
        let threads = [ProviderConversationSummary(unreadCount: 5), .init(unreadCount: 0), .init(unreadCount: 1)]
        XCTAssertEqual(OverviewLines.messages(threads, totalElements: 3).first?.fact, .unreadThreads(2, more: false))
        XCTAssertEqual(OverviewLines.messages(threads, totalElements: 250).first?.fact, .unreadThreads(2, more: true))
        XCTAssertTrue(OverviewLines.messages([.init(unreadCount: 0)], totalElements: 1).isEmpty)
    }

    func testDraftsAndClosedCourses() {
        let few = OverviewLines.courses([course("A", .draft), course("B", .published, accepting: false), course("C", .published), course("D", .archived, accepting: false)])
        XCTAssertEqual(few.map(\.fact), [.draftCourse("A"), .notAccepting("B")])
        XCTAssertEqual(few.map(\.action), [.finish, .open])

        let many = OverviewLines.courses((1...4).map { course("D\($0)", .draft) })
        XCTAssertEqual(many.map(\.fact), [.draftCourses(4)])
        XCTAssertEqual(many.first?.destination, .courses)
    }

    func testLocationsWithoutPin() {
        XCTAssertTrue(OverviewLines.locations([location("Ana", pin: true)]).isEmpty)
        XCTAssertEqual(OverviewLines.locations([location(nil, address: "", pin: false)]).first?.fact, .noPin("Kadıköy"))
        XCTAssertEqual(OverviewLines.locations([location("Şube", pin: false)]).first?.fact, .noPin("Şube"))
        XCTAssertEqual(OverviewLines.locations((1...4).map { _ in location("x", pin: false) }).first?.fact, .noPins(4))
    }

    func testMembershipOnlyWhenEnforcedAndSoon() {
        let day = 86_400.0
        func m(_ state: MembershipState, free: Double? = nil, expires: Double? = nil, renew: Bool? = nil, enforce: Bool = true) -> Membership {
            Membership(state: state, freePeriodEndsAt: free.map { now.addingTimeInterval($0 * day) },
                       expiresAt: expires.map { now.addingTimeInterval($0 * day) }, autoRenew: renew, enforce: enforce)
        }
        XCTAssertTrue(OverviewLines.membership(m(.none, enforce: false), now: now).isEmpty)
        XCTAssertEqual(OverviewLines.membership(m(.none), now: now).first?.fact, .noMembership)
        XCTAssertEqual(OverviewLines.membership(m(.grace), now: now).first?.fact, .membershipGrace)
        XCTAssertNotNil(OverviewLines.membership(m(.freePeriod, free: 10), now: now).first)
        XCTAssertTrue(OverviewLines.membership(m(.freePeriod, free: 90), now: now).isEmpty)
        XCTAssertNotNil(OverviewLines.membership(m(.active, expires: 5, renew: false), now: now).first)
        XCTAssertTrue(OverviewLines.membership(m(.active, expires: 5, renew: true), now: now).isEmpty)
    }
}

@MainActor
final class PanelOverviewModelTests: XCTestCase {
    private let providerId = UUID(uuidString: "aaaaaaaa-2222-4333-8444-555555555555")!

    nonisolated private static func page(_ items: String, total: Int) -> Data {
        Data(#"{"items":\#(items),"page":0,"size":1,"totalElements":\#(total),"totalPages":1}"#.utf8)
    }

    private func model(route: @escaping @Sendable (URLRequest) -> (Int, Data)) -> (PanelOverviewModel, FakeTransport) {
        let transport = FakeTransport { request in
            if request.url?.path.hasSuffix("/auth/refresh") == true { return (200, Fixture.authJSON(access: "A", refresh: "R"), [:]) }
            let (status, data) = route(request)
            return (status, data, [:])
        }
        let store = InMemoryTokenStore(refreshToken: "R1")
        let api = APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: store, deviceLabel: "iOS app (iPhone)")
        return (PanelOverviewModel(accountId: Fixture.accountId, api: api, now: { Date(timeIntervalSince1970: 1_800_000_000) }), transport)
    }

    func testNoProviderYet() async {
        let (model, _) = model { _ in (404, Fixture.errorJSON("NO_PROVIDER")) }
        await model.load()
        XCTAssertEqual(model.provider, .noProvider)
    }

    func testLoadsEachSourceAndKeepsGoingWhenOneFails() async {
        let id = providerId.uuidString.lowercased()
        let (model, transport) = model { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/provider") { return (200, Data(#"{"id":"\#(id)","name":"Moda Kursu","myRole":"STAFF"}"#.utf8)) }
            if path.hasSuffix("/applications") {
                let status = request.url?.query?.contains("TRYOUT_PENDING") == true
                return (200, Self.page("[]", total: status ? 0 : 3))
            }
            if path.hasSuffix("/conversations") { return (500, Fixture.errorJSON("INTERNAL_ERROR")) }
            if path.hasSuffix("/courses") {
                return (200, Self.page(#"[{"id":"\#(UUID().uuidString.lowercased())","name":"Resim","status":"DRAFT","acceptingApplications":true}]"#, total: 1))
            }
            if path.hasSuffix("/locations") { return (200, Data("[]".utf8)) }
            if path.hasSuffix("/membership") {
                return (200, Data(#"{"state":"NONE","planCode":"x","freePeriodEndsAt":null,"expiresAt":null,"autoRenew":null,"enforce":false}"#.utf8))
            }
            return (404, Fixture.errorJSON("NOT_FOUND"))
        }
        await model.load()

        XCTAssertEqual(model.provider, .ready(ProviderSummary(id: providerId, name: "Moda Kursu", myRole: .staff)))
        XCTAssertEqual(model.lines(in: .waiting).map(\.fact), [.newApplications(3)])
        XCTAssertTrue(model.hasFailed(.waiting), "messages failed, the rest still show")
        XCTAssertEqual(model.lines(in: .courses).map(\.fact).count, 1)
        XCTAssertTrue(model.lines(in: .provider).isEmpty)
        XCTAssertFalse(model.isEmpty)
        XCTAssertEqual(transport.requests.filter { $0.url?.path.hasSuffix("/applications") == true }.count, 2)
    }
}
