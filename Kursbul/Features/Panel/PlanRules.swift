import KursbulKit

/// What the kurum's plan leaves out (web `planAccess.ts`, API doc 27).
enum PlanRules {
    /// Not in Başlangıç, also while the API does not enforce the rules yet.
    static let onlyInProfessional: Set<String> = [
        "STATS_FUNNEL", "STATS_DEMAND_INSIGHTS", "REPORT_PDF", "COURSE_SPACE_EVENTS", "STUDENT_MANAGEMENT", "ATTENDANCE", "DUES", "EQUIPMENT",
    ]

    /// False while the membership is unknown: the API's 403 has the last word.
    static func hides(_ feature: String, in membership: MembershipDetail?) -> Bool {
        guard let membership else { return false }
        if membership.planCode == "STARTER" { return onlyInProfessional.contains(feature) }
        guard membership.enforce else { return false }
        return !(membership.entitlements ?? []).contains { $0.key == feature && $0.enabled }
    }
}
