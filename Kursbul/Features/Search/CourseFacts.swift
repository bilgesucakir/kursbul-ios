import KursbulKit
import SwiftUI

// What a person should know before coming, on the course page (web `CourseView.vue`: equipment, access, health).

/// A label over its text, for answers too long for one line.
struct LabeledText: View {
    let label: LocalizedStringKey
    let text: String?

    var body: some View {
        if let text, !text.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                Text(verbatim: text)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct EquipmentSection: View {
    let course: PublicCourseResponse

    var body: some View {
        if course.equipmentNeeded {
            KursbulSection("course.extraEquipment") {
                Text("course.extraEquipment.needed")
                if course.equipmentProvided == true { Text("course.extraEquipment.provided") }
                if course.equipmentBuy == true { Text("course.extraEquipment.buy") }
                if course.equipmentRent == true { Text("course.extraEquipment.rent") }
                LabeledText(label: "course.extraEquipment.what", text: course.equipmentDescription)
                LabeledText(label: "course.extraEquipment.cost", text: course.equipmentCostNote)
            }
        }
    }
}

struct AccessSection: View {
    let course: PublicCourseResponse

    var body: some View {
        if hasAny {
            KursbulSection("course.accessibility") {
                LabeledText(label: "course.access.approach", text: approach)
                LabeledText(label: "course.access.types", text: types)
                LabeledText(label: "course.access.adaptations", text: course.adaptationsText)
                if let companion = course.companionAllowed {
                    Text(companion ? "course.access.companionYes" : "course.access.companionNo")
                }
                ForEach(venue, id: \.feature) { answer in
                    ValueRow(verbatim: enumText(answer.feature),
                             value: String(localized: answer.yes ? "course.access.yes" : "course.access.no"))
                }
                LabeledText(label: "course.access.other", text: course.otherAccessibilityText)
            }
        }
    }

    private var hasAny: Bool {
        approach != nil || !types.isEmpty || course.adaptationsText != nil || course.companionAllowed != nil
            || !venue.isEmpty || course.otherAccessibilityText != nil
    }

    private var approach: String? {
        let approach = course.card?.badges?.disabilityApproach
        return approach == .standard ? nil : enumText(approach)
    }

    /// "Diğer" is replaced by what the kurum wrote for it.
    private var types: String {
        (course.disabilityTypes ?? []).compactMap { $0 == .other ? course.disabilityOtherText ?? enumText($0) : enumText($0) }
            .joined(separator: ", ")
    }

    /// Only the questions the kurum answered, in the order of the web.
    private var venue: [(feature: AccessibilityFeature, yes: Bool)] {
        AccessibilityFeature.allCases.compactMap { feature in
            course.venueAccessibility?[feature.rawValue].map { (feature, $0) }
        }
    }
}

struct HealthSection: View {
    let course: PublicCourseResponse

    var body: some View {
        if course.healthWarnings != nil || course.healthReportRequired {
            KursbulSection("course.health") {
                if let warnings = course.healthWarnings { Text(verbatim: warnings) }
                if course.healthReportRequired { Text("course.healthReport") }
            }
        }
    }
}

/// Photos side by side, at the edge of the page.
struct PhotoStrip: View {
    let photos: [ImageResponse]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: KursbulSpacing.s2) {
                ForEach(photos) {
                    RemoteImage(url: $0.urls?.medium)
                        .frame(width: 260, height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
                }
            }
        }
        .scrollIndicators(.hidden)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }
}
