import Foundation
import KursbulKit

enum CourseLimits {
    static let subBranches = 10, slots = 21, otherFees = 20
    static let ages = 0...120, instructors = 1...200, capacity = 1...100_000
    /// 1 to 12 are school grades, 13 is university (API doc 16).
    static let grades = Array(1...13)
    static let highestPrice: Decimal = 1_000_000
}

/// The fields of the course form, in the order of the page.
enum CourseField: Hashable {
    case type, lessonFormat, name, description, branch, customBranch, subBranches
    case place, location
    case age, grades, instructorCount, instructorNames
    case period, dates, slots, slot(Int), capacity
    case free, price, billing, priceNotes, discount
    case equipment, equipmentDescription, equipmentCost, otherFees
    case approach, disabilityTypes, disabilityOther, adaptations, healthWarnings

    fileprivate static let order: [CourseField] = [
        .type, .lessonFormat, .name, .description, .branch, .customBranch, .subBranches, .place, .location, .age, .grades, .capacity,
        .period, .dates, .slots, .free, .price, .billing, .priceNotes, .discount, .otherFees, .equipment, .equipmentDescription, .equipmentCost,
        .approach, .disabilityTypes, .disabilityOther, .adaptations, .healthWarnings, .instructorCount, .instructorNames,
    ]

    fileprivate var place: Int {
        if case .slot = self { return Self.order.firstIndex(of: .slots) ?? 0 }
        return Self.order.firstIndex(of: self) ?? .max
    }

    /// The field an error code of the API belongs to (doc 16); nil: it goes to the alert.
    init?(code: String?) {
        switch code {
        case "INVALID_BRANCH", "UNKNOWN_BRANCH", "TYPE_BRANCH_MISMATCH": self = .branch
        case "SUB_BRANCH_MISMATCH": self = .subBranches
        case "LOCATION_REQUIRED", "UNKNOWN_LOCATION", "LOCATION_MODE_MISMATCH": self = .location
        case "LOCATION_MODE_NOT_ALLOWED": self = .place
        case "GRADES_EDUCATION_ONLY", "GRADES_REQUIRED", "GRADES_INCONSISTENT", "INVALID_GRADE_RANGE": self = .grades
        case "AGE_REQUIRED", "AGE_NOT_FOR_EDUCATION", "INVALID_AGE_RANGE": self = .age
        case "DISABILITY_TYPES_REQUIRED", "DISABILITY_INFO_INCONSISTENT": self = .disabilityTypes
        case "DISABILITY_OTHER_TEXT_REQUIRED": self = .disabilityOther
        case "PERIOD_DATES_REQUIRED", "PERIOD_DATES_NOT_ALLOWED", "INVALID_DATE_RANGE": self = .dates
        case "INVALID_SCHEDULE", "SCHEDULE_OVERLAP": self = .slots
        case "PRICE_REQUIRED", "PRICE_INCONSISTENT", "UNSUPPORTED_CURRENCY": self = .price
        case "BILLING_PERIOD_REQUIRED": self = .billing
        case "EQUIPMENT_INCONSISTENT", "EQUIPMENT_METHOD_REQUIRED": self = .equipment
        case "EQUIPMENT_DESCRIPTION_REQUIRED": self = .equipmentDescription
        case "OTHER_FEES_REQUIRED", "OTHER_FEES_INCONSISTENT": self = .otherFees
        case "INVALID_DISCOUNT", "DISCOUNT_INCONSISTENT", "DISCOUNT_ON_FREE_COURSE": self = .discount
        default: return nil
        }
    }
}

/// A course being filled in: the request, and the questions nobody has answered yet. A new course starts with every question open,
/// so a wrong answer is never there by itself (owner, 2026-12-28).
struct CourseDraft: Equatable {
    enum Question: Hashable, CaseIterable { case type, lessonFormat, branch, place, period, free, equipment, otherFees, approach }

    var request: CourseRequest
    private(set) var open: Set<Question>

    static let new = CourseDraft(request: .blank, open: Set(Question.allCases))

    init(request: CourseRequest, open: Set<Question> = []) {
        self.request = request
        self.open = open
    }

    func isOpen(_ question: Question) -> Bool { open.contains(question) }

    func answer<Value>(_ question: Question, _ path: KeyPath<CourseRequest, Value>) -> Value? {
        open.contains(question) ? nil : request[keyPath: path]
    }

    mutating func set<Value>(_ question: Question, _ path: WritableKeyPath<CourseRequest, Value>, _ value: Value?) {
        guard let value else { return }
        request[keyPath: path] = value
        open.remove(question)
    }

    /// Another type has other branches.
    mutating func choose(type: CourseType) {
        guard answer(.type, \.type) != type else { return }
        set(.type, \.type, type)
        request.branchId = nil
        request.customBranchName = nil
        request.subBranchIds = nil
        open.insert(.branch)
    }

    enum Branch: Hashable { case none, other, listed(Int) }

    var branch: Branch {
        get { open.contains(.branch) ? .none : request.branchId.map(Branch.listed) ?? .other }
        set {
            guard newValue != branch else { return }
            request.subBranchIds = nil
            switch newValue {
            case .none: request.branchId = nil; open.insert(.branch)
            case .other: request.branchId = nil; open.remove(.branch)
            case .listed(let id): request.branchId = id; request.customBranchName = nil; open.remove(.branch)
            }
        }
    }
}

enum CourseFormRules {
    typealias Problems = [CourseField: LocalizedStringResource]

    /// A club, school or municipality has a venue or teaches online; an individual may use all five (doc 16).
    static func places(for providerType: String?) -> [LocationMode] {
        providerType == "INDIVIDUAL" || providerType == nil ? [.venue, .clientHome, .outdoors, .online, .toBeAgreed] : [.venue, .online]
    }

    /// Everything the API would refuse that can be seen in the form (web `courseForm.ts`, Android `CourseForm.kt`).
    static func problems(_ draft: CourseDraft) -> Problems {
        let f = draft.request
        var e: Problems = [:]
        func isEmpty(_ text: String?) -> Bool { text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true }
        func longest(_ field: CourseField, _ text: String?, _ most: Int) {
            if (text ?? "").count > most { e[field] = "form.err.tooLong \(most)" }
        }

        if draft.isOpen(.type) { e[.type] = "form.err.type" }
        if draft.isOpen(.lessonFormat) { e[.lessonFormat] = "form.err.lessonFormat" }
        if isEmpty(f.name) { e[.name] = "form.err.required" }
        longest(.name, f.name, 150)
        longest(.description, f.description, 5000)
        if !draft.isOpen(.type) {
            if draft.isOpen(.branch) { e[.branch] = "form.err.branch" } else if f.branchId == nil, isEmpty(f.customBranchName) { e[.customBranch] = "form.err.required" }
        }
        longest(.customBranch, f.customBranchName, 80)
        if (f.subBranchIds ?? []).count > CourseLimits.subBranches { e[.subBranches] = "form.err.subBranches \(CourseLimits.subBranches)" }

        if draft.isOpen(.place) { e[.place] = "form.err.place" } else if f.locationMode == .venue, f.locationId == nil { e[.location] = "form.err.location" }

        if !draft.isOpen(.type) {
            if f.type == .education {
                if f.allGradeLevels != true {
                    if let low = f.gradeMin, let high = f.gradeMax {
                        if low > high { e[.grades] = "form.err.gradeOrder" }
                    } else { e[.grades] = "form.err.grades" }
                }
            } else if let low = f.ageMin, CourseLimits.ages.contains(low) {
                if let high = f.ageMax, !CourseLimits.ages.contains(high) || low > high { e[.age] = "form.err.ageOrder" }
            } else { e[.age] = "form.err.ageMin" }
        }
        if let count = f.capacity, !CourseLimits.capacity.contains(count) { e[.capacity] = "form.err.whole \(1) \(CourseLimits.capacity.upperBound)" }
        if let count = f.instructorCount, !CourseLimits.instructors.contains(count) { e[.instructorCount] = "form.err.whole \(1) \(CourseLimits.instructors.upperBound)" }
        longest(.instructorNames, f.instructorNames, 300)

        if draft.isOpen(.period) { e[.period] = "form.err.period" } else if f.periodType != .allYear {
            if let start = f.startDate, let end = f.endDate { if end < start { e[.dates] = "form.err.dateOrder" } } else { e[.dates] = "form.err.dates" }
        }
        e.merge(slotProblems(f.scheduleSlots)) { old, _ in old }

        if draft.isOpen(.free) { e[.free] = "form.err.free" } else if !f.free {
            if let problem = amountProblem(f.priceAmount) { e[.price] = problem }
            if f.billingPeriod == nil { e[.billing] = "form.err.billing" }
            if let problem = discountProblem(f) { e[.discount] = problem }
        }
        longest(.priceNotes, f.priceNotes, 300)

        if draft.isOpen(.otherFees) { e[.otherFees] = "form.err.otherFees" } else if f.hasOtherFees {
            if f.otherFees.allSatisfy(isEmpty) { e[.otherFees] = "form.err.feeNames" }
            if f.otherFees.count > CourseLimits.otherFees { e[.otherFees] = "form.err.feesMost \(CourseLimits.otherFees)" }
            if f.otherFees.contains(where: { $0.count > 80 }) { e[.otherFees] = "form.err.tooLong \(80)" }
        }

        if draft.isOpen(.equipment) { e[.equipment] = "form.err.equipment" } else if f.equipmentNeeded {
            let isBought = f.equipmentBuy == true || f.equipmentRent == true
            if f.equipmentProvided != true, !isBought { e[.equipment] = "form.err.equipmentHow" }
            if isBought, isEmpty(f.equipmentDescription) { e[.equipmentDescription] = "form.err.required" }
            if let problem = costProblem(f.equipmentCostNote) { e[.equipmentCost] = problem }
        }
        longest(.equipmentDescription, f.equipmentDescription, 500)
        longest(.equipmentCost, f.equipmentCostNote, 200)

        if draft.isOpen(.approach) { e[.approach] = "form.err.approach" } else if f.disabilityApproach != .standard {
            if (f.disabilityTypes ?? []).isEmpty { e[.disabilityTypes] = "form.err.disabilityTypes" }
            if f.disabilityTypes?.contains(.other) == true, isEmpty(f.disabilityOtherText) { e[.disabilityOther] = "form.err.required" }
        }
        longest(.disabilityOther, f.disabilityOtherText, 200)
        longest(.adaptations, f.adaptationsText, 1000)
        longest(.healthWarnings, f.healthWarnings, 1000)
        return e
    }

    /// The wrong field that stands highest on the page.
    static func first(_ problems: Problems) -> CourseField? { problems.keys.min { $0.place < $1.place } }

    private static func slotProblems(_ slots: [ScheduleSlotRequest]) -> Problems {
        if slots.isEmpty { return [.slots: "form.err.slots"] }
        var e: Problems = [:]
        if slots.count > CourseLimits.slots { e[.slots] = "form.err.slotsMost \(CourseLimits.slots)" }
        for (index, slot) in slots.enumerated() {
            if slot.endTime <= slot.startTime {
                e[.slot(index)] = "form.err.slotOrder"
            } else if slots.prefix(index).contains(where: { $0.dayOfWeek == slot.dayOfWeek && $0.endTime > $0.startTime
                && $0.startTime < slot.endTime && slot.startTime < $0.endTime }) {
                e[.slot(index)] = "form.err.slotOverlap"
            }
        }
        return e
    }

    private static func amountProblem(_ amount: Decimal?) -> LocalizedStringResource? {
        guard let amount, amount > 0 else { return "amount.zero" }
        return amount > CourseLimits.highestPrice ? "amount.tooLarge" : nil
    }

    private static func discountProblem(_ f: CourseRequest) -> LocalizedStringResource? {
        switch f.discountType {
        case nil: return nil
        case .percent: return f.discountValue.map { (1...99).contains($0) } == true ? nil : "form.err.percent"
        default:
            guard let value = f.discountValue else { return "form.err.discountAmount" }
            if let problem = amountProblem(value) { return problem }
            return f.priceAmount.map { value >= $0 } == true ? "form.err.discountBelow" : nil
        }
    }

    /// Yaklaşık maliyet is free text ("Satın almak için yaklaşık 3000 TL"): an amount alone follows the rules of an amount,
    /// one in a sentence may not be too large.
    static func costProblem(_ note: String?) -> LocalizedStringResource? {
        guard let note, note.contains(where: \.isNumber) else { return nil }
        switch AmountInput.read(note) {
        case .failure(.zero): return "amount.zero"
        case .failure(.tooLarge): return "amount.tooLarge"
        case .failure(.decimals): return "amount.decimals"
        default:
            let numbers = note.split { !$0.isNumber && $0 != "." }.compactMap { Decimal(string: $0.filter(\.isNumber), locale: Locale(identifier: "en_US_POSIX")) }
            return numbers.contains { $0 > CourseLimits.highestPrice } ? "amount.tooLarge" : nil
        }
    }

    /// The price the course page will show, rounded half up as the API does; nil without a valid discount.
    static func discountedPrice(_ f: CourseRequest) -> Decimal? {
        guard !f.free, f.discountType != nil, let price = f.priceAmount, let value = f.discountValue, amountProblem(price) == nil, discountProblem(f) == nil else { return nil }
        let now = f.discountType == .percent ? price * (100 - value) / 100 : price - value
        var exact = now, rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 2, .plain)
        return rounded
    }
}

/// What a person typed in one field, to put it back after somebody else saved the course meanwhile (web "Benim yazdıklarım").
struct CourseChange {
    let name: LocalizedStringResource
    let differs: (CourseRequest, CourseRequest) -> Bool
    let copy: (CourseRequest, inout CourseRequest) -> Void

    /// Fields that only make sense together stand on one line.
    private static func field(_ name: LocalizedStringResource, _ parts: Part...) -> CourseChange {
        CourseChange(name: name, differs: { a, b in parts.contains { $0.differs(a, b) } }, copy: { from, to in parts.forEach { $0.copy(from, &to) } })
    }

    private struct Part {
        let differs: (CourseRequest, CourseRequest) -> Bool
        let copy: (CourseRequest, inout CourseRequest) -> Void

        init<Value: Equatable>(_ path: WritableKeyPath<CourseRequest, Value>) {
            differs = { $0[keyPath: path] != $1[keyPath: path] }
            copy = { $1[keyPath: path] = $0[keyPath: path] }
        }
    }

    static var all: [CourseChange] {
        [field("form.type", Part(\.type), Part(\.branchId), Part(\.customBranchName), Part(\.subBranchIds), Part(\.para)),
         field("form.lessonFormat", Part(\.lessonFormat)), field("form.name", Part(\.name)), field("form.description", Part(\.description)),
         field("form.locationMode", Part(\.locationMode), Part(\.locationId)), field("filter.gender", Part(\.gender)),
         field("form.ages", Part(\.ageMin), Part(\.ageMax)), field("form.grades", Part(\.gradeMin), Part(\.gradeMax), Part(\.allGradeLevels)),
         field("course.level", Part(\.level)), field("course.capacity", Part(\.capacity)), field("course.tryoutRequired", Part(\.tryoutRequired)),
         field("course.freeTrial", Part(\.freeTrial)), field("course.period", Part(\.periodType), Part(\.startDate), Part(\.endDate)),
         field("course.schedule", Part(\.scheduleSlots)),
         field("course.price", Part(\.free), Part(\.priceAmount), Part(\.billingPeriod), Part(\.priceNotes), Part(\.discountType), Part(\.discountValue), Part(\.discountEndsAt)),
         field("course.otherFees", Part(\.hasOtherFees), Part(\.otherFees)),
         field("course.equipment", Part(\.equipmentNeeded), Part(\.equipmentProvided), Part(\.equipmentBuy), Part(\.equipmentRent), Part(\.equipmentDescription), Part(\.equipmentCostNote)),
         field("course.accessibility", Part(\.disabilityApproach), Part(\.disabilityTypes), Part(\.disabilityOtherText), Part(\.adaptationsText), Part(\.companionAllowed)),
         field("course.health", Part(\.healthWarnings), Part(\.healthReportRequired)),
         field("course.instructors", Part(\.instructorCount), Part(\.instructorNames))]
    }

    /// What `mine` changed since `original`.
    static func made(_ mine: CourseRequest, since original: CourseRequest) -> [CourseChange] { all.filter { $0.differs(original, mine) } }
}

extension CourseRequest {
    /// What is sent: only what the rules allow for the chosen type, so a value left over from another choice never goes out
    /// (web `formToRequest`, API doc 16).
    var sendable: CourseRequest {
        var f = self
        func text(_ value: String?) -> String? {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        f.name = text(name) ?? ""
        for field in [\CourseRequest.description, \.customBranchName, \.disabilityOtherText, \.adaptationsText, \.healthWarnings, \.priceNotes,
                      \.equipmentDescription, \.equipmentCostNote, \.instructorNames] { f[keyPath: field] = text(f[keyPath: field]) }
        if type != .sports {
            f.gender = .all
            (f.para, f.tryoutRequired, f.healthReportRequired) = (false, false, false)
        }
        if type == .education {
            (f.ageMin, f.ageMax) = (nil, nil)
            if allGradeLevels == true { (f.gradeMin, f.gradeMax) = (nil, nil) }
        } else {
            (f.gradeMin, f.gradeMax, f.allGradeLevels) = (nil, nil, false)
        }
        if branchId == nil { f.subBranchIds = [] } else { f.customBranchName = nil }
        if locationMode != .venue { f.locationId = nil }
        // Uyarlamalar and Refakatçi belong to every approach; the kinds of disability do not.
        if disabilityApproach == .standard { f.disabilityTypes = [] }
        if f.disabilityTypes?.contains(.other) != true { f.disabilityOtherText = nil }
        if periodType == .allYear { (f.startDate, f.endDate) = (nil, nil) }
        if free { (f.priceAmount, f.billingPeriod, f.discountType) = (nil, nil, nil) }
        if f.discountType == nil { (f.discountValue, f.discountEndsAt) = (nil, nil) }
        if !equipmentNeeded {
            (f.equipmentProvided, f.equipmentBuy, f.equipmentRent) = (false, false, false)
            f.equipmentCostNote = nil
        }
        if f.equipmentBuy != true, f.equipmentRent != true { f.equipmentDescription = nil }
        if !hasOtherFees { f.otherFees = [] }
        return f
    }
}
