import Foundation

// The answers behind the Kurum paneli pages (API docs 15, 16, 19, 20, 22, 27). Same fields as the web
// `kursbul-vue-ui/src/api/types.ts`; fields a screen does not show are left out, and the API's extra fields are ignored.
// Everything here is read-only: the pages show what the API holds; no health data or phone is in any list.

public struct ProviderDetail: Decodable, Sendable, Equatable {
    public let id: UUID
    public let active: Bool
    public let monthlySummaryEmail: Bool
    public let providerType: String
    public let name: String
    public let description: String?
    public let phone: String?
    public let email: String?
    public let website: String?
    public let socialLinks: [String: String]?
    public let workingHours: WorkingHours?
    public let workingHoursText: String?
    public let ageMin: Int?
    public let ageMax: Int?
    public let activitiesText: String?
    public let activeAthleteCount: Int?
    public let worksWithDisabilities: Bool?
    public let disabilityApproach: String?
    public let disabilityTypes: [String]?
    public let disabilityOtherText: String?
    public let staffExperienceText: String?
    public let disabilityNotes: String?
    public let keyPeople: [KeyPerson]?
    public let planCode: String?
    public let myRole: ProviderRole?
    public let completeness: Completeness?
    public let updatedAt: Date?

    public struct Completeness: Decodable, Sendable, Equatable {
        public let complete: Bool
        public let missing: [String]
    }
}

public struct KeyPerson: Decodable, Sendable, Equatable {
    public let name: String
    public let title: String?
    public let phone: String?
    public let email: String?
}

public struct WorkingHours: Decodable, Sendable, Equatable {
    public let days: [Day]
    public let publicHolidaysClosed: Bool

    public struct Day: Decodable, Sendable, Equatable {
        /// `MONDAY` … `SUNDAY`.
        public let day: String
        public let open: Bool
        public let opensAt: String?
        public let closesAt: String?
    }
}

public struct ServiceArea: Decodable, Sendable, Equatable {
    public let districtId: Int
    public let districtName: String
    public let cityName: String
}

public struct TransitStopInfo: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let stopName: String
    public let mode: String
    public let lineRefs: [String]?
    public let distanceM: Int?
}

public struct LocationDetail: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let label: String?
    public let addressLine: String?
    public let showExactAddress: Bool?
    public let districtName: String
    public let cityName: String
    public let neighborhoodName: String?
    public let hasCoordinates: Bool
    public let primary: Bool?
    /// Feature name to yes/no, for example `STEP_FREE_ACCESS`.
    public let accessibility: [String: Bool]?
    public let otherAccessibilityText: String?
    public let transitStops: [TransitStopInfo]?
}

public struct MemberInfo: Decodable, Sendable, Equatable, Identifiable {
    public let accountId: UUID
    public let firstName: String
    public let lastName: String
    public let email: String
    public let role: ProviderRole
    public let joinedAt: Date?

    public var id: UUID { accountId }
}

public struct InvitationInfo: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let email: String
    public let role: ProviderRole
    public let expiresAt: Date?
}

public struct Entitlement: Decodable, Sendable, Equatable {
    public let key: String
    public let enabled: Bool
    public let limit: Int?
    public let used: Int?
}

public struct MembershipDetail: Decodable, Sendable, Equatable {
    public let state: MembershipState
    public let planCode: String?
    public let freePeriodEndsAt: Date?
    public let expiresAt: Date?
    /// `APP_STORE`, `GOOGLE_PLAY` or `FREE_PERIOD`.
    public let source: String?
    public let autoRenew: Bool?
    public let purchasedByYou: Bool?
    public let entitlements: [Entitlement]?
    public let enforce: Bool
}

/// `GET /providers/{id}/courses/counts`.
public struct CourseCounts: Decodable, Sendable, Equatable {
    public let total: Int
    public let byStatus: [String: Int]
}

public struct CourseRow: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let status: CourseStatus
    public let name: String
    public let type: String?
    public let free: Bool?
    public let priceAmount: Double?
    public let currency: String?
    public let billingPeriod: String?
    public let discountedPriceAmount: Double?
    public let hasActiveDiscount: Bool?
    public let acceptingApplications: Bool
    public let onAdminHold: Bool?
    public let newApplicationCount: Int?
    public let pendingJoinCount: Int?
    public let updatedAt: Date?
}

public enum ApplicationStatus: String, UnknownCaseCodable, CaseIterable {
    case submitted = "SUBMITTED"
    case inReview = "IN_REVIEW"
    case tryoutPending = "TRYOUT_PENDING"
    case accepted = "ACCEPTED"
    case rejected = "REJECTED"
    case withdrawn = "WITHDRAWN"
    case left = "LEFT"
    case removed = "REMOVED"
    case courseDeleted = "COURSE_DELETED"
    case unknown = "UNKNOWN"
}

/// A row of the Kurum's application list: no health data, no phone.
public struct ApplicationRow: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let status: ApplicationStatus
    public let courseName: String
    public let applicantFirstName: String
    public let applicantLastName: String
    public let applicantAge: Int?
    public let submittedAt: Date?
    public let unseen: Bool
}

public struct ConversationRow: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let courseName: String?
    public let userFirstName: String
    public let userLastName: String
    public let lastMessageAt: Date?
    public let lastMessage: Last?
    public let unreadCount: Int
    public let blockedByMe: Bool?
    public let canSend: Bool?

    public struct Last: Decodable, Sendable, Equatable {
        public let preview: String
    }
}

// MARK: Stats (doc 22). A count about people is hidden below 5 people: `suppressed` with a null count.

public struct PrivateCount: Decodable, Sendable, Equatable {
    public let count: Int?
    public let suppressed: Bool

    public init(count: Int?, suppressed: Bool) {
        self.count = count
        self.suppressed = suppressed
    }
}

public struct StatsPeriod: Decodable, Sendable, Equatable {
    public let from: String
    public let to: String
}

public struct FunnelNumbers: Decodable, Sendable, Equatable {
    public let impressions: Int
    public let pageViews: Int
    public let contactTaps: Int
    public let applyStarts: Int
    public let applications: Int
}

public struct FunnelStats: Decodable, Sendable, Equatable {
    public let period: StatsPeriod
    public let total: FunnelNumbers
    public let previousTotal: FunnelNumbers
    public let courses: [Course]?
    public let series: [Point]?

    public struct Course: Decodable, Sendable, Equatable {
        public let courseId: UUID
        public let name: String
        public let current: FunnelNumbers
    }

    /// One week (its Monday) or one month (its first day).
    public struct Point: Decodable, Sendable, Equatable {
        public let bucketStart: LocalDate
        public let numbers: FunnelNumbers
    }
}

public struct ApplicationStats: Decodable, Sendable, Equatable {
    public let period: StatsPeriod
    public let total: Summary

    public struct Summary: Decodable, Sendable, Equatable {
        public let applications: Int
        public let byStatus: [String: Int]
        public let acceptedEver: Int
        public let rejected: Int
        /// 0 to 1; null while nothing was decided.
        public let acceptanceRate: Double?
    }
}

public struct StatsBucket: Decodable, Sendable, Equatable {
    public let from: Int
    public let to: Int?
    public let count: Int?
    public let suppressed: Bool
}

public struct WhoApplies: Decodable, Sendable, Equatable {
    public let period: StatsPeriod
    /// Null when no course in the answer has ages, grades (Eğitim) or genders (Spor).
    public let ageDistribution: Distribution?
    public let gradeDistribution: Distribution?
    public let genderSplit: Gender?
    public let supportNeeds: SupportNeeds

    public struct Distribution: Decodable, Sendable, Equatable {
        public let total: PrivateCount
        public let buckets: [StatsBucket]
    }

    public struct Gender: Decodable, Sendable, Equatable {
        public let total: PrivateCount
        public let male: PrivateCount
        public let female: PrivateCount
    }

    public struct SupportNeeds: Decodable, Sendable, Equatable {
        public let applicants: PrivateCount
        public let withSupportNeeds: PrivateCount
    }
}

public struct DemandStats: Decodable, Sendable, Equatable {
    public let period: StatsPeriod
    public let districts: [District]?
    public let topBranches: [Branch]
    public let peakDays: [Day]
    public let accessibility: Accessibility?

    public struct District: Decodable, Sendable, Equatable {
        public let name: String
    }

    public struct Accessibility: Decodable, Sendable, Equatable {
        public let searchesWithDisabilityFilter: PrivateCount
        public let sharePercent: Double?
    }

    public struct Branch: Decodable, Sendable, Equatable {
        public let name: String
        public let searches: PrivateCount
    }

    public struct Day: Decodable, Sendable, Equatable {
        /// 1 = Monday … 7 = Sunday.
        public let dayOfWeek: Int
        public let searches: PrivateCount
    }
}

/// The orders of the kurum's lists (docs 16, 19, 21).
public enum CourseSort: String, Sendable, CaseIterable {
    case newest = "NEWEST", oldest = "OLDEST", nameAsc = "NAME_ASC", nameDesc = "NAME_DESC"
}

public enum ApplicationSort: String, Sendable, CaseIterable {
    case newest = "NEWEST", oldest = "OLDEST", nameAsc = "NAME_ASC", nameDesc = "NAME_DESC", status = "STATUS"
}

public enum ConversationSort: String, Sendable, CaseIterable {
    case newest = "NEWEST", oldest = "OLDEST", nameAsc = "NAME_ASC", nameDesc = "NAME_DESC"
}

public enum ProviderPagesAPI {
    private static func base(_ id: UUID, _ rest: String...) -> [String] { ["providers", id.pathSegment] + rest }

    public static func provider(_ id: UUID) -> Endpoint<ProviderDetail> { Endpoint(.get, base(id)) }
    public static func serviceAreas(_ id: UUID) -> Endpoint<[ServiceArea]> { Endpoint(.get, base(id, "service-areas")) }
    public static func locations(_ id: UUID) -> Endpoint<[LocationDetail]> { Endpoint(.get, base(id, "locations")) }
    /// Owner only: 403 `OWNER_ONLY` for staff.
    public static func members(_ id: UUID) -> Endpoint<[MemberInfo]> { Endpoint(.get, base(id, "members")) }
    public static func invitations(_ id: UUID) -> Endpoint<[InvitationInfo]> { Endpoint(.get, base(id, "invitations")) }
    public static func membership(_ id: UUID) -> Endpoint<MembershipDetail> { Endpoint(.get, base(id, "membership")) }
    public static func courseCounts(_ id: UUID) -> Endpoint<CourseCounts> { Endpoint(.get, base(id, "courses", "counts")) }

    public static func courses(_ id: UUID, status: CourseStatus?, q: String = "", sort: CourseSort = .newest, page: Int, size: Int = 20)
        -> Endpoint<PagedResponse<CourseRow>> {
        Endpoint(.get, base(id, "courses"), query: list(["status": status?.rawValue, "q": q], sort.rawValue, page, size))
    }

    /// `courseId` nil: of all courses.
    public static func applications(_ id: UUID, courseId: UUID? = nil, status: ApplicationStatus?, unseenOnly: Bool, q: String = "",
                                    sort: ApplicationSort = .newest, page: Int, size: Int = 20) -> Endpoint<PagedResponse<ApplicationRow>> {
        Endpoint(.get, base(id, "applications"),
                 query: list(["courseId": courseId?.pathSegment, "status": status?.rawValue, "unseen": unseenOnly ? "true" : nil, "q": q], sort.rawValue, page, size))
    }

    public static func conversations(_ id: UUID, sort: ConversationSort = .newest, page: Int, size: Int = 20) -> Endpoint<PagedResponse<ConversationRow>> {
        Endpoint(.get, base(id, "conversations"), query: list([:], sort.rawValue, page, size))
    }

    /// Empty filters are left out.
    private static func list(_ filters: KeyValuePairs<String, String?>, _ sort: String, _ page: Int, _ size: Int) -> [QueryItem] {
        filters.compactMap { name, value in value.flatMap { $0.isEmpty ? nil : QueryItem(name, $0) } }
            + [QueryItem("sort", sort), QueryItem("page", String(page)), QueryItem("size", String(size))]
    }

    /// `from` and `to` are dates (`yyyy-MM-dd`). Funnel and demand need a plan feature: 403 `PLAN_FEATURE_NOT_INCLUDED`.
    public static func funnel(_ id: UUID, from: String, to: String, courseId: UUID? = nil, byMonth: Bool = false) -> Endpoint<FunnelStats> {
        Endpoint(.get, base(id, "stats", "funnel"), query: period(from, to, courseId) + [QueryItem("granularity", byMonth ? "MONTH" : "WEEK")])
    }

    public static func applicationStats(_ id: UUID, from: String, to: String, courseId: UUID? = nil) -> Endpoint<ApplicationStats> {
        Endpoint(.get, base(id, "stats", "applications"), query: period(from, to, courseId))
    }

    public static func whoApplies(_ id: UUID, from: String, to: String, courseId: UUID? = nil) -> Endpoint<WhoApplies> {
        Endpoint(.get, base(id, "stats", "who-applies"), query: period(from, to, courseId))
    }

    /// About the kurum's districts, so it has no course.
    public static func demand(_ id: UUID, from: String, to: String) -> Endpoint<DemandStats> {
        Endpoint(.get, base(id, "stats", "demand"), query: period(from, to, nil))
    }

    private static func period(_ from: String, _ to: String, _ courseId: UUID?) -> [QueryItem] {
        [QueryItem("from", from), QueryItem("to", to)] + (courseId.map { [QueryItem("courseId", $0.pathSegment)] } ?? [])
    }
}
