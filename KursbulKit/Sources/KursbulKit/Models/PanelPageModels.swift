import Foundation
import Observation

public enum ResourceState<Value: Sendable>: Sendable {
    case loading
    case loaded(Value)
    /// 403: the role or the plan does not allow it (for example `OWNER_ONLY`, `PLAN_FEATURE_NOT_INCLUDED`).
    case forbidden(ErrorCode)
    case failed
}

/// One read-only answer for a page: loads once, again on refresh.
@MainActor
@Observable
public final class ResourceModel<Value: Sendable> {
    public private(set) var state: ResourceState<Value> = .loading

    @ObservationIgnored private let fetch: @Sendable () async throws -> Value

    public init(fetch: @escaping @Sendable () async throws -> Value) {
        self.fetch = fetch
    }

    @ObservationIgnored private var started = false

    /// For a view's `.task`: SwiftUI can run it once per row, so only the first call loads.
    public func loadIfNeeded() async {
        guard !started else { return }
        started = true
        await load()
    }

    public func load() async {
        do {
            state = .loaded(try await fetch())
        } catch let error as APIError where error.status == 403 {
            state = .forbidden(error.code ?? .forbidden)
        } catch is CancellationError {
            started = false
        } catch {
            state = .failed
        }
    }
}

/// A paged list, 0-based: the first page replaces the items, more pages append.
@MainActor
@Observable
public final class PagedListModel<Item: Decodable & Sendable & Identifiable> {
    public private(set) var items: [Item] = []
    public private(set) var totalElements = 0
    public private(set) var isLoading = false
    public private(set) var failed = false
    public private(set) var forbidden: ErrorCode?
    private var nextPage = 0
    private var totalPages = 1

    @ObservationIgnored private let fetch: @Sendable (Int) async throws -> PagedResponse<Item>

    public init(fetch: @escaping @Sendable (Int) async throws -> PagedResponse<Item>) {
        self.fetch = fetch
    }

    public var hasMore: Bool { nextPage < totalPages }

    /// The API answered, and there is nothing.
    public var isKnownEmpty: Bool { nextPage > 0 && items.isEmpty && !failed && forbidden == nil }

    @ObservationIgnored private var started = false

    /// For a view's `.task`: SwiftUI can run it once per row, so only the first call loads.
    public func loadIfNeeded() async {
        guard !started else { return }
        started = true
        await reload()
    }

    public func reload() async {
        nextPage = 0
        totalPages = 1
        items = []
        await loadMore()
    }

    public func loadMore() async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        failed = false
        defer { isLoading = false }
        do {
            let page = try await fetch(nextPage)
            items += page.items
            totalElements = page.totalElements
            totalPages = page.totalPages
            nextPage += 1
        } catch let error as APIError where error.status == 403 {
            forbidden = error.code ?? .forbidden
        } catch is CancellationError {
            started = false
        } catch {
            failed = true
        }
    }
}
