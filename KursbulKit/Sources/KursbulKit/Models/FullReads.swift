import Foundation

/// The reads the edit forms need with every field. The hand-written wrappers of the same addresses decode only
/// what the list and detail pages show; these decode into the generated full models (`CourseResponse`, ...),
/// so a form can send everything back on `PUT` (doc 15 / 16: a full replace).
public enum FullReadEndpoints {
    private static func base(_ providerId: UUID, _ rest: String...) -> [String] {
        ["providers", providerId.pathSegment] + rest
    }

    public static func provider(_ providerId: UUID) -> Endpoint<ProviderResponse> {
        Endpoint(.get, base(providerId))
    }

    public static func course(_ providerId: UUID, _ courseId: UUID) -> Endpoint<CourseResponse> {
        Endpoint(.get, base(providerId, "courses", courseId.pathSegment))
    }

    public static func locations(_ providerId: UUID) -> Endpoint<[LocationResponse]> {
        Endpoint(.get, base(providerId, "locations"))
    }

    public static func members(_ providerId: UUID) -> Endpoint<[MemberResponse]> {
        Endpoint(.get, base(providerId, "members"))
    }

    public static func invitations(_ providerId: UUID) -> Endpoint<[InvitationResponse]> {
        Endpoint(.get, base(providerId, "invitations"))
    }

    public static func serviceAreas(_ providerId: UUID) -> Endpoint<[ServiceAreaResponse]> {
        Endpoint(.get, base(providerId, "service-areas"))
    }

    public static func courses(_ providerId: UUID, page: Int, size: Int = 50) -> Endpoint<PagedResponse<CourseRefResponse>> {
        Endpoint(.get, base(providerId, "courses"), query: [QueryItem("page", String(page)), QueryItem("size", String(size))])
    }
}
