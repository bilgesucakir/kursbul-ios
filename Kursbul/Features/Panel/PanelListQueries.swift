import Foundation
import KursbulKit

// What the person chose above each kurum list. A list starts again when its query changes (`.id(query)`).

struct CoursesQuery: Hashable {
    var text = ""
    var status: CourseStatus?
    var sort = CourseSort.newest

    var isFiltered: Bool { status != nil }
    var isNarrowed: Bool { isFiltered || !text.isEmpty }
}

struct ApplicationsQuery: Hashable {
    enum Status: Hashable {
        /// Nobody of the kurum has opened it.
        case new
        case one(ApplicationStatus)
    }

    var text = ""
    var courseId: UUID?
    var sort = ApplicationSort.newest
    /// The new ones start with the oldest, so nobody waits longest.
    var status: Status? { didSet { if status != oldValue { sort = status == .new ? .oldest : .newest } } }

    var apiStatus: ApplicationStatus? { if case .one(let status) = status { status } else { nil } }
    var isFiltered: Bool { status != nil || courseId != nil }
    var isNarrowed: Bool { isFiltered || !text.isEmpty }

    static let statuses: [Status] = [.new] + ApplicationStatus.allCases.filter { $0 != .unknown && $0 != .courseDeleted }.map(Status.one)

    mutating func clear() {
        status = nil
        courseId = nil
    }
}

struct StudentsQuery: Hashable {
    var text = ""
    var status: StudentStatus?
    var courseId: UUID?
    var source: StudentSource?
    var sort = StudentListSort.nameAsc

    static let sorts: [StudentListSort] = [.nameAsc, .nameDesc, .ageAsc, .ageDesc, .courseAsc, .courseDesc]
    /// In one course its name says nothing.
    static let sortsInCourse: [StudentListSort] = [.nameAsc, .nameDesc, .ageAsc, .ageDesc]

    var isFiltered: Bool { status != nil || courseId != nil || source != nil }
    var isNarrowed: Bool { isFiltered || !text.isEmpty }

    mutating func clear() {
        status = nil
        courseId = nil
        source = nil
    }
}

struct DuesQuery: Hashable {
    enum List: Hashable { case unpaid, payments }

    /// The student and the course stay when the list changes; the dates belong to the payments.
    var list = List.unpaid { didSet { if list == .unpaid { paidOn = nil } } }
    var text = ""
    var courseId: UUID?
    var paidOn: DayRange?
    var unpaidSort = DuesStatusSort.paidUntilAsc
    var paymentSort = DuesRecordSort.paidOnDesc

    static let unpaidSorts: [DuesStatusSort] = [.paidUntilAsc, .paidUntilDesc, .nameAsc, .nameDesc, .courseAsc, .courseDesc, .amountAsc, .amountDesc]
    static let paymentSorts: [DuesRecordSort] = [.paidOnDesc, .paidOnAsc, .nameAsc, .nameDesc, .amountAsc, .amountDesc]

    var isFiltered: Bool { courseId != nil || paidOn != nil }
    var isNarrowed: Bool { isFiltered || !text.isEmpty }

    mutating func clear() {
        courseId = nil
        paidOn = nil
    }
}

struct EquipmentQuery: Hashable {
    enum List: Hashable { case items, loans }
    enum LoanStatus: String, CaseIterable { case open = "OPEN", late = "LATE", closed = "CLOSED", all = "ALL" }

    /// Each list has its own search.
    var list = List.items { didSet { if list != oldValue { text = "" } } }
    var text = ""
    var itemSort = EquipmentListSort.nameAsc
    var itemId: UUID?
    var loanStatus = LoanStatus.open
    var loanSort = EquipmentLoanSort.givenDesc

    static let itemSorts: [EquipmentListSort] = [.nameAsc, .nameDesc, .totalDesc, .totalAsc]
    static let loanSorts: [EquipmentLoanSort] = EquipmentLoanSort.allCases.filter { $0 != .unknown }

    var apiLoanStatus: LoanStatusFilter {
        switch loanStatus {
        case .open, .late: .open
        case .closed: .closed
        case .all: .all
        }
    }
    /// "Şu an öğrencide" is where the list starts, so it is no filter.
    var isFiltered: Bool { list == .loans && (itemId != nil || loanStatus != .open) }
    var isNarrowed: Bool { isFiltered || !text.isEmpty }

    mutating func clear() {
        itemId = nil
        loanStatus = .open
    }
}

/// The names on the Aidat page of one course, which the API sends whole.
struct NameQuery: Hashable {
    enum Order: String, CaseIterable { case nameAsc = "NAME_ASC", nameDesc = "NAME_DESC" }

    var text = ""
    var onlyUnpaid = false
    var sort = Order.nameAsc

    func apply<Row>(to rows: [Row], name: (Row) -> String) -> [Row] {
        let turkish = Locale(identifier: "tr_TR")
        return rows.filter { text.isEmpty || name($0).range(of: text, options: [.caseInsensitive, .diacriticInsensitive], locale: turkish) != nil }
            .sorted { name($0).compare(name($1), locale: turkish) == (sort == .nameAsc ? .orderedAscending : .orderedDescending) }
    }
}
