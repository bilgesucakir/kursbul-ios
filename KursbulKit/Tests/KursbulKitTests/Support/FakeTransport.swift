import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import KursbulKit

/// Answers requests from a handler and records them. No network.
final class FakeTransport: HTTPTransport, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) async throws -> (Int, Data, [String: String])

    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private let handler: Handler

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    private func record(_ request: URLRequest) {
        lock.lock()
        recorded.append(request)
        lock.unlock()
    }

    func requests(toPath path: String) -> [URLRequest] {
        requests.filter { $0.url?.path == path }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        record(request)
        let (status, data, headers) = try await handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        return (data, response)
    }
}

/// Made-up values only.
enum Fixture {
    static let baseURL = URL(string: "https://api.example.test")!
    static let accountId = UUID(uuidString: "11111111-2222-4333-8444-555555555555")!

    static func authJSON(access: String, refresh: String, expiresIn: Int = 900) -> Data {
        Data("""
        {"accessToken":"\(access)","refreshToken":"\(refresh)","accessTokenExpiresIn":\(expiresIn),
         "accountId":"\(accountId.uuidString.lowercased())","emailVerified":true}
        """.utf8)
    }

    static func accountJSON() -> Data {
        Data("""
        {"id":"\(accountId.uuidString.lowercased())","accountType":"USER","email":"veli@example.com",
         "emailVerified":true,"firstName":"Deniz","lastName":"Örnek","status":"ACTIVE","hasPassword":true,
         "language":"TR","createdAt":"2026-12-01T08:00:00Z","legalUpdateRequired":false}
        """.utf8)
    }

    static func errorJSON(_ code: String) -> Data {
        Data(#"{"code":"\#(code)","message":"fixed text"}"#.utf8)
    }

    static func body(of request: URLRequest) -> [String: Any] {
        guard let data = request.httpBody,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return object
    }

    static func bearer(of request: URLRequest) -> String? {
        request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) }
    }
}

/// A clock the tests move by hand.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_800_000_000)

    var now: Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func advance(by seconds: TimeInterval) {
        lock.lock()
        current = current.addingTimeInterval(seconds)
        lock.unlock()
    }
}
