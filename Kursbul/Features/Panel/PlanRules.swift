import Foundation
import KursbulKit
import Observation

/// What the kurum's plan leaves out (web `planAccess.ts`, API doc 27).
enum PlanRules {
    /// One line of the comparison of the two plans (web `planFeatures.ts`; change it together with doc 27).
    struct Row: Equatable, Identifiable {
        enum Value: Equatable { case has(Bool), limit(Int?), onlyOwner }
        let key: String
        let starter: Value
        let pro: Value
        var id: String { key }
    }

    static let comparison: [Row] = [
        Row(key: "MAX_MANAGERS", starter: .onlyOwner, pro: .limit(10)),
        Row(key: "MAX_COURSES", starter: .limit(10), pro: .limit(nil)),
        Row(key: "MAX_LOCATIONS", starter: .limit(2), pro: .limit(nil)),
        Row(key: "STATS_FUNNEL", starter: .has(false), pro: .has(true)),
        Row(key: "STATS_DEMAND_INSIGHTS", starter: .has(false), pro: .has(true)),
        Row(key: "REPORT_PDF", starter: .has(false), pro: .has(true)),
        Row(key: "EXPORT_EXCEL", starter: .has(true), pro: .has(true)),
        Row(key: "COURSE_SPACE_EVENTS", starter: .has(false), pro: .has(true)),
        Row(key: "STUDENT_MANAGEMENT", starter: .has(false), pro: .has(true)),
        Row(key: "ATTENDANCE", starter: .has(false), pro: .has(true)),
        Row(key: "DUES", starter: .has(false), pro: .has(true)),
        Row(key: "EQUIPMENT", starter: .has(false), pro: .has(true)),
    ]

    /// Not in Başlangıç, also while the API does not enforce the rules yet.
    static let onlyInProfessional = Set(comparison.filter { $0.starter == .has(false) }.map(\.key))

    static func isStarter(_ membership: MembershipDetail?) -> Bool { membership?.planCode == "STARTER" }

    /// False while the membership is unknown: the API's 403 has the last word.
    static func hides(_ feature: String, in membership: MembershipDetail?) -> Bool {
        guard let membership else { return false }
        if isStarter(membership) { return onlyInProfessional.contains(feature) }
        guard membership.enforce else { return false }
        return !(membership.entitlements ?? []).contains { $0.key == feature && $0.enabled }
    }

    /// The number a limit allows, or nil when there is none to show. Başlangıç and no membership use the comparison, also before launch.
    static func limit(_ key: String, in membership: MembershipDetail?) -> Int? {
        guard let membership else { return nil }
        if isStarter(membership) || membership.state == .none {
            switch comparison.first(where: { $0.key == key })?.starter {
            case .onlyOwner: return 1
            case .limit(let most): return most
            default: return nil
            }
        }
        return membership.enforce ? membership.entitlements?.first { $0.key == key }?.limit : nil
    }

    /// The pages of the panel menu: what the plan lacks is left out, and only the manager sees Ayarlar.
    static func shows(_ page: PanelPageID, role: ProviderRole?, in membership: MembershipDetail?) -> Bool {
        switch page {
        case .students: !hides("STUDENT_MANAGEMENT", in: membership)
        case .dues: !hides("DUES", in: membership)
        case .equipment: !hides("EQUIPMENT", in: membership)
        case .team: !isStarter(membership)
        case .settings: role == .owner
        default: true
        }
    }
}

/// The membership of the account's kurum, for every page of the panel. Unknown: nothing is hidden.
@MainActor
@Observable
final class PanelPlan {
    var membership: MembershipDetail?

    func load(_ api: APIClient, _ providerId: UUID) async {
        if let new = try? await api.send(ProviderPagesAPI.membership(providerId)) { membership = new }
    }

    func hides(_ feature: String) -> Bool { PlanRules.hides(feature, in: membership) }
}
