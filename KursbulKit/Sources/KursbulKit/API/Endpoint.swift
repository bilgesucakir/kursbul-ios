import Foundation

public enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}

/// A JSON request body, encoded when the request is built.
public struct RequestBody: Sendable {
    let encode: @Sendable (JSONEncoder) throws -> Data

    public init<Value: Encodable & Sendable>(_ value: Value) {
        self.encode = { encoder in try encoder.encode(value) }
    }
}

public struct QueryItem: Sendable, Equatable {
    public let name: String
    public let value: String?

    public init(_ name: String, _ value: String?) {
        self.name = name
        self.value = value
    }
}

/// One API call: method, path under `/api/v1`, query, body and the answer type.
/// Path segments are kept apart and percent-encoded one by one, so an id can never change the route.
public struct Endpoint<Response: Decodable & Sendable>: Sendable {
    public let method: HTTPMethod
    public let path: [String]
    public let query: [QueryItem]
    public let body: RequestBody?
    /// Sends `Authorization: Bearer …` and refreshes on 401. False for the public auth endpoints.
    public let requiresAuth: Bool

    public init(
        _ method: HTTPMethod,
        _ path: [String],
        query: [QueryItem] = [],
        body: RequestBody? = nil,
        requiresAuth: Bool = true
    ) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
        self.requiresAuth = requiresAuth
    }
}

/// For 202 / 204 answers, or answers whose body the app does not need. The body is not read.
public struct EmptyResponse: Decodable, Sendable, Equatable {
    public init() {}
    public init(from decoder: any Decoder) throws {}
}

extension UUID {
    /// Lower case, as the API writes ids.
    var pathSegment: String { uuidString.lowercased() }
}
