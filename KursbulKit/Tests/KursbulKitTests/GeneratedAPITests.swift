import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import KursbulKit

/// The generated API layer (`tools/generate-api.py`): decoding, query building, uploads and downloads.
final class GeneratedAPITests: XCTestCase {
    private func signedInClient(_ transport: FakeTransport) async throws -> APIClient {
        let client = APIClient(baseURL: Fixture.baseURL, transport: transport, tokenStore: InMemoryTokenStore(), deviceLabel: "test")
        _ = try await client.signIn(email: "veli@example.com", password: "kursbul2026")
        return client
    }

    func testNotificationPageDecodesWithUnknownTypeAndMissingFields() throws {
        let json = Data("""
        {"items":[{"id":"aaaaaaaa-1111-4222-8333-444444444444","type":"SOMETHING_NEW","payload":{"courseId":"bbbbbbbb-1111-4222-8333-444444444444"},
        "read":false,"createdAt":"2026-12-13T09:30:00Z"}],"page":0,"size":20,"totalElements":1,"totalPages":1}
        """.utf8)
        let page = try JSONCoding.makeDecoder().decode(PagedResponse<NotificationResponse>.self, from: json)
        XCTAssertEqual(page.items.first?.type, .unknown)
        XCTAssertNil(page.items.first?.readAt)
        XCTAssertEqual(page.items.first?.payload?["courseId"], .string("bbbbbbbb-1111-4222-8333-444444444444"))
    }

    func testPublicCourseReadsTheUnwrappedCardFields() throws {
        // The API flattens the card into the course object (Jackson @JsonUnwrapped, doc 18).
        let json = Data("""
        {"id":"dddddddd-1111-4222-8333-444444444444","name":"Örnek Kurs","type":"SPORTS","free":false,"priceAmount":600,
         "currency":"TRY","billingPeriod":"PER_SESSION","acceptingApplications":true,"hasActiveDiscount":false,
         "online":false,"allGradeLevels":false,"sessionsPerWeek":2,
         "provider":{"id":"eeeeeeee-1111-4222-8333-444444444444","name":"Örnek Kurum"},
         "description":"Açıklama","healthReportRequired":false,"equipmentNeeded":false,"hasOtherFees":false}
        """.utf8)
        let course = try JSONCoding.makeDecoder().decode(PublicCourseResponse.self, from: json)
        XCTAssertEqual(course.card?.name, "Örnek Kurs")
        XCTAssertEqual(course.card?.acceptingApplications, true)
        XCTAssertEqual(course.card?.provider?.name, "Örnek Kurum")
        XCTAssertEqual(course.description, "Açıklama")
        let again = try JSONCoding.makeDecoder().decode(PublicCourseResponse.self, from: JSONEncoder().encode(course))
        XCTAssertEqual(again.card?.name, "Örnek Kurs")
    }

    func testCourseSearchSendsListsAsRepeatedParametersAndIsPublic() {
        let endpoint = PublicCourseEndpoints.search(request: CourseSearchRequest(q: "yüzme", types: [.sports, .music], free: true, page: 2))
        XCTAssertFalse(endpoint.requiresAuth)
        let pairs = endpoint.query.map { "\($0.name)=\($0.value ?? "")" }
        XCTAssertEqual(pairs, ["q=yüzme", "types=SPORTS", "types=MUSIC", "free=true", "page=2"])
    }

    func testUnsetRequestFieldsAreLeftOutOfTheBody() throws {
        // Jackson fails on unknown properties; nil fields are simply not sent.
        let body = try JSONEncoder().encode(EquipmentCreateRequest(name: "Top", quantity: 3))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["name", "quantity"])
    }

    func testMultipartUploadHasOnePartWithASafeFileName() async throws {
        let transport = FakeTransport { request in
            switch request.url!.path {
            case "/api/v1/auth/login": return (200, Fixture.authJSON(access: "A1", refresh: "R1"), [:])
            default: return (201, Data(#"{"id":"cccccccc-1111-4222-8333-444444444444","width":10,"height":20}"#.utf8), [:])
            }
        }
        let client = try await signedInClient(transport)
        let file = UploadFile(data: Data([0xFF, 0xD8, 0xFF]), fileName: "../evil\"name.jpg", mimeType: "image/jpeg")
        let image = try await client.send(ProviderImageEndpoints.putLogo(providerId: Fixture.accountId, file: file))
        XCTAssertEqual(image.width, 10)

        let request = try XCTUnwrap(transport.requests(toPath: "/api/v1/providers/\(Fixture.accountId.uuidString.lowercased())/logo").first)
        let contentType = try XCTUnwrap(request.value(forHTTPHeaderField: "Content-Type"))
        XCTAssertTrue(contentType.hasPrefix("multipart/form-data; boundary=kursbul-"))
        let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        XCTAssertTrue(body.contains(#"Content-Disposition: form-data; name="file"; filename="evilname.jpg""#))
        XCTAssertTrue(body.contains("Content-Type: image/jpeg"))
    }

    func testDownloadKeepsTheBytesAndTheServerFileName() async throws {
        let bytes = Data("PK-fake-xlsx".utf8)
        let transport = FakeTransport { request in
            switch request.url!.path {
            case "/api/v1/auth/login": return (200, Fixture.authJSON(access: "A1", refresh: "R1"), [:])
            default:
                XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "*/*")
                XCTAssertEqual(request.url?.query, "acknowledgeKvkk=true")
                return (200, bytes, ["Content-Disposition": #"attachment; filename="kursbul-malzeme-2026-12-13.xlsx""#,
                                     "Content-Type": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"])
            }
        }
        let client = try await signedInClient(transport)
        let file = try await client.send(EquipmentExportEndpoints.export(providerId: Fixture.accountId, acknowledgeKvkk: true))
        XCTAssertEqual(file.data, bytes)
        XCTAssertEqual(file.fileName, "kursbul-malzeme-2026-12-13.xlsx")
    }

    func testFileNameFromContentDispositionDropsPathParts() {
        XCTAssertEqual(DownloadedFile.fileName(fromContentDisposition: #"attachment; filename="../../x.pdf""#), "x.pdf")
        XCTAssertEqual(DownloadedFile.fileName(fromContentDisposition: "attachment; filename*=UTF-8''kursbul-%C3%B6zet.pdf"), "kursbul-özet.pdf")
        XCTAssertNil(DownloadedFile.fileName(fromContentDisposition: nil))
    }
}
