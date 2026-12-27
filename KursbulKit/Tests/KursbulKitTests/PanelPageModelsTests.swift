import Foundation
import XCTest
@testable import KursbulKit

@MainActor
final class PanelPageModelsTests: XCTestCase {
    private let pid = UUID(uuidString: "aaaaaaaa-2222-4333-8444-555555555555")!

    private func client(_ handler: @escaping @Sendable (URLRequest) -> (Int, Data)) -> APIClient {
        let transport = FakeTransport { request in
            if request.url?.path.hasSuffix("/auth/refresh") == true { return (200, Fixture.authJSON(access: "A", refresh: "R"), [:]) }
            let (status, data) = handler(request)
            return (status, data, [:])
        }
        return APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: InMemoryTokenStore(refreshToken: "R1"),
                         deviceLabel: "iOS app (iPhone)")
    }

    func testPagedListAppendsAndStops() async {
        let api = client { request in
            let page = request.url?.query?.contains("page=1") == true ? 1 : 0
            let id = UUID().uuidString.lowercased()
            let body = #"{"items":[{"id":"\#(id)","status":"SUBMITTED","courseName":"Resim","applicantFirstName":"Ada","applicantLastName":"Y","applicantAge":9,"submittedAt":"2026-12-01T10:00:00Z","unseen":true}],"page":\#(page),"size":1,"totalElements":2,"totalPages":2}"#
            return (200, Data(body.utf8))
        }
        let pid = pid
        let list = PagedListModel<ApplicationRow> { page in
            try await api.send(ProviderPagesAPI.applications(pid, status: nil, unseenOnly: false, page: page, size: 1))
        }
        await list.reload()
        XCTAssertEqual(list.items.count, 1)
        XCTAssertTrue(list.hasMore)
        await list.loadMore()
        XCTAssertEqual(list.items.count, 2)
        XCTAssertFalse(list.hasMore)
        XCTAssertEqual(list.totalElements, 2)
    }

    func testOwnerOnlyIsForbiddenNotFailed() async {
        let api = client { _ in (403, Fixture.errorJSON("OWNER_ONLY")) }
        let pid = pid
        let model = ResourceModel { try await api.send(ProviderPagesAPI.members(pid)) }
        await model.load()
        guard case .forbidden(let code) = model.state else { return XCTFail("expected forbidden") }
        XCTAssertEqual(code.rawValue, "OWNER_ONLY")
    }

    func testMembershipAndStatsDecode() async throws {
        let api = client { request in
            if request.url?.path.hasSuffix("/membership") == true {
                return (200, Data(#"{"state":"ACTIVE","planCode":"PRO","freePeriodEndsAt":null,"expiresAt":"2027-01-01T00:00:00Z","source":"APP_STORE","autoRenew":true,"purchasedByYou":false,"entitlements":[{"key":"MAX_COURSES","enabled":true,"limit":10,"used":3}],"enforce":true,"purchaseHint":"x"}"#.utf8))
            }
            return (200, Data(#"{"period":{"from":"2026-11-01","to":"2026-11-30"},"total":{"applications":4,"byStatus":{"SUBMITTED":4},"acceptedEver":0,"rejected":0,"acceptanceRate":null,"rejectionReasons":{}}}"#.utf8))
        }
        let membership = try await api.send(ProviderPagesAPI.membership(pid))
        XCTAssertEqual(membership.entitlements?.first?.used, 3)
        XCTAssertNotNil(membership.expiresAt)
        let stats = try await api.send(ProviderPagesAPI.applicationStats(pid, from: "2026-11-01", to: "2026-11-30"))
        XCTAssertEqual(stats.total.applications, 4)
        XCTAssertNil(stats.total.acceptanceRate)
    }
}

@MainActor
final class LoadOnceTests: XCTestCase {
    func testLoadIfNeededFetchesOnceEvenWhenCalledPerRow() async {
        let calls = CallCounter()
        let model = PagedListModel<Row> { _ in
            await calls.bump()
            return PagedResponse(items: [Row(id: 1)], page: 0, size: 20, totalElements: 1, totalPages: 1)
        }
        await model.loadIfNeeded()
        await model.loadIfNeeded()
        await model.loadIfNeeded()
        let count = await calls.value
        XCTAssertEqual(count, 1)
        XCTAssertEqual(model.items.count, 1)
    }

    func testListQueriesLeaveOutEmptyFilters() {
        func text<T>(_ endpoint: Endpoint<T>) -> String { endpoint.query.map { "\($0.name)=\($0.value ?? "")" }.joined(separator: "&") }
        let id = UUID()
        XCTAssertEqual(text(ProviderPagesAPI.courses(id, status: nil, page: 0)), "sort=NEWEST&page=0&size=20")
        XCTAssertEqual(text(ProviderPagesAPI.courses(id, status: .draft, q: "yüzme", sort: .nameAsc, page: 1)), "status=DRAFT&q=yüzme&sort=NAME_ASC&page=1&size=20")
        XCTAssertEqual(text(ProviderPagesAPI.applications(id, status: nil, unseenOnly: true, sort: .oldest, page: 0)), "unseen=true&sort=OLDEST&page=0&size=20")
        XCTAssertEqual(text(ProviderPagesAPI.conversations(id, sort: .nameDesc, page: 0)), "sort=NAME_DESC&page=0&size=20")
    }

    struct Row: Decodable, Sendable, Identifiable { let id: Int }
    actor CallCounter { var value = 0; func bump() { value += 1 } }
}
