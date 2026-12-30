import Foundation
import Observation

// The detail screens behind the Kurum paneli lists: a course, an application and a chat thread.
// Endpoints and rules follow the web client (`api/courses.ts`, `api/applications.ts`, `api/chat.ts`) and API docs 16, 19, 21.

// MARK: Course

public struct NamedRef: Decodable, Sendable, Equatable {
    public let id: Int
    public let nameTr: String
    public let nameEn: String
}

public struct ScheduleSlot: Decodable, Sendable, Equatable, Identifiable {
    /// 1 (Monday) to 7.
    public let dayOfWeek: Int
    public let startTime: String
    public let endTime: String
    public var id: String { "\(dayOfWeek)-\(startTime)-\(endTime)" }
}

/// `GET /providers/{p}/courses/{c}` (the fields the app shows).
public struct CourseDetail: Decodable, Sendable, Equatable {
    public let id: UUID
    public let version: Int
    public let status: CourseStatus
    public let type: String
    public let lessonFormat: String
    public let name: String
    public let description: String?
    public let branch: NamedRef?
    public let customBranchName: String?
    public let subBranches: [NamedRef]?
    public let para: Bool?
    public let locationMode: String?
    public let locationId: UUID?
    public let gender: String?
    public let ageMin: Int?
    public let ageMax: Int?
    public let gradeMin: Int?
    public let gradeMax: Int?
    public let allGradeLevels: Bool?
    public let level: String?
    public let tryoutRequired: Bool
    public let freeTrial: Bool?
    public let disabilityApproach: String?
    public let disabilityTypes: [DisabilityType]?
    public let disabilityOtherText: String?
    public let adaptationsText: String?
    public let companionAllowed: Bool?
    public let healthWarnings: String?
    public let healthReportRequired: Bool?
    public let periodType: String?
    public let startDate: String?
    public let endDate: String?
    public let scheduleSlots: [ScheduleSlot]?
    public let free: Bool
    public let priceAmount: Double?
    public let currency: String?
    public let billingPeriod: String?
    public let priceNotes: String?
    public let discountedPriceAmount: Double?
    public let hasActiveDiscount: Bool?
    public let discountEndsAt: String?
    public let equipmentNeeded: Bool?
    public let equipmentProvided: Bool?
    public let equipmentBuy: Bool?
    public let equipmentRent: Bool?
    public let equipmentDescription: String?
    public let equipmentCostNote: String?
    public let hasOtherFees: Bool?
    public let otherFees: [String]?
    public let capacity: Int?
    public let acceptingApplications: Bool
    public let instructorCount: Int?
    public let instructorNames: String?
    public let onAdminHold: Bool
    public let adminHoldNote: String?
    public let publishedAt: Date?
    public let updatedAt: Date?

    /// Archived courses cannot be changed (409 `COURSE_ARCHIVED`).
    public var isArchived: Bool { status == .archived }
}

private struct AcceptingBody: Encodable, Sendable {
    let accepting: Bool
    let version: Int
}

private struct VersionBody: Encodable, Sendable {
    let version: Int
}

// MARK: Application

public enum RejectionReason: String, UnknownCaseCodable, CaseIterable {
    case didNotAttendTryout = "DID_NOT_ATTEND_TRYOUT"
    case ageNotSuitable = "AGE_NOT_SUITABLE"
    case tryoutResult = "TRYOUT_RESULT"
    case courseFull = "COURSE_FULL"
    case other = "OTHER"
    case unknown = "UNKNOWN"

    /// What the Kurum may choose (never `unknown`).
    public static var choices: [RejectionReason] { allCases.filter { $0 != .unknown } }
}

public struct ApplicantBlock: Decodable, Sendable, Equatable {
    public let firstName: String
    public let lastName: String
    public let birthDate: String?
    public let age: Int?
    public let gender: String?
    public let phone: String?
    public let grade: Int?
}

public struct GuardianBlock: Decodable, Sendable, Equatable {
    public let firstName: String
    public let lastName: String
    public let phone: String
    public let relationship: String
}

public struct HealthBlock: Decodable, Sendable, Equatable {
    public let heightCm: Double?
    public let weightKg: Double?
    public let hasSupportNeeds: Bool
    public let supportNeedsText: String?
}

public struct TryoutInfo: Decodable, Sendable, Equatable {
    public let at: Date
    public let place: String
    public let notes: String?
}

/// `GET /providers/{p}/applications/{id}`: opening it marks it seen and decrypts the health answers. Personal data: never logged.
public struct ApplicationFull: Decodable, Sendable, Equatable {
    public let id: UUID
    public let version: Int
    public let status: ApplicationStatus
    public let courseId: UUID?
    public let courseName: String
    public let applicant: ApplicantBlock
    public let relationship: String
    public let guardian: GuardianBlock?
    public let notes: String?
    public let health: HealthBlock?
    public let tryout: TryoutInfo?
    public let rejectionReason: RejectionReason?
    public let rejectionNote: String?
    public let removalNote: String?
    public let submittedAt: Date?
    public let firstResponseAt: Date?
    public let acceptedAt: Date?
    public let finalStatusAt: Date?
    public let conversationId: UUID?
    /// Every status it went through.
    public let history: [ApplicationResponseStep]?

    /// Süreç, newest first. An old answer without `history` still has the dates of the application itself.
    public var steps: [ApplicationResponseStep] {
        if let history, !history.isEmpty { return history.sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) } }
        var own = [ApplicationResponseStep(status: .submitted, at: submittedAt)]
        if let acceptedAt { own.append(ApplicationResponseStep(status: .accepted, at: acceptedAt)) }
        if let finalStatusAt, status != .accepted { own.append(ApplicationResponseStep(status: status, at: finalStatusAt)) }
        return own.filter { $0.at != nil }.reversed()
    }
}

/// What the Kurum may do in a status (web `applications/status.ts`; the API checks again, 409 `INVALID_STATUS_TRANSITION`).
public struct ApplicationActions: Sendable, Equatable {
    public let review: Bool
    public let tryout: Bool
    public let accept: Bool
    public let reject: Bool
    public let remove: Bool
    public let message: Bool

    public init(status: ApplicationStatus, tryoutRequired: Bool) {
        let early = status == .submitted || status == .inReview
        review = status == .submitted
        tryout = early && tryoutRequired
        accept = (early && !tryoutRequired) || status == .tryoutPending
        reject = early || status == .tryoutPending
        remove = status == .accepted
        message = early || status == .tryoutPending || status == .accepted
    }

    public var hasAny: Bool { review || tryout || accept || reject || remove }
}

private struct TryoutBody: Encodable, Sendable {
    let version: Int
    let tryoutAt: Date
    let tryoutPlace: String
    let tryoutNotes: String?
}

private struct RejectBody: Encodable, Sendable {
    let version: Int
    let reason: RejectionReason?
    let note: String?
}

private struct RemoveBody: Encodable, Sendable {
    let version: Int
    let note: String?
}

// MARK: Chat

public struct ChatEvent: Decodable, Sendable, Equatable {
    public let applicationId: UUID?
    public let status: ApplicationStatus
    public let courseName: String?
    public let tryoutAt: Date?
    public let tryoutPlace: String?
}

public struct ChatMessage: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let side: String
    /// Written by the Kurum side (the viewer's own).
    public let own: Bool
    public let senderName: String?
    /// Null on a step line.
    public let body: String?
    public let kind: String?
    public let event: ChatEvent?
    public let createdAt: Date

    public var isEvent: Bool { kind == "APPLICATION_EVENT" && event != nil }
}

/// Oldest first inside a page.
public struct MessagePage: Decodable, Sendable, Equatable {
    public let items: [ChatMessage]
    public let hasMore: Bool
}

private struct SendBody: Encodable, Sendable {
    let body: String
}

// MARK: Endpoints

public enum PanelDetailsAPI {
    private static func course(_ p: UUID, _ c: UUID, _ rest: String...) -> [String] {
        ["providers", p.pathSegment, "courses", c.pathSegment] + rest
    }
    private static func application(_ p: UUID, _ a: UUID, _ rest: String...) -> [String] {
        ["providers", p.pathSegment, "applications", a.pathSegment] + rest
    }
    private static func conversation(_ p: UUID, _ id: UUID, _ rest: String...) -> [String] {
        ["providers", p.pathSegment, "conversations", id.pathSegment] + rest
    }

    // Courses (doc 16)
    public static func course(_ p: UUID, _ c: UUID) -> Endpoint<CourseDetail> { Endpoint(.get, course(p, c)) }
    public static func publish(_ p: UUID, _ c: UUID) -> Endpoint<CourseDetail> { Endpoint(.post, course(p, c, "publish")) }
    public static func unpublish(_ p: UUID, _ c: UUID) -> Endpoint<CourseDetail> { Endpoint(.post, course(p, c, "unpublish")) }
    public static func archive(_ p: UUID, _ c: UUID) -> Endpoint<CourseDetail> { Endpoint(.post, course(p, c, "archive")) }
    public static func duplicate(_ p: UUID, _ c: UUID) -> Endpoint<CourseDetail> { Endpoint(.post, course(p, c, "duplicate")) }
    public static func deleteCourse(_ p: UUID, _ c: UUID) -> Endpoint<EmptyResponse> { Endpoint(.delete, course(p, c)) }
    public static func setAccepting(_ p: UUID, _ c: UUID, accepting: Bool, version: Int) -> Endpoint<CourseDetail> {
        Endpoint(.put, course(p, c, "accepting-applications"), body: RequestBody(AcceptingBody(accepting: accepting, version: version)))
    }
    // Applications (doc 19)
    public static func application(_ p: UUID, _ a: UUID) -> Endpoint<ApplicationFull> { Endpoint(.get, application(p, a)) }
    public static func review(_ p: UUID, _ a: UUID, version: Int) -> Endpoint<ApplicationFull> {
        Endpoint(.post, application(p, a, "review"), body: RequestBody(VersionBody(version: version)))
    }
    public static func accept(_ p: UUID, _ a: UUID, version: Int) -> Endpoint<ApplicationFull> {
        Endpoint(.post, application(p, a, "accept"), body: RequestBody(VersionBody(version: version)))
    }
    public static func tryoutInvitation(_ p: UUID, _ a: UUID, version: Int, at: Date, place: String, notes: String?) -> Endpoint<ApplicationFull> {
        Endpoint(.post, application(p, a, "tryout-invitation"),
                 body: RequestBody(TryoutBody(version: version, tryoutAt: at, tryoutPlace: place, tryoutNotes: notes)))
    }
    public static func reject(_ p: UUID, _ a: UUID, version: Int, reason: RejectionReason?, note: String?) -> Endpoint<ApplicationFull> {
        Endpoint(.post, application(p, a, "reject"), body: RequestBody(RejectBody(version: version, reason: reason, note: note)))
    }
    public static func remove(_ p: UUID, _ a: UUID, version: Int, note: String?) -> Endpoint<ApplicationFull> {
        Endpoint(.post, application(p, a, "remove"), body: RequestBody(RemoveBody(version: version, note: note)))
    }

    // Chat (doc 21). Message bodies are personal data: never in an address, a log or storage.
    public static func conversation(_ p: UUID, _ id: UUID) -> Endpoint<ConversationRow> { Endpoint(.get, conversation(p, id)) }
    public static func messages(_ p: UUID, _ id: UUID, before: UUID? = nil, after: UUID? = nil, size: Int = 30) -> Endpoint<MessagePage> {
        var query: [QueryItem] = []
        if let before { query.append(QueryItem("before", before.pathSegment)) }
        if let after { query.append(QueryItem("after", after.pathSegment)) }
        query.append(QueryItem("size", String(size)))
        return Endpoint(.get, conversation(p, id, "messages"), query: query)
    }
    public static func send(_ p: UUID, _ id: UUID, body: String) -> Endpoint<ChatMessage> {
        Endpoint(.post, conversation(p, id, "messages"), body: RequestBody(SendBody(body: body)))
    }
    public static func markRead(_ p: UUID, _ id: UUID) -> Endpoint<ConversationRow> { Endpoint(.post, conversation(p, id, "read")) }
    public static func block(_ p: UUID, _ id: UUID) -> Endpoint<ConversationRow> { Endpoint(.post, conversation(p, id, "block")) }
    public static func unblock(_ p: UUID, _ id: UUID) -> Endpoint<ConversationRow> { Endpoint(.post, conversation(p, id, "unblock")) }
    public static func startFromApplication(_ p: UUID, _ a: UUID, body: String) -> Endpoint<ConversationRow> {
        Endpoint(.post, application(p, a, "conversation"), body: RequestBody(SendBody(body: body)))
    }
}

// MARK: Models

/// One action at a time; a failed action keeps the screen and says why. 409 `STALE_VERSION` reloads the newest state.
@MainActor
@Observable
public final class CourseDetailModel {
    public private(set) var state: ResourceState<CourseDetail> = .loading
    public private(set) var isBusy = false
    public private(set) var actionError: APIError?
    /// Set after `duplicate`: the new draft.
    public private(set) var duplicated: CourseDetail?
    public private(set) var isDeleted = false

    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let providerId: UUID
    @ObservationIgnored private let courseId: UUID
    @ObservationIgnored private var started = false

    public init(api: APIClient, providerId: UUID, courseId: UUID) {
        self.api = api
        self.providerId = providerId
        self.courseId = courseId
    }

    public var course: CourseDetail? {
        if case .loaded(let value) = state { value } else { nil }
    }

    public func loadIfNeeded() async {
        guard !started else { return }
        started = true
        await load()
    }

    public func load() async {
        do {
            state = .loaded(try await api.send(PanelDetailsAPI.course(providerId, courseId)))
        } catch let error as APIError where error.status == 403 {
            state = .forbidden(error.code ?? .forbidden)
        } catch is CancellationError {
            started = false
        } catch {
            state = .failed
        }
    }

    public func publish() async { await change { try await self.api.send(PanelDetailsAPI.publish(self.providerId, self.courseId)) } }
    public func unpublish() async { await change { try await self.api.send(PanelDetailsAPI.unpublish(self.providerId, self.courseId)) } }
    public func archive() async { await change { try await self.api.send(PanelDetailsAPI.archive(self.providerId, self.courseId)) } }

    public func setAccepting(_ accepting: Bool) async {
        guard let version = course?.version else { return }
        await change {
            try await self.api.send(PanelDetailsAPI.setAccepting(self.providerId, self.courseId, accepting: accepting, version: version))
        }
    }

    public func duplicate() async {
        guard !isBusy else { return }
        isBusy = true
        actionError = nil
        defer { isBusy = false }
        do {
            duplicated = try await api.send(PanelDetailsAPI.duplicate(providerId, courseId))
        } catch let error as APIError {
            actionError = error
        } catch {}
    }

    /// 409 `COURSE_HAS_APPLICATIONS` when any application exists: archive instead.
    public func delete() async {
        guard !isBusy else { return }
        isBusy = true
        actionError = nil
        defer { isBusy = false }
        do {
            _ = try await api.send(PanelDetailsAPI.deleteCourse(providerId, courseId))
            isDeleted = true
        } catch let error as APIError {
            actionError = error
        } catch {}
    }

    public func clearActionError() { actionError = nil }

    private func change(_ run: @escaping () async throws -> CourseDetail) async {
        guard !isBusy else { return }
        isBusy = true
        actionError = nil
        defer { isBusy = false }
        do {
            state = .loaded(try await run())
        } catch let error as APIError {
            actionError = error
            if error.code == .staleVersion { await load() }
        } catch {}
    }
}

/// An application as the Kurum sees it. Every action sends the `version` that was read; a colleague's change reloads the page.
@MainActor
@Observable
public final class ApplicationDetailModel {
    public private(set) var state: ResourceState<ApplicationFull> = .loading
    public private(set) var tryoutRequired = false
    public private(set) var isBusy = false
    public private(set) var actionError: APIError?
    /// The thread opened from this application, or the one the application already had.
    public private(set) var conversationId: UUID?

    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let providerId: UUID
    @ObservationIgnored private let applicationId: UUID
    @ObservationIgnored private var started = false

    public init(api: APIClient, providerId: UUID, applicationId: UUID) {
        self.api = api
        self.providerId = providerId
        self.applicationId = applicationId
    }

    public var application: ApplicationFull? {
        if case .loaded(let value) = state { value } else { nil }
    }

    public var actions: ApplicationActions? {
        application.map { ApplicationActions(status: $0.status, tryoutRequired: tryoutRequired) }
    }

    public func loadIfNeeded() async {
        guard !started else { return }
        started = true
        await load()
    }

    public func load() async {
        do {
            let detail = try await api.send(PanelDetailsAPI.application(providerId, applicationId))
            // A course that is gone has no tryouts to ask about; a failed course read is a failed page (the actions depend on it).
            if let courseId = detail.courseId {
                tryoutRequired = try await api.send(PanelDetailsAPI.course(providerId, courseId)).tryoutRequired
            } else {
                tryoutRequired = false
            }
            conversationId = detail.conversationId
            state = .loaded(detail)
        } catch let error as APIError where error.status == 403 {
            state = .forbidden(error.code ?? .forbidden)
        } catch is CancellationError {
            started = false
        } catch {
            state = .failed
        }
    }

    public func review() async {
        await act { try await self.api.send(PanelDetailsAPI.review(self.providerId, self.applicationId, version: $0)) }
    }

    public func accept() async {
        await act { try await self.api.send(PanelDetailsAPI.accept(self.providerId, self.applicationId, version: $0)) }
    }

    public func invite(at: Date, place: String, notes: String?) async {
        let notes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        await act {
            try await self.api.send(PanelDetailsAPI.tryoutInvitation(
                self.providerId, self.applicationId, version: $0, at: at,
                place: place.trimmingCharacters(in: .whitespacesAndNewlines), notes: notes?.isEmpty == false ? notes : nil))
        }
    }

    public func reject(reason: RejectionReason?, note: String?) async {
        let note = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        await act {
            try await self.api.send(PanelDetailsAPI.reject(
                self.providerId, self.applicationId, version: $0, reason: reason, note: note?.isEmpty == false ? note : nil))
        }
    }

    public func remove(note: String?) async {
        let note = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        await act {
            try await self.api.send(PanelDetailsAPI.remove(
                self.providerId, self.applicationId, version: $0, note: note?.isEmpty == false ? note : nil))
        }
    }

    /// A first message opens a thread from the application (only while it is active, doc 21).
    public func startConversation(message: String) async -> UUID? {
        guard !isBusy else { return nil }
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        isBusy = true
        actionError = nil
        defer { isBusy = false }
        do {
            let thread = try await api.send(PanelDetailsAPI.startFromApplication(providerId, applicationId, body: text))
            conversationId = thread.id
            return thread.id
        } catch let error as APIError {
            actionError = error
        } catch {}
        return nil
    }

    public func clearActionError() { actionError = nil }

    private func act(_ run: @escaping (Int) async throws -> ApplicationFull) async {
        guard let version = application?.version, !isBusy else { return }
        isBusy = true
        actionError = nil
        defer { isBusy = false }
        do {
            let detail = try await run(version)
            conversationId = detail.conversationId ?? conversationId
            state = .loaded(detail)
        } catch let error as APIError {
            actionError = error
            if error.code == .staleVersion { await load() }
        } catch {}
    }
}

/// One chat thread: the newest page, older pages on request, new messages by polling, send, read mark and block.
@MainActor
@Observable
public final class ThreadModel {
    public private(set) var thread: ConversationRow
    public private(set) var messages: [ChatMessage] = []
    public private(set) var hasOlder = false
    public private(set) var isLoading = true
    public private(set) var failed = false
    public private(set) var forbidden: ErrorCode?
    public private(set) var isBusy = false
    public private(set) var actionError: APIError?

    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let providerId: UUID
    @ObservationIgnored private var started = false

    public init(api: APIClient, providerId: UUID, thread: ConversationRow) {
        self.api = api
        self.providerId = providerId
        self.thread = thread
    }

    public var canSend: Bool { thread.canSend ?? true }
    public var isBlocked: Bool { thread.blockedByMe ?? false }

    public func loadIfNeeded() async {
        guard !started else { return }
        started = true
        await load()
    }

    public func load() async {
        isLoading = true
        failed = false
        defer { isLoading = false }
        do {
            let page = try await api.send(PanelDetailsAPI.messages(providerId, thread.id))
            messages = page.items
            hasOlder = page.hasMore
            // Opening the thread reads it for the whole Kurum; a failed read mark is not worth an error.
            if thread.unreadCount > 0, let read = try? await api.send(PanelDetailsAPI.markRead(providerId, thread.id)) {
                thread = read
            }
        } catch let error as APIError where error.status == 403 {
            forbidden = error.code ?? .forbidden
        } catch is CancellationError {
            started = false
        } catch {
            failed = true
        }
    }

    public func loadOlder() async {
        guard hasOlder, !isLoading, let first = messages.first?.id else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await api.send(PanelDetailsAPI.messages(providerId, thread.id, before: first))
            messages = page.items + messages
            hasOlder = page.hasMore
        } catch {
            failed = true
        }
    }

    /// Messages that arrived since the newest one we hold. Silent on failure.
    public func poll() async {
        guard !isLoading, let last = messages.last?.id else { return }
        if let page = try? await api.send(PanelDetailsAPI.messages(providerId, thread.id, after: last)) {
            let known = Set(messages.map(\.id))
            messages += page.items.filter { !known.contains($0.id) }
        }
    }

    /// Returns true when the message was sent.
    public func send(_ text: String) async -> Bool {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !isBusy, canSend else { return false }
        isBusy = true
        actionError = nil
        defer { isBusy = false }
        do {
            let sent = try await api.send(PanelDetailsAPI.send(providerId, thread.id, body: body))
            messages.append(sent)
            return true
        } catch let error as APIError {
            actionError = error
        } catch {}
        return false
    }

    public func block() async { await switchBlock(PanelDetailsAPI.block(providerId, thread.id)) }
    public func unblock() async { await switchBlock(PanelDetailsAPI.unblock(providerId, thread.id)) }

    public func clearActionError() { actionError = nil }

    private func switchBlock(_ endpoint: Endpoint<ConversationRow>) async {
        guard !isBusy else { return }
        isBusy = true
        actionError = nil
        defer { isBusy = false }
        do {
            thread = try await api.send(endpoint)
        } catch let error as APIError {
            actionError = error
        } catch {}
    }
}
