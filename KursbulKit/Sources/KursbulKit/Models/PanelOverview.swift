import Foundation
import Observation

/// Where a line of the overview leads. The app maps each to a screen.
public enum PanelDestination: Sendable, Equatable {
    case applications(status: String?)
    case messages
    case course(UUID)
    case courses
    case locations
    case membership
}

/// A fact in words plus one link (web `docs/tabs/panel-overview.md`). The app owns the text of each kind.
public enum OverviewFact: Sendable, Equatable {
    case newApplications(Int)
    case tryouts(Int)
    /// `more` when the Kurum has more threads than the page read.
    case unreadThreads(Int, more: Bool)
    case draftCourse(String)
    case draftCourses(Int)
    case notAccepting(String)
    case notAcceptingMany(Int)
    case noPin(String)
    case noPins(Int)
    case freePeriodEnds(Date)
    case membershipEnds(Date)
    case membershipGrace
    case noMembership
}

public enum OverviewAction: Sendable, Equatable {
    case toApplications, toMessages, finish, open, toCourses, fix, toLocations, toMembership
}

public struct OverviewLine: Sendable, Equatable, Identifiable {
    public let id: String
    public let fact: OverviewFact
    public let action: OverviewAction
    public let destination: PanelDestination
}

/// Pure functions over what the API returned (port of `kursbul-vue-ui/src/panel/overview.ts`).
public enum OverviewLines {
    /// Up to this many courses or locations get a line each; more are counted in one line.
    public static let maxSingleLines = 3
    /// The free period and a running plan are mentioned this long before they end.
    public static let membershipNoticeDays = 30

    public static func applications(unseen: Int) -> [OverviewLine] {
        unseen > 0 ? [OverviewLine(id: "new", fact: .newApplications(unseen), action: .toApplications, destination: .applications(status: nil))] : []
    }

    public static func tryouts(waiting: Int) -> [OverviewLine] {
        waiting > 0 ? [OverviewLine(id: "tryouts", fact: .tryouts(waiting), action: .toApplications,
                                    destination: .applications(status: "TRYOUT_PENDING"))] : []
    }

    public static func messages(_ threads: [ProviderConversationSummary], totalElements: Int) -> [OverviewLine] {
        let count = threads.filter { $0.unreadCount > 0 }.count
        guard count > 0 else { return [] }
        return [OverviewLine(id: "unread", fact: .unreadThreads(count, more: totalElements > threads.count),
                             action: .toMessages, destination: .messages)]
    }

    /// Drafts, then published courses that do not accept applications.
    public static func courses(_ courses: [CourseSummary]) -> [OverviewLine] {
        let drafts = courses.filter { $0.status == .draft }
        let closed = courses.filter { $0.status == .published && !$0.acceptingApplications }
        var lines: [OverviewLine] = []
        if !drafts.isEmpty, drafts.count <= maxSingleLines {
            lines += drafts.map { OverviewLine(id: "draft-\($0.id)", fact: .draftCourse($0.name), action: .finish, destination: .course($0.id)) }
        } else if drafts.count > maxSingleLines {
            lines.append(OverviewLine(id: "drafts", fact: .draftCourses(drafts.count), action: .toCourses, destination: .courses))
        }
        if !closed.isEmpty, closed.count <= maxSingleLines {
            lines += closed.map { OverviewLine(id: "closed-\($0.id)", fact: .notAccepting($0.name), action: .open, destination: .course($0.id)) }
        } else if closed.count > maxSingleLines {
            lines.append(OverviewLine(id: "closed", fact: .notAcceptingMany(closed.count), action: .toCourses, destination: .courses))
        }
        return lines
    }

    /// Locations without a pin on the map.
    public static func locations(_ locations: [ProviderLocation]) -> [OverviewLine] {
        let missing = locations.filter { !$0.hasCoordinates }
        guard !missing.isEmpty else { return [] }
        if missing.count <= maxSingleLines {
            return missing.map { OverviewLine(id: "pin-\($0.id)", fact: .noPin(name(of: $0)), action: .fix, destination: .locations) }
        }
        return [OverviewLine(id: "pins", fact: .noPins(missing.count), action: .toLocations, destination: .locations)]
    }

    /// Only while plans are enforced and only when something needs an answer.
    public static func membership(_ membership: Membership, now: Date) -> [OverviewLine] {
        guard membership.enforce else { return [] }
        func soon(_ date: Date?) -> Bool {
            guard let date else { return false }
            return date.timeIntervalSince(now) <= Double(membershipNoticeDays) * 86_400
        }
        func line(_ fact: OverviewFact) -> [OverviewLine] {
            [OverviewLine(id: "membership", fact: fact, action: .toMembership, destination: .membership)]
        }
        switch membership.state {
        case .freePeriod:
            if let ends = membership.freePeriodEndsAt, soon(ends) { return line(.freePeriodEnds(ends)) }
        case .active:
            if let ends = membership.expiresAt, membership.autoRenew != true, soon(ends) { return line(.membershipEnds(ends)) }
        case .grace: return line(.membershipGrace)
        case .none: return line(.noMembership)
        case .unknown: break
        }
        return []
    }

    private static func name(of location: ProviderLocation) -> String {
        [location.label, location.addressLine].compactMap { $0 }.first { !$0.isEmpty } ?? location.districtName
    }
}

public enum PanelGroup: String, Sendable, CaseIterable {
    case waiting, courses, provider
}

public enum PanelSource: String, Sendable, CaseIterable {
    case applications, tryouts, messages, courses, locations, membership

    var group: PanelGroup {
        switch self {
        case .applications, .tryouts, .messages: .waiting
        case .courses: .courses
        case .locations, .membership: .provider
        }
    }
}

public enum LoadState: Sendable, Equatable {
    case loading
    case ready([OverviewLine])
    case failed
}

public enum PanelProviderState: Sendable, Equatable {
    case loading
    case ready(ProviderSummary)
    /// 404 `NO_PROVIDER`: the manager has not created a Kurum yet.
    case noProvider
    case failed
}

/// Kurum paneli landing page: finds the manager's provider, then loads six sources, each on its own.
@MainActor
@Observable
public final class PanelOverviewModel {
    public private(set) var provider: PanelProviderState = .loading
    public private(set) var sources: [PanelSource: LoadState] = [:]

    @ObservationIgnored private let accountId: UUID
    @ObservationIgnored private let send: @Sendable (ProviderAPIRequest) async throws -> ProviderAPIResponse
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var generation = 0

    public init(accountId: UUID, api: APIClient, now: @escaping @Sendable () -> Date = { Date() }) {
        self.accountId = accountId
        self.now = now
        self.send = { request in try await ProviderAPIRequest.run(request, on: api) }
    }

    public func load() async {
        generation += 1
        let mine = generation
        // Coming back to the page keeps what is on screen until the new answers arrive, so the list doesn't jump to the top.
        if case .ready = provider {} else {
            provider = .loading
            sources = [:]
        }
        let summary: ProviderSummary
        do {
            summary = try await send(.provider(accountId)).provider!
        } catch let error as APIError where error.code == .noProvider {
            if mine == generation { provider = .noProvider }
            return
        } catch {
            if mine == generation { provider = .failed }
            return
        }
        guard mine == generation else { return }
        provider = .ready(summary)
        for source in PanelSource.allCases where sources[source] == nil { sources[source] = .loading }

        await withTaskGroup(of: (PanelSource, LoadState).self) { group in
            for source in PanelSource.allCases {
                group.addTask { [send, now] in
                    do {
                        return (source, .ready(try await Self.lines(for: source, provider: summary.id, send: send, now: now())))
                    } catch {
                        return (source, .failed)
                    }
                }
            }
            for await (source, state) in group where mine == generation {
                sources[source] = state
            }
        }
    }

    public func lines(in group: PanelGroup) -> [OverviewLine] {
        PanelSource.allCases.filter { $0.group == group }.flatMap { source -> [OverviewLine] in
            if case .ready(let lines)? = sources[source] { return lines }
            return []
        }
    }

    public func isLoading(_ group: PanelGroup) -> Bool {
        PanelSource.allCases.contains { $0.group == group && sources[$0] == .loading }
    }

    public func hasFailed(_ group: PanelGroup) -> Bool {
        PanelSource.allCases.contains { $0.group == group && sources[$0] == .failed }
    }

    /// Everything loaded and nothing to say.
    public var isEmpty: Bool {
        guard case .ready = provider, sources.count == PanelSource.allCases.count else { return false }
        return PanelSource.allCases.allSatisfy { if case .ready(let lines)? = sources[$0] { lines.isEmpty } else { false } }
    }

    private static func lines(for source: PanelSource, provider id: UUID,
                              send: @Sendable (ProviderAPIRequest) async throws -> ProviderAPIResponse,
                              now: Date) async throws -> [OverviewLine] {
        switch source {
        case .applications:
            return OverviewLines.applications(unseen: try await send(.applications(id, unseen: true, status: nil)).count!)
        case .tryouts:
            return OverviewLines.tryouts(waiting: try await send(.applications(id, unseen: nil, status: "TRYOUT_PENDING")).count!)
        case .messages:
            let page = try await send(.conversations(id)).threads!
            return OverviewLines.messages(page.items, totalElements: page.totalElements)
        case .courses:
            return OverviewLines.courses(try await send(.courses(id)).courses!)
        case .locations:
            return OverviewLines.locations(try await send(.locations(id)).locations!)
        case .membership:
            return OverviewLines.membership(try await send(.membership(id)).membership!, now: now)
        }
    }
}

/// A closed set of calls so the model can hold one `Sendable` closure without generics.
public enum ProviderAPIRequest: Sendable {
    case provider(UUID)
    case applications(UUID, unseen: Bool?, status: String?)
    case conversations(UUID)
    case courses(UUID)
    case locations(UUID)
    case membership(UUID)

    static func run(_ request: ProviderAPIRequest, on api: APIClient) async throws -> ProviderAPIResponse {
        switch request {
        case .provider(let id): return .init(provider: try await api.send(ProviderAPI.forAccount(id)))
        case .applications(let id, let unseen, let status):
            return .init(count: try await api.send(ProviderAPI.applications(id, unseen: unseen, status: status)).totalElements)
        case .conversations(let id):
            let page = try await api.send(ProviderAPI.conversations(id))
            return .init(threads: ThreadPage(items: page.items, totalElements: page.totalElements))
        case .courses(let id): return .init(courses: try await api.send(ProviderAPI.courses(id)).items)
        case .locations(let id): return .init(locations: try await api.send(ProviderAPI.locations(id)))
        case .membership(let id): return .init(membership: try await api.send(ProviderAPI.membership(id)))
        }
    }
}

public struct ThreadPage: Sendable {
    public let items: [ProviderConversationSummary]
    public let totalElements: Int
}

public struct ProviderAPIResponse: Sendable {
    var provider: ProviderSummary?
    var count: Int?
    var threads: ThreadPage?
    var courses: [CourseSummary]?
    var locations: [ProviderLocation]?
    var membership: Membership?
}
