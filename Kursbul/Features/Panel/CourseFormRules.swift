import Foundation
import KursbulKit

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
