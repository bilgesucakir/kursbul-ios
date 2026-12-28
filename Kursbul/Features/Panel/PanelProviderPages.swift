import KursbulKit
import SwiftUI

// MARK: Kurum bilgileri

struct ProviderInfoPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        KursbulList {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.provider(id)) }) { detail in
                Group {
                    ValueRow(label: "info.name", value: detail.name)
                    ValueRow(label: "info.type", value: localizedValue("providerType." + detail.providerType))
                    if let role = detail.myRole { ValueRow(label: "info.role", value: role.title) }
                    if let completeness = detail.completeness {
                        if !completeness.complete {
                            Text("info.missingCount \(completeness.missing.count)").font(KursbulFont.body).foregroundStyle(KursbulColor.warning)
                        }
                    }
                }
                if let about = detail.description, !about.isEmpty {
                    KursbulSection("info.about") { Text(about).font(KursbulFont.body) }
                }
                contact(detail)
                hours(detail)
                audience(detail)
                keyPeople(detail)
            }
            ResourceSection(title: "info.serviceAreas", fetch: { try await api.send(ProviderPagesAPI.serviceAreas(id)) }) { areas in
                if areas.isEmpty {
                    Text("page.empty").font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                } else {
                    ForEach(areas, id: \.districtId) { Text("\($0.districtName), \($0.cityName)").font(KursbulFont.body) }
                }
                // Owners and staff may both change them (doc 15).
                NavigationLink { ServiceAreasEditView(providerId: id) } label: { Text("serviceAreas.edit") }
            }
        }
        .pageTitle("kurum.info")
        .toolbar {
            if provider.myRole == .owner {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { ProviderFormView(provider: provider) } label: { Text("action.edit") }
                }
            }
        }
        .reloadOnReturn($reload)
        .id(reload)
        .refreshable { reload += 1 }
    }

    @ViewBuilder
    private func contact(_ detail: ProviderDetail) -> some View {
        let rows: [(LocalizedStringKey, String)] = [("info.phone", detail.phone), ("info.email", detail.email), ("info.website", detail.website)]
            .compactMap { label, value in value.flatMap { $0.isEmpty ? nil : (label, $0) } }
        if !rows.isEmpty {
            KursbulSection("info.contact") { ForEach(rows, id: \.1) { ValueRow(label: $0.0, value: $0.1) } }
        }
    }

    @ViewBuilder
    private func hours(_ detail: ProviderDetail) -> some View {
        if detail.workingHours != nil || detail.workingHoursText?.isEmpty == false {
            KursbulSection("info.hours") { WorkingHoursRows(hours: detail.workingHours, note: detail.workingHoursText) }
        }
    }

    @ViewBuilder
    private func audience(_ detail: ProviderDetail) -> some View {
        let empty = (detail.ageMin == nil || detail.ageMax == nil) && detail.activeAthleteCount == nil
            && (detail.activitiesText ?? "").isEmpty && detail.worksWithDisabilities == nil
        if !empty {
            KursbulSection("info.audience") {
                if let min = detail.ageMin, let max = detail.ageMax {
                    ValueRow(label: "info.ages", value: "\(min)–\(max)")
                }
                if let count = detail.activeAthleteCount { ValueRow(label: "info.athletes", value: count.formatted(.number.locale(.app))) }
                if let activities = detail.activitiesText, !activities.isEmpty { Text(activities).font(KursbulFont.body) }
                if let works = detail.worksWithDisabilities {
                    ValueRow(label: "info.disabilities", value: String(localized: works ? "info.yes" : "info.no"))
                }
            }
        }
    }

    @ViewBuilder
    private func keyPeople(_ detail: ProviderDetail) -> some View {
        if let people = detail.keyPeople, !people.isEmpty {
            KursbulSection("info.keyPeople") {
                ForEach(people, id: \.name) { person in
                    TitledRow(person.name, person.title)
                }
            }
        }
    }
}

extension ProviderRole {
    var title: String {
        switch self {
        case .owner: String(localized: "role.owner")
        case .staff: String(localized: "role.staff")
        case .unknown: String(localized: "status.unknown")
        }
    }
}

// MARK: Konumlar

struct LocationsPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        KursbulList {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.locations(id)) }) { locations in
                if locations.isEmpty {
                    Text("page.empty").font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                }
                ForEach(locations) { location in
                    NavigationLink { LocationFormView(provider: provider, locationId: location.id) } label: {
                    TitledRow(location.label ?? location.addressLine ?? location.districtName, "\(location.districtName), \(location.cityName)",
                              location.label == nil ? nil : location.addressLine,
                              (location.accessibility ?? [:]).filter(\.value).keys.sorted().map { localizedValue("access." + $0) }.joined(separator: ", ")) {
                        ForEach(location.transitStops ?? []) { stop in
                            Label(stop.stopName, systemImage: "tram").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                        }
                        HStack {
                            if location.primary == true { TintLabel(text: String(localized: "loc.primary")) }
                            if !location.hasCoordinates { StatusLabel(text: String(localized: "loc.noPin"), tone: .waiting) }
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    }
                }
            }
            .id(reload)
        }
        .pageTitle("kurum.locations")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { LocationFormView(provider: provider, locationId: nil) } label: { Label("loc.new", systemImage: "plus") }
            }
        }
        .refreshable { reload += 1 }
        .reloadOnReturn($reload)
    }
}

// MARK: Ekip

struct TeamPage: View {
    let provider: ProviderSummary
    @State private var reload = 0

    var body: some View {
        KursbulList {
            if provider.myRole == .staff {
                Text("page.forbidden.owner").font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
            } else {
                TeamManageSection(provider: provider) { reload += 1 }
            }
            Section { LeaveProviderButton(provider: provider) }
        }
        .pageTitle("kurum.team")
        .id(reload)
        .refreshable { reload += 1 }
    }
}

// MARK: Üyelik

struct MembershipPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @Environment(PanelPlan.self) private var plan
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        KursbulList {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.membership(id)) }) { membership in
                Section { card(membership) }
                    // The menu follows a plan bought or changed since it was read.
                    .onAppear { plan.membership = membership }
                let limits = (membership.entitlements ?? []).filter { $0.key.hasPrefix("MAX_") }
                if !limits.isEmpty {
                    KursbulSection("membership.limits") {
                        ForEach(PlanRules.comparison.filter { $0.key.hasPrefix("MAX_") }) { row in
                            if let entitlement = limits.first(where: { $0.key == row.key }) {
                                ValueRow(label: LocalizedStringKey("feature." + row.key), value: usage(entitlement, membership))
                            }
                        }
                    }
                }
                KursbulSection("membership.compare") {
                    if !typeSize.isAccessibilitySize {
                        columns { Text("membership.feature") } starter: { planTitle("STARTER", membership) } pro: { planTitle("PRO", membership) }
                            .font(KursbulFont.smallStrong)
                    }
                    ForEach(PlanRules.comparison) { row in comparison(row) }
                }
                if provider.myRole != .owner {
                    Section { Text("membership.ownerNote").font(KursbulFont.body).foregroundStyle(KursbulColor.muted) }
                }
            }
            .id(reload)
        }
        .pageTitle("kurum.membership")
        .refreshable { reload += 1 }
    }

    /// The plan, what it is now and until when, as on the web's plan card.
    @ViewBuilder private func card(_ m: MembershipDetail) -> some View {
        let state = String(localized: m.state.label)
        let now = m.freeTrial == true && m.state != .none ? String(localized: "membership.freeMonth") : state
        VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
            if m.state != .none, let code = m.planCode {
                Text(verbatim: planName(code)).font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
            }
            Text(verbatim: now).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
            if now != state { Text(verbatim: state) }
            if let ends = m.expiresAt {
                Text(m.freeTrial == true ? "membership.freeUntil \(shortDate(ends))" : "membership.until \(shortDate(ends))")
            }
            if let renews = m.autoRenew, m.state == .active || m.state == .grace {
                Text(renews ? "membership.renews" : "membership.doesNotRenew")
            }
            if let source = m.source, ["APP_STORE", "GOOGLE_PLAY"].contains(source) { Text(verbatim: localizedValue("membership.managed." + source)) }
            if m.purchasedByYou == true { Text("membership.boughtByYou") }
        }
        .font(KursbulFont.body)
        .foregroundStyle(KursbulColor.muted)
        .accessibilityElement(children: .combine)
    }

    private func planName(_ code: String) -> String { catalogText("membership.plan." + code, fallback: code) }

    private func planTitle(_ code: String, _ m: MembershipDetail) -> some View {
        let isOwn = m.planCode == code && (m.state == .active || m.state == .grace)
        return VStack(spacing: 0) {
            Text(verbatim: planName(code))
            if isOwn { Text("membership.yours").font(KursbulFont.small) }
        }
        .foregroundStyle(isOwn ? KursbulColor.action : KursbulColor.ink)
    }

    /// Before launch a limit is only announced, so it does not read like one that applies now.
    private func usage(_ e: Entitlement, _ m: MembershipDetail) -> String {
        let used = e.used ?? 0
        let most = PlanRules.isStarter(m) || m.state == .none ? PlanRules.limit(e.key, in: m) : e.limit
        guard let most else { return String(localized: "membership.usedUnlimited \(used)") }
        return m.enforce ? "\(used) / \(most)" : String(localized: "membership.usedUpTo \(used) \(most)")
    }

    @ViewBuilder private func comparison(_ row: PlanRules.Row) -> some View {
        let label = Text(LocalizedStringKey("feature." + row.key))
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                    label.font(KursbulFont.item)
                    Text(verbatim: "\(planName("STARTER")): \(text(row.starter))")
                    Text(verbatim: "\(planName("PRO")): \(text(row.pro))")
                }
            } else {
                columns { label } starter: { value(row.starter) } pro: { value(row.pro) }
            }
        }
        .font(KursbulFont.small)
        .foregroundStyle(KursbulColor.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: "\(planName("STARTER")): \(text(row.starter)), \(planName("PRO")): \(text(row.pro))"))
    }

    private func columns(@ViewBuilder label: () -> some View, @ViewBuilder starter: () -> some View, @ViewBuilder pro: () -> some View) -> some View {
        HStack(spacing: KursbulSpacing.s2) {
            label().multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            starter().frame(width: 84)
            pro().frame(width: 84)
        }
        .multilineTextAlignment(.center)
    }

    @ViewBuilder private func value(_ v: PlanRules.Row.Value) -> some View {
        if case .has(let yes) = v {
            Image(systemName: yes ? "checkmark" : "minus").fontWeight(.semibold).foregroundStyle(yes ? KursbulColor.success : KursbulColor.muted)
        } else {
            Text(verbatim: text(v))
        }
    }

    private func text(_ v: PlanRules.Row.Value) -> String {
        switch v {
        case .has(let yes): String(localized: yes ? "membership.included" : "membership.notIncluded")
        case .limit(nil): String(localized: "membership.unlimited")
        case .limit(let most?): String(localized: "membership.upTo \(most)")
        case .onlyOwner: String(localized: "membership.managerOnly")
        }
    }
}

extension MembershipState {
    var label: LocalizedStringResource {
        switch self {
        case .freePeriod: "membership.state.free"
        case .active: "membership.state.active"
        case .grace: "membership.state.grace"
        case .none: "membership.state.none"
        case .unknown: "status.unknown"
        }
    }
}

// MARK: Ayarlar

/// The web Ayarlar page is the owner's "delete the kurum" page. Here: what the kurum holds, read-only.
struct SettingsPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @Environment(PanelPlan.self) private var plan
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        let owner = provider.myRole == .owner
        KursbulList {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.provider(id)) }) { detail in
                if !plan.hides("REPORT_PDF") { ValueRow(label: "settings.summaryEmail", value: String(localized: detail.monthlySummaryEmail ? "info.yes" : "info.no")) }
                ValueRow(label: "info.role", value: (detail.myRole ?? provider.myRole)?.title ?? "")
            }
            if owner {
                ResourceSection(title: "settings.holds", fetch: {
                    async let locations = api.send(ProviderPagesAPI.locations(id))
                    async let members = api.send(ProviderPagesAPI.members(id))
                    async let invitations = api.send(ProviderPagesAPI.invitations(id))
                    return try await [locations.count, members.count, invitations.count]
                }) { counts in
                    ValueRow(label: "kurum.locations", value: counts[0].formatted(.number.locale(.app)))
                    ValueRow(label: "team.members", value: counts[1].formatted(.number.locale(.app)))
                    ValueRow(label: "team.invitations", value: counts[2].formatted(.number.locale(.app)))
                }
            }
            Section {
                if owner {
                    NavigationLink { DeleteProviderView(provider: provider) } label: {
                        Label("deleteProvider.title", systemImage: "trash").foregroundStyle(KursbulColor.error)
                    }
                } else {
                    Text("page.forbidden.owner").font(KursbulFont.body).foregroundStyle(KursbulColor.muted)
                }
            }
        }
        .pageTitle("kurum.settings")
        .id(reload)
        .refreshable { reload += 1 }
    }
}
