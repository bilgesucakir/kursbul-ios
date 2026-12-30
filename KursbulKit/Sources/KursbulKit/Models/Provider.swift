import Foundation

// API docs 15 (providers), 16 (courses), 19 (applications), 20 (chat). Only the fields the Kurum
// overview reads; the API sends more and unknown fields are ignored.

public enum ProviderRole: String, UnknownCaseCodable {
    case owner = "OWNER"
    case staff = "STAFF"
    case unknown = "UNKNOWN"
}

/// `GET /accounts/{accountId}/provider`. 404 `NO_PROVIDER` when the manager has not created a Kurum yet.
public struct ProviderSummary: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let name: String
    /// The caller's own role; the server also checks it on every call.
    public let myRole: ProviderRole?
    public let providerType: String?
    public let logo: ImageResponse?

    public init(id: UUID, name: String, myRole: ProviderRole?, providerType: String? = nil, logo: ImageResponse? = nil) {
        self.id = id
        self.name = name
        self.myRole = myRole
        self.providerType = providerType
        self.logo = logo
    }
}

public struct ProviderLocation: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let label: String?
    public let addressLine: String?
    public let districtName: String
    public let hasCoordinates: Bool

    public init(id: UUID, label: String?, addressLine: String?, districtName: String, hasCoordinates: Bool) {
        self.id = id
        self.label = label
        self.addressLine = addressLine
        self.districtName = districtName
        self.hasCoordinates = hasCoordinates
    }
}

public enum MembershipState: String, UnknownCaseCodable {
    case freePeriod = "FREE_PERIOD"
    case active = "ACTIVE"
    case grace = "GRACE"
    case none = "NONE"
    case unknown = "UNKNOWN"
}

public struct Membership: Decodable, Sendable, Equatable {
    public let state: MembershipState
    public let freePeriodEndsAt: Date?
    public let expiresAt: Date?
    public let autoRenew: Bool?
    /// False before launch: nothing is said about the plan then.
    public let enforce: Bool

    public init(state: MembershipState, freePeriodEndsAt: Date?, expiresAt: Date?, autoRenew: Bool?, enforce: Bool) {
        self.state = state
        self.freePeriodEndsAt = freePeriodEndsAt
        self.expiresAt = expiresAt
        self.autoRenew = autoRenew
        self.enforce = enforce
    }
}

public enum CourseStatus: String, UnknownCaseCodable {
    case draft = "DRAFT"
    case published = "PUBLISHED"
    case archived = "ARCHIVED"
    case unknown = "UNKNOWN"
}

public struct CourseSummary: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let name: String
    public let status: CourseStatus
    public let acceptingApplications: Bool

    public init(id: UUID, name: String, status: CourseStatus, acceptingApplications: Bool) {
        self.id = id
        self.name = name
        self.status = status
        self.acceptingApplications = acceptingApplications
    }
}

/// One thread of the Kurum's inbox. The API has no unread count, so the overview counts the threads with unread messages.
public struct ProviderConversationSummary: Decodable, Sendable, Equatable {
    public let unreadCount: Int

    public init(unreadCount: Int) {
        self.unreadCount = unreadCount
    }
}

public struct PagedResponse<Item: Decodable & Sendable>: Decodable, Sendable {
    public let items: [Item]
    public let page: Int
    public let size: Int
    public let totalElements: Int
    public let totalPages: Int

    public init(items: [Item], page: Int, size: Int, totalElements: Int, totalPages: Int) {
        self.items = items
        self.page = page
        self.size = size
        self.totalElements = totalElements
        self.totalPages = totalPages
    }
}

extension PagedResponse: Encodable where Item: Encodable {}
extension PagedResponse: Equatable where Item: Equatable {}

public enum ProviderAPI {
    public static func forAccount(_ accountId: UUID) -> Endpoint<ProviderSummary> {
        Endpoint(.get, ["accounts", accountId.pathSegment, "provider"])
    }

    public static func locations(_ providerId: UUID) -> Endpoint<[ProviderLocation]> {
        Endpoint(.get, ["providers", providerId.pathSegment, "locations"])
    }

    public static func membership(_ providerId: UUID) -> Endpoint<Membership> {
        Endpoint(.get, ["providers", providerId.pathSegment, "membership"])
    }

    /// Every status, archived courses too (doc 16). `size` 1 to 100.
    public static func courses(_ providerId: UUID, size: Int = 100) -> Endpoint<PagedResponse<CourseSummary>> {
        Endpoint(.get, ["providers", providerId.pathSegment, "courses"],
                 query: [QueryItem("page", "0"), QueryItem("size", String(size))])
    }

    /// With `size` 1, `totalElements` is the count. `unseen` and `status` (for example `TRYOUT_PENDING`) narrow it.
    public static func applications(_ providerId: UUID, unseen: Bool? = nil, status: String? = nil,
                                    size: Int = 1) -> Endpoint<PagedResponse<EmptyResponse>> {
        var query: [QueryItem] = []
        if let status { query.append(QueryItem("status", status)) }
        if let unseen { query.append(QueryItem("unseen", unseen ? "true" : "false")) }
        query.append(QueryItem("page", "0"))
        query.append(QueryItem("size", String(size)))
        return Endpoint(.get, ["providers", providerId.pathSegment, "applications"], query: query)
    }

    public static func conversations(_ providerId: UUID, size: Int = 100) -> Endpoint<PagedResponse<ProviderConversationSummary>> {
        Endpoint(.get, ["providers", providerId.pathSegment, "conversations"],
                 query: [QueryItem("sort", "NEWEST"), QueryItem("page", "0"), QueryItem("size", String(size))])
    }
}
