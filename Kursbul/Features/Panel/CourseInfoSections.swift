import KursbulKit
import SwiftUI

// Everything the kurum wrote about a course, to read without opening the form (web tabs Bilgiler and Program ve ücret).

struct CourseInfoSections: View {
    let provider: ProviderSummary
    let course: CourseDetail
    @Environment(AppModel.self) private var appModel
    @State private var location: String?

    var body: some View {
        if let text = course.description, !text.isEmpty { KursbulSection("course.about") { Text(text) } }

        KursbulSection("detail.about") {
            ValueRow(label: "detail.type", value: localizedValue("courseType." + course.type))
            ValueRow(label: "detail.format", value: localizedValue("lessonFormat." + course.lessonFormat))
            InfoRow(label: "detail.branch", value: branches)
            InfoRow(label: "detail.location", value: course.locationMode.map { localizedValue("locationMode." + $0) })
            InfoRow(label: "form.location", value: location)
            InfoRow(label: "detail.gender", value: course.gender.map { localizedValue("gender." + $0) })
            InfoRow(label: "detail.age", value: range(course.ageMin, course.ageMax))
            InfoRow(label: "detail.grade", value: course.allGradeLevels == true ? String(localized: "detail.allGrades") : range(course.gradeMin, course.gradeMax))
            InfoRow(label: "detail.level", value: course.level.map { localizedValue("level." + $0) })
            if course.type == "SPORTS" { ValueRow(label: "filter.para", value: yesNo(course.para)) }
            ValueRow(label: "detail.tryout", value: yesNo(course.tryoutRequired))
            ValueRow(label: "course.freeTrial", value: yesNo(course.freeTrial))
            InfoRow(label: "detail.capacity", value: course.capacity.map(String.init))
            InfoRow(label: "detail.instructorCount", value: course.instructorCount.map(String.init))
            InfoRow(label: "detail.instructors", value: course.instructorNames)
        }
        .task(id: course.locationId) {
            guard let id = course.locationId, let all = try? await appModel.api.send(ProviderPagesAPI.locations(provider.id)) else { return }
            location = all.first { $0.id == id }.map { place in
                [place.label, place.addressLine].compactMap { $0 }.first { !$0.isEmpty } ?? "\(place.districtName), \(place.cityName)"
            }
        }

        if let slots = course.scheduleSlots, !slots.isEmpty {
            KursbulSection("detail.schedule") {
                InfoRow(label: "detail.period", value: course.periodType.map { localizedValue("period." + $0) })
                InfoRow(label: "detail.starts", value: dayText(iso: course.startDate))
                InfoRow(label: "detail.ends", value: dayText(iso: course.endDate))
                ForEach(slots) { slot in
                    ValueRow(label: weekday(slot.dayOfWeek), value: "\(slot.startTime.prefix(5)) – \(slot.endTime.prefix(5))")
                }
            }
        }

        KursbulSection("detail.price") {
            if course.free {
                Text("courses.free")
            } else if let amount = course.priceAmount {
                ValueRow(label: "detail.price", value: price(amount))
                if course.hasActiveDiscount == true, let discounted = course.discountedPriceAmount {
                    ValueRow(label: "detail.discounted", value: price(discounted))
                    InfoRow(label: "detail.discountEnds", value: dayText(iso: course.discountEndsAt))
                }
            }
            LabeledText(label: "detail.priceNotes", text: course.priceNotes)
            if course.hasOtherFees == true { LabeledText(label: "detail.otherFees", text: course.otherFees?.joined(separator: "\n")) }
        }

        KursbulSection("course.equipment") {
            ValueRow(label: "detail.equipmentNeeded", value: yesNo(course.equipmentNeeded))
            if course.equipmentNeeded == true {
                if course.equipmentProvided == true { Text("form.equipmentProvided") }
                if course.equipmentBuy == true { Text("form.equipmentBuy") }
                if course.equipmentRent == true { Text("form.equipmentRent") }
                LabeledText(label: "form.equipmentDescription", text: course.equipmentDescription)
                LabeledText(label: "form.equipmentCost", text: course.equipmentCostNote)
            }
        }

        KursbulSection("course.accessibility") {
            InfoRow(label: "detail.disability", value: course.disabilityApproach.map { localizedValue("disability." + $0) })
            LabeledText(label: "course.access.types", text: disabilityTypes)
            LabeledText(label: "form.adaptations", text: course.adaptationsText)
            if let companion = course.companionAllowed {
                ValueRow(label: "detail.companion", value: String(localized: companion ? "detail.companion.yes" : "detail.companion.no"))
            }
        }

        KursbulSection("detail.health") {
            ValueRow(label: "form.healthReport", value: yesNo(course.healthReportRequired))
            if let warnings = course.healthWarnings, !warnings.isEmpty { Text(verbatim: warnings) }
        }

        Section {
            InfoRow(label: "detail.published", value: dateTimeText(course.publishedAt))
            InfoRow(label: "detail.updated", value: dateTimeText(course.updatedAt))
        }
    }

    private func yesNo(_ answer: Bool?) -> String { String(localized: answer == true ? "detail.yes" : "detail.no") }

    private var branches: String? {
        let names = ([course.branch].compactMap { $0 } + (course.subBranches ?? [])).map(\.localName) + [course.customBranchName].compactMap { $0 }
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    /// "Diğer" is replaced by what the kurum wrote for it.
    private var disabilityTypes: String {
        (course.disabilityTypes ?? []).map { $0 == .other ? course.disabilityOtherText ?? enumText($0) : enumText($0) }.joined(separator: ", ")
    }

    private func range(_ min: Int?, _ max: Int?) -> String? {
        switch (min, max) {
        case let (min?, max?): "\(min) – \(max)"
        case let (min?, nil): "\(min)+"
        case let (nil, max?): "– \(max)"
        default: nil
        }
    }

    private func price(_ amount: Double) -> String {
        let money = shortMoney(amount, course.currency)
        guard let period = course.billingPeriod else { return money }
        return "\(money), \(localizedValue("billing." + period))"
    }

    private func weekday(_ day: Int) -> LocalizedStringKey {
        let names = ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"]
        return LocalizedStringKey("weekday." + names[min(max(day, 1), 7) - 1])
    }
}

extension NamedRef {
    var localName: String { Locale.app.isTurkish ? nameTr : nameEn }
}
