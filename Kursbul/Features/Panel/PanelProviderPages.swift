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
        List {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.provider(id)) }) { detail in
                Group {
                    ValueRow(label: "info.name", value: detail.name)
                    ValueRow(label: "info.type", value: localizedValue("providerType." + detail.providerType))
                    if let role = detail.myRole { ValueRow(label: "info.role", value: role.title) }
                    if let completeness = detail.completeness {
                        if completeness.complete {
                            Text("info.complete").font(KursbulFont.body)
                        } else {
                            Text("info.missingCount \(completeness.missing.count)").font(KursbulFont.body).foregroundStyle(.orange)
                        }
                    }
                }
                if let about = detail.description, !about.isEmpty {
                    Section("info.about") { Text(about).font(KursbulFont.body) }
                }
                contact(detail)
                hours(detail)
                audience(detail)
                keyPeople(detail)
            }
            ResourceSection(title: "info.serviceAreas", fetch: { try await api.send(ProviderPagesAPI.serviceAreas(id)) }) { areas in
                if areas.isEmpty {
                    Text("page.empty").font(KursbulFont.body).foregroundStyle(.secondary)
                } else {
                    ForEach(areas, id: \.districtId) { Text("\($0.districtName), \($0.cityName)").font(KursbulFont.body) }
                }
                // Owners and staff may both change them (doc 15).
                NavigationLink { ServiceAreasEditView(providerId: id) } label: { Text("serviceAreas.edit") }
            }
        }
        .navigationTitle("kurum.info")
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
            Section("info.contact") { ForEach(rows, id: \.1) { ValueRow(label: $0.0, value: $0.1) } }
        }
    }

    @ViewBuilder
    private func hours(_ detail: ProviderDetail) -> some View {
        if let hours = detail.workingHours {
            Section("info.hours") {
                ForEach(hours.days, id: \.day) { day in
                    ValueRow(label: day.weekdayKey, value: day.open ? "\(day.opensAt ?? "") – \(day.closesAt ?? "")" : String(localized: "info.closed"))
                }
                if hours.publicHolidaysClosed { Text("info.holidaysClosed").font(KursbulFont.body) }
                if let note = detail.workingHoursText, !note.isEmpty { Text(note).font(KursbulFont.body) }
            }
        }
    }

    @ViewBuilder
    private func audience(_ detail: ProviderDetail) -> some View {
        Section("info.audience") {
            if let min = detail.ageMin, let max = detail.ageMax {
                ValueRow(label: "info.ages", value: "\(min)–\(max)")
            }
            if let count = detail.activeAthleteCount { ValueRow(label: "info.athletes", value: count.formatted()) }
            if let activities = detail.activitiesText, !activities.isEmpty { Text(activities).font(KursbulFont.body) }
            if let works = detail.worksWithDisabilities {
                ValueRow(label: "info.disabilities", value: String(localized: works ? "info.yes" : "info.no"))
            }
        }
    }

    @ViewBuilder
    private func keyPeople(_ detail: ProviderDetail) -> some View {
        if let people = detail.keyPeople, !people.isEmpty {
            Section("info.keyPeople") {
                ForEach(people, id: \.name) { person in
                    VStack(alignment: .leading) {
                        Text(person.name).font(KursbulFont.body.bold())
                        if let title = person.title { Text(title).font(KursbulFont.body).foregroundStyle(.secondary) }
                    }
                }
            }
        }
    }
}

private extension WorkingHours.Day {
    var weekdayKey: LocalizedStringKey { LocalizedStringKey("weekday." + day) }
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
        List {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.locations(id)) }) { locations in
                if locations.isEmpty {
                    Text("page.empty").font(KursbulFont.body).foregroundStyle(.secondary)
                }
                ForEach(locations) { location in
                    NavigationLink { LocationFormView(provider: provider, locationId: location.id) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(location.label ?? location.addressLine ?? location.districtName).font(KursbulFont.body.bold())
                        Text("\(location.districtName), \(location.cityName)").font(KursbulFont.body).foregroundStyle(.secondary)
                        if let address = location.addressLine, !address.isEmpty { Text(address).font(KursbulFont.body) }
                        HStack {
                            if location.primary == true { Text("loc.primary") }
                            Text(location.hasCoordinates ? "loc.pin" : "loc.noPin")
                                .foregroundStyle(location.hasCoordinates ? Color.secondary : Color.orange)
                        }
                        .font(KursbulFont.body)
                        let features = (location.accessibility ?? [:]).filter(\.value).keys.sorted()
                        if !features.isEmpty {
                            Text(features.map { localizedValue("access." + $0) }.joined(separator: ", "))
                                .font(KursbulFont.body).foregroundStyle(.secondary)
                        }
                        ForEach(location.transitStops ?? []) { stop in
                            Label(stop.stopName, systemImage: "tram").font(KursbulFont.body).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    }
                }
            }
            .id(reload)
        }
        .navigationTitle("kurum.locations")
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
    @Environment(AppModel.self) private var appModel
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        List {
            if provider.myRole == .staff {
                Text("page.forbidden.owner").font(KursbulFont.body).foregroundStyle(.secondary)
            } else {
                ResourceSection(title: "team.members", fetch: { try await api.send(ProviderPagesAPI.members(id)) }) { members in
                    ForEach(members) { member in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(member.firstName) \(member.lastName)").font(KursbulFont.body.bold())
                            Text(member.email).font(KursbulFont.body).foregroundStyle(.secondary)
                            Text(member.role.title).font(KursbulFont.body)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                TeamManageSection(provider: provider) { reload += 1 }
                ResourceSection(title: "team.invitations", fetch: { try await api.send(ProviderPagesAPI.invitations(id)) }) { invitations in
                    if invitations.isEmpty { Text("page.empty").font(KursbulFont.body).foregroundStyle(.secondary) }
                    ForEach(invitations) { invitation in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(invitation.email).font(KursbulFont.body.bold())
                            Text(invitation.role.title).font(KursbulFont.body)
                            if let expires = invitation.expiresAt { Text("team.expires \(shortDate(expires))").font(KursbulFont.body).foregroundStyle(.secondary) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Section { LeaveProviderButton(provider: provider) }
        }
        .navigationTitle("kurum.team")
        .id(reload)
        .refreshable { reload += 1 }
    }
}

// MARK: Üyelik

struct MembershipPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        List {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.membership(id)) }) { membership in
                Section {
                    ValueRow(label: "membership.state", value: String(localized: membership.state.label))
                    if let ends = membership.freePeriodEndsAt, membership.state == .freePeriod {
                        Text("fact.freePeriodEnds \(shortDate(ends))").font(KursbulFont.body)
                    }
                    if let ends = membership.expiresAt { ValueRow(label: "membership.expires", value: shortDate(ends)) }
                    if let renew = membership.autoRenew {
                        ValueRow(label: "membership.autoRenew", value: String(localized: renew ? "info.yes" : "info.no"))
                    }
                    if let source = membership.source {
                        ValueRow(label: "membership.source", value: localizedValue("membership.source." + source))
                    }
                    if !membership.enforce { Text("membership.notEnforced").font(KursbulFont.body).foregroundStyle(.secondary) }
                }
                if let entitlements = membership.entitlements, !entitlements.isEmpty {
                    Section("membership.entitlements") {
                        ForEach(entitlements, id: \.key) { entitlement in
                            LabeledContent {
                                Text(entitlementValue(entitlement)).font(KursbulFont.body)
                            } label: {
                                Text(LocalizedStringKey("feature." + entitlement.key)).font(KursbulFont.body)
                            }
                        }
                    }
                }
                Section { Text("membership.buyHint").font(KursbulFont.body).foregroundStyle(.secondary) }
            }
            .id(reload)
        }
        .navigationTitle("kurum.membership")
        .refreshable { reload += 1 }
    }

    private func entitlementValue(_ e: Entitlement) -> String {
        guard e.enabled else { return String(localized: "info.no") }
        guard let limit = e.limit else { return String(localized: "membership.unlimited") }
        return e.used.map { "\($0) / \(limit)" } ?? String(localized: "membership.upTo \(limit)")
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
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        let owner = provider.myRole == .owner
        List {
            ResourceSection(fetch: { try await api.send(ProviderPagesAPI.provider(id)) }) { detail in
                ValueRow(label: "settings.summaryEmail", value: String(localized: detail.monthlySummaryEmail ? "info.yes" : "info.no"))
                ValueRow(label: "info.role", value: (detail.myRole ?? provider.myRole)?.title ?? "")
            }
            if owner {
                ResourceSection(title: "settings.holds", fetch: {
                    async let locations = api.send(ProviderPagesAPI.locations(id))
                    async let members = api.send(ProviderPagesAPI.members(id))
                    async let invitations = api.send(ProviderPagesAPI.invitations(id))
                    return try await [locations.count, members.count, invitations.count]
                }) { counts in
                    ValueRow(label: "kurum.locations", value: counts[0].formatted())
                    ValueRow(label: "team.members", value: counts[1].formatted())
                    ValueRow(label: "team.invitations", value: counts[2].formatted())
                }
            }
            Section {
                if owner {
                    NavigationLink { DeleteProviderView(provider: provider) } label: {
                        Label("deleteProvider.title", systemImage: "trash").foregroundStyle(.red)
                    }
                } else {
                    Text("page.forbidden.owner").font(KursbulFont.body).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("kurum.settings")
        .id(reload)
        .refreshable { reload += 1 }
    }
}

// MARK: İstatistikler

struct StatsPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var reload = 0

    var body: some View {
        let api = appModel.api
        let id = provider.id
        let to = Date()
        let from = Calendar.current.date(byAdding: .day, value: -30, to: to) ?? to
        let toText = to.formatted(.iso8601.year().month().day())
        let fromText = from.formatted(.iso8601.year().month().day())
        List {
            Section { Text("stats.period").font(KursbulFont.body).foregroundStyle(.secondary) }
            ResourceSection(title: "stats.funnel", fetch: { try await api.send(ProviderPagesAPI.funnel(id, from: fromText, to: toText)) }) { funnel in
                funnelRow("stats.impressions", funnel.total.impressions, funnel.previousTotal.impressions)
                funnelRow("stats.pageViews", funnel.total.pageViews, funnel.previousTotal.pageViews)
                funnelRow("stats.contactTaps", funnel.total.contactTaps, funnel.previousTotal.contactTaps)
                funnelRow("stats.applyStarts", funnel.total.applyStarts, funnel.previousTotal.applyStarts)
                funnelRow("stats.applications", funnel.total.applications, funnel.previousTotal.applications)
            }
            ResourceSection(title: "stats.apps", fetch: { try await api.send(ProviderPagesAPI.applicationStats(id, from: fromText, to: toText)) }) { stats in
                ValueRow(label: "stats.applications", value: stats.total.applications.formatted())
                ForEach(ApplicationStatus.allCases.filter { (stats.total.byStatus[$0.rawValue] ?? 0) > 0 }, id: \.self) { status in
                    LabeledContent {
                        Text((stats.total.byStatus[status.rawValue] ?? 0).formatted()).font(KursbulFont.body)
                    } label: {
                        Text(status.label).font(KursbulFont.body)
                    }
                }
                ValueRow(label: "stats.accepted", value: stats.total.acceptedEver.formatted())
                ValueRow(label: "stats.rejected", value: stats.total.rejected.formatted())
                if let rate = stats.total.acceptanceRate { ValueRow(label: "stats.acceptanceRate", value: rate.formatted(.percent.precision(.fractionLength(0)))) }
            }
            ResourceSection(title: "stats.who", fetch: { try await api.send(ProviderPagesAPI.whoApplies(id, from: fromText, to: toText)) }) { who in
                ForEach(who.ageDistribution.buckets, id: \.from) { bucket in
                    LabeledContent {
                        PrivateCountText(count: PrivateCount(count: bucket.count, suppressed: bucket.suppressed)).font(KursbulFont.body)
                    } label: {
                        (bucket.to.map { Text("stats.bucket \(bucket.from) \($0)") } ?? Text("stats.bucketOpen \(bucket.from)")).font(KursbulFont.body)
                    }
                }
                countRow("stats.male", who.genderSplit.male)
                countRow("stats.female", who.genderSplit.female)
                countRow("stats.supportNeeds", who.supportNeeds.withSupportNeeds)
            }
            ResourceSection(title: "stats.demand", fetch: { try await api.send(ProviderPagesAPI.demand(id, from: fromText, to: toText)) }) { demand in
                ForEach(demand.topBranches, id: \.name) { branch in
                    LabeledContent {
                        PrivateCountText(count: branch.searches).font(KursbulFont.body)
                    } label: {
                        Text(branch.name).font(KursbulFont.body)
                    }
                }
            }
        }
        .navigationTitle("kurum.stats")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { StatsExportMenu(provider: provider) }
        }
        .id(reload)
        .refreshable { reload += 1 }
    }

    private func funnelRow(_ label: LocalizedStringKey, _ now: Int, _ before: Int) -> some View {
        LabeledContent {
            VStack(alignment: .trailing) {
                Text(now.formatted()).font(KursbulFont.body)
                Text("stats.previous \(before)").font(.footnote).foregroundStyle(.secondary)
            }
        } label: {
            Text(label).font(KursbulFont.body)
        }
    }

    private func countRow(_ label: LocalizedStringKey, _ count: PrivateCount) -> some View {
        LabeledContent {
            PrivateCountText(count: count).font(KursbulFont.body)
        } label: {
            Text(label).font(KursbulFont.body)
        }
    }
}

/// İstatistikler and the monthly summary as files (doc 24; no personal data, so no KVKK step).
private struct StatsExportMenu: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()

    var body: some View {
        let api = appModel.api
        let p = provider.id
        Menu {
            DownloadButton(title: "export.stats", runner: runner) { try await api.send(ProviderExportEndpoints.stats(providerId: p)) }
            DownloadButton(title: "export.summary", runner: runner) { try await api.send(ProviderExportEndpoints.summary(providerId: p)) }
        } label: {
            Label("export.title", systemImage: "square.and.arrow.down")
        }
        .actionAlert(runner)
    }
}
