import Foundation
import KursbulKit

/// A row of Kurslarım or Başvurularım.
protocol OwnListItem: Sendable {
    var courseType: CourseType? { get }
    var courseName: String? { get }
    var providerName: String? { get }
    var applicantFirstName: String? { get }
    var applicantLastName: String? { get }
    /// Only an application has one here.
    var ownStatus: ApplicationStatus? { get }
}

extension OwnListItem {
    var studentName: String { fullName(applicantFirstName, applicantLastName) }
}

extension MyCourseResponse: OwnListItem {
    var ownStatus: ApplicationStatus? { nil }
}

extension ApplicationSummaryResponse: OwnListItem {
    var ownStatus: ApplicationStatus? { status }
}

/// Search, filters and order of Kurslarım and Başvurularım. The API has no search or order for these lists; an account has few rows,
/// so the pages read all of them and do this themselves.
struct OwnListQuery: Equatable {
    static let sorts: [SearchSort] = [.newest, .oldest, .nameAsc, .nameDesc]

    var text = ""
    var type: CourseType?
    var student: String?
    var provider: String?
    var status: ApplicationStatus?
    var sort: SearchSort = .newest

    var hasFilters: Bool { type != nil || student != nil || provider != nil || status != nil }
    var isNarrowed: Bool { hasFilters || !text.trimmingCharacters(in: .whitespaces).isEmpty }

    mutating func clearFilters() {
        type = nil
        student = nil
        provider = nil
        status = nil
    }

    /// `items` as the API sends them: newest first.
    func apply<Item: OwnListItem>(to items: [Item]) -> [Item] {
        let words = Self.fold(text).split(whereSeparator: \.isWhitespace)
        let found = items.filter { item in
            let line = Self.fold([item.courseName, item.providerName, item.studentName].compactMap { $0 }.joined(separator: " "))
            return words.allSatisfy { line.contains($0) }
                && (type == nil || item.courseType == type)
                && (student == nil || item.studentName == student)
                && (provider == nil || item.providerName == provider)
                && (status == nil || item.ownStatus == status)
        }
        switch sort {
        case .oldest: return found.reversed()
        case .nameAsc: return found.sorted { Self.isBefore($0.courseName, $1.courseName) }
        case .nameDesc: return found.sorted { Self.isBefore($1.courseName, $0.courseName) }
        default: return found
        }
    }

    private static let turkish = Locale(identifier: "tr_TR")

    /// "yuzme" finds "Yüzme" and "isik" finds "Işık".
    private static func fold(_ text: String) -> String {
        text.lowercased(with: turkish).folding(options: .diacriticInsensitive, locale: turkish).replacingOccurrences(of: "ı", with: "i")
    }

    private static func isBefore(_ a: String?, _ b: String?) -> Bool {
        (a ?? "").compare(b ?? "", options: [.caseInsensitive, .numeric], locale: turkish) == .orderedAscending
    }
}

/// What the filter menu offers: only what is in the list.
struct OwnListChoices: Equatable {
    let types: [CourseType]
    let students: [String]
    let providers: [String]
    let statuses: [ApplicationStatus]

    init(_ items: [some OwnListItem]) {
        let types = Set(items.compactMap(\.courseType)), statuses = Set(items.compactMap(\.ownStatus))
        self.types = knownCases(CourseType.self).filter(types.contains)
        self.statuses = knownCases(ApplicationStatus.self).filter(statuses.contains)
        students = Self.names(items.map(\.studentName))
        providers = Self.names(items.compactMap(\.providerName))
    }

    private static func names(_ all: [String]) -> [String] {
        Set(all).subtracting([""]).sorted { $0.localizedCompare($1) == .orderedAscending }
    }
}

/// Every page of a list, for one that is searched in the app.
func everyPage<Item: Decodable & Sendable>(_ fetch: @Sendable (Int) async throws -> PagedResponse<Item>) async throws -> [Item] {
    var all: [Item] = []
    var page = 0
    while true {
        let answer = try await fetch(page)
        all += answer.items
        page += 1
        if page >= answer.totalPages || answer.items.isEmpty { return all }
    }
}
