import Foundation

// Reference data (cities, districts, ...). Public and cacheable.

public struct City: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let slug: String
    public let name: String
    public let plateCode: Int
}

public enum ReferenceAPI {
    /// `GET /reference/cities`: the 81 cities, ordered by plate code.
    public static func cities() -> Endpoint<[City]> {
        Endpoint(.get, ["reference", "cities"], requiresAuth: false)
    }
}
