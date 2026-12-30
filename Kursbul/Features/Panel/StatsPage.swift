import Charts
import KursbulKit
import SwiftUI

// İstatistikler (web `StatsView.vue`, API doc 22): number tiles, then a card for each question. Every card keeps its title and
// says "Yeterli veri yok" when there is nothing to draw.

@MainActor
@Observable
final class StatsModel {
    struct Query: Hashable {
        var span = StatsSpan.month
        var courseId: UUID?
    }

    private(set) var funnel = ResourceState<FunnelStats>.loading
    private(set) var overview = ResourceState<OverviewResponse>.loading
    private(set) var applications = ResourceState<ApplicationStats>.loading
    private(set) var who = ResourceState<WhoApplies>.loading
    private(set) var demand = ResourceState<DemandStats>.loading
    /// Drafts have no numbers.
    private(set) var courses: [CourseRow] = []
    private(set) var hidesFunnel = false
    private(set) var hidesDemand = false
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var run = 0

    func load(_ query: Query, api: APIClient, provider: UUID) async {
        run += 1
        let mine = run
        if !isReady {
            async let membership = try? api.send(ProviderPagesAPI.membership(provider))
            async let list = try? api.send(ProviderPagesAPI.courses(provider, status: nil, page: 0, size: 100)).items
            let plan = await membership
            hidesFunnel = PlanRules.hides("STATS_FUNNEL", in: plan)
            hidesDemand = PlanRules.hides("STATS_DEMAND_INSIGHTS", in: plan)
            courses = (await list ?? []).filter { $0.status != .draft }.sorted { $0.name.compare($1.name, locale: Locale(identifier: "tr_TR")) == .orderedAscending }
            isReady = plan != nil
        }
        guard mine == run, !Task.isCancelled else { return }
        let range = query.span.range(today: .todayInIstanbul())
        let from = range.from.isoString, to = range.to.isoString, course = query.courseId, byMonth = query.span.isByMonth
        async let a: Void = read({ self.funnel = $0 }, mine, skip: hidesFunnel) {
            try await api.send(ProviderPagesAPI.funnel(provider, from: from, to: to, courseId: course, byMonth: byMonth))
        }
        async let b: Void = read({ self.overview = $0 }, mine) {
            try await api.send(ProviderStatsEndpoints.overview(providerId: provider, from: range.from, to: range.to, courseId: course))
        }
        async let c: Void = read({ self.applications = $0 }, mine) { try await api.send(ProviderPagesAPI.applicationStats(provider, from: from, to: to, courseId: course)) }
        async let d: Void = read({ self.who = $0 }, mine) { try await api.send(ProviderPagesAPI.whoApplies(provider, from: from, to: to, courseId: course)) }
        async let e: Void = read({ self.demand = $0 }, mine, skip: hidesDemand) { try await api.send(ProviderPagesAPI.demand(provider, from: from, to: to)) }
        _ = await (a, b, c, d, e)
    }

    /// Each part stands on its own; an answer for an older choice is dropped.
    private func read<Value: Sendable>(_ show: @MainActor (ResourceState<Value>) -> Void, _ mine: Int, skip: Bool = false,
                                       _ fetch: @Sendable () async throws -> Value) async {
        guard !skip else { return }
        let state: ResourceState<Value>
        do {
            state = .loaded(try await fetch())
        } catch let error as APIError where error.status == 403 {
            state = .forbidden(error.code ?? .forbidden)
        } catch {
            state = .failed
        }
        if mine == run, !Task.isCancelled { show(state) }
    }
}

extension ResourceState {
    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }
}

struct StatsPage: View {
    let provider: ProviderSummary
    @Environment(AppModel.self) private var appModel
    @State private var model = StatsModel()
    @State private var query = StatsModel.Query()
    @State private var reload = 0

    private struct LoadKey: Hashable {
        let query: StatsModel.Query
        let reload: Int
    }

    var body: some View {
        KursbulList {
            if !tiles.isEmpty {
                Section { StatsTiles(tiles: tiles).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            }
            if !model.hidesFunnel {
                StatsCard("stats.funnel", model.funnel, isEmpty: { $0.total.impressions == 0 }, retry: retry) { funnel in
                    FunnelSteps(steps: StatsStep.steps(funnel.total, accepted: model.applications.value?.total.acceptedEver))
                }
                StatsCard(query.span.isByMonth ? "stats.monthly" : "stats.weekly", model.funnel,
                          isEmpty: { ($0.series ?? []).allSatisfy { $0.numbers.applications == 0 } }, retry: retry) { funnel in
                    ApplicationsChart(points: (funnel.series ?? []).sorted { $0.bucketStart < $1.bucketStart }, byMonth: query.span.isByMonth)
                }
            }
            StatsCard("stats.byCourse", model.overview, isEmpty: { rows($0).isEmpty }, retry: retry) { CourseBars(rows: rows($0)) }
            StatsCard("stats.status", model.applications, isEmpty: { StatsStatus.slices($0.total.byStatus).isEmpty }, retry: retry) { stats in
                StatsRing(slices: StatsStatus.slices(stats.total.byStatus).map {
                    .init(name: $0.status.map { localizedValue("status.app." + $0.rawValue) } ?? String(localized: "stats.other"), count: $0.count, color: $0.color)
                })
                if let rate = stats.total.acceptanceRate { StatsNote("stats.acceptance \(percent(rate))") }
            }
            StatsCard("stats.ages", model.who, isEmpty: { !StatsBar.compares(ages($0)) && !StatsBar.compares(grades($0)) }, retry: retry) { who in
                let lists = [ages(who), grades(who)].filter(StatsBar.compares)
                ForEach(lists, id: \.first?.label) { BarRows(bars: $0, color: CourseType.art.color) }
                if lists.joined().contains(where: { $0.value == nil }) { StatsNote("stats.privacy") }
            }
            StatsCard("filter.gender", model.who, isEmpty: { genders($0).isEmpty }, retry: retry) { StatsRing(slices: genders($0)) }
            if !model.hidesDemand {
                StatsCard("stats.demand", model.demand, isEmpty: { !StatsBar.hasNumbers(branches($0)) }, retry: retry) { demand in
                    if let districts = demand.districts, !districts.isEmpty {
                        StatsNote(verbatim: districts.map(\.name).formatted(.list(type: .and).locale(.app)))
                    }
                    BarRows(bars: branches(demand), color: CourseType.education.color)
                    if let access = demand.accessibility, let count = access.searchesWithDisabilityFilter.shown, count > 0, let share = access.sharePercent {
                        StatsNote("stats.accessibility \(count.formatted(.number.locale(.app))) \(percent(share / 100))")
                    }
                }
            }
        }
        .bandHead { filters }
        .pageTitle("kurum.stats")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { StatsExportMenu(provider: provider, span: query.span) }
        }
        .task(id: LoadKey(query: query, reload: reload)) { await model.load(query, api: appModel.api, provider: provider.id) }
        .refreshable { await model.load(query, api: appModel.api, provider: provider.id) }
    }

    private func retry() { reload += 1 }

    /// The period and the course, at the left as the filters of every list.
    private var filters: some View {
        HStack(spacing: KursbulSpacing.s2) {
            Menu {
                Picker("stats.period", selection: $query.span) {
                    ForEach(StatsSpan.allCases) { Text($0.name).tag($0) }
                }
            } label: { pill(Text(query.span.name)) }
            Menu {
                Picker("students.course", selection: $query.courseId) {
                    Text("stats.allCourses").tag(UUID?.none)
                    ForEach(model.courses) { Text(verbatim: $0.name).tag(UUID?.some($0.id)) }
                }
            } label: { pill(model.courses.first { $0.id == query.courseId }.map { Text(verbatim: $0.name) } ?? Text("stats.allCourses")) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal)
    }

    private func pill(_ text: Text) -> some View {
        HStack(spacing: KursbulSpacing.s1) {
            text
            Image(systemName: "chevron.down").font(KursbulFont.label).accessibilityHidden(true)
        }
        .bandPill()
    }

    // MARK: What the cards show

    private var tiles: [StatsTiles.Tile] {
        var tiles: [StatsTiles.Tile] = []
        let applications = model.applications.value?.total
        if !model.hidesFunnel, let funnel = model.funnel.value {
            let now = funnel.total, before = funnel.previousTotal
            tiles.append(.init(kind: .impressions, count: now.impressions, change: .percent(now.impressions, before.impressions)))
            tiles.append(.init(kind: .pageViews, count: now.pageViews, change: .percent(now.pageViews, before.pageViews)))
            tiles.append(.init(kind: .applications, count: now.applications, change: .count(now.applications, before.applications)))
        } else if let applications {
            tiles.append(.init(kind: .applications, count: applications.applications, change: nil))
        }
        if let applications { tiles.append(.init(kind: .accepted, count: applications.acceptedEver, change: nil)) }
        return tiles
    }

    private func rows(_ overview: OverviewResponse) -> [StatsCourse] {
        StatsCourse.rows(funnel: model.hidesFunnel ? nil : model.funnel.value?.courses, overview: overview.courses ?? [])
    }

    private func ages(_ who: WhoApplies) -> [StatsBar] { StatsBar.buckets(who.ageDistribution) { String(localized: "stats.age \($0)") } }
    private func grades(_ who: WhoApplies) -> [StatsBar] { StatsBar.buckets(who.gradeDistribution) { String(localized: "stats.grade \($0)") } }

    /// Only when neither number is hidden.
    private func genders(_ who: WhoApplies) -> [StatsRing.Slice] {
        guard let female = who.genderSplit?.female.shown, let male = who.genderSplit?.male.shown, female + male > 0 else { return [] }
        return [.init(name: String(localized: "stats.female"), count: female, color: CourseType.education.color),
                .init(name: String(localized: "stats.male"), count: male, color: CourseType.craftsHobbies.color)].filter { $0.count > 0 }
    }

    private func branches(_ demand: DemandStats) -> [StatsBar] { demand.topBranches.map { StatsBar(id: $0.name, label: $0.name, value: $0.searches.shown) } }
}

private func percent(_ share: Double) -> String { share.formatted(.percent.locale(.app).precision(.fractionLength(0...1))) }

private extension StatsSpan {
    var name: LocalizedStringKey {
        switch self {
        case .week: "stats.span.7"
        case .month: "stats.span.30"
        case .quarter: "stats.span.90"
        case .year: "stats.span.365"
        }
    }
}

private extension StatsStep.Kind {
    var name: LocalizedStringKey {
        switch self {
        case .impressions: "stats.impressions"
        case .pageViews: "stats.pageViews"
        case .applications: "stats.applications"
        case .accepted: "stats.accepted"
        }
    }
}

private extension StatsStatus {
    var color: Color {
        switch status {
        case .submitted: CourseType.education.color
        case .inReview: CourseType.music.color
        case .tryoutPending: CourseType.craftsHobbies.color
        case .accepted: CourseType.sports.color
        case .rejected: CourseType.art.color
        default: KursbulColor.faint
        }
    }
}

// MARK: Pieces

private struct StatsCard<Value: Sendable, Content: View>: View {
    let title: LocalizedStringKey
    let state: ResourceState<Value>
    let isEmpty: (Value) -> Bool
    let retry: () -> Void
    @ViewBuilder let content: (Value) -> Content

    init(_ title: LocalizedStringKey, _ state: ResourceState<Value>, isEmpty: @escaping (Value) -> Bool, retry: @escaping () -> Void,
         @ViewBuilder content: @escaping (Value) -> Content) {
        self.title = title
        self.state = state
        self.isEmpty = isEmpty
        self.retry = retry
        self.content = content
    }

    var body: some View {
        KursbulSection(title) {
            switch state {
            case .loading: ProgressView().frame(maxWidth: .infinity)
            case .failed:
                Text("page.failed")
                Button("action.retry", action: retry)
            case .forbidden(let code): Text(forbiddenText(code)).foregroundStyle(KursbulColor.muted)
            case .loaded(let value):
                if isEmpty(value) {
                    Text("stats.notEnough").foregroundStyle(KursbulColor.muted)
                } else {
                    VStack(alignment: .leading, spacing: KursbulSpacing.s4) { content(value) }.padding(.vertical, KursbulSpacing.s2)
                }
            }
        }
    }
}

private struct StatsNote: View {
    private let text: Text

    init(_ key: LocalizedStringKey) { text = Text(key) }
    init(verbatim: String) { text = Text(verbatim: verbatim) }

    var body: some View { text.font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
}

private struct StatsTiles: View {
    struct Tile {
        let kind: StatsStep.Kind
        let count: Int
        let change: StatsChange?
    }

    let tiles: [Tile]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: KursbulSpacing.s3)], spacing: KursbulSpacing.s3) {
            ForEach(tiles, id: \.kind) { tile in
                VStack(alignment: .leading, spacing: 2) {
                    Text(tile.kind.name).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                    HStack(alignment: .firstTextBaseline, spacing: KursbulSpacing.s2) {
                        Text(tile.count.formatted(.number.locale(.app))).font(KursbulFont.title).foregroundStyle(KursbulColor.ink)
                        if let change = tile.change {
                            Text(verbatim: change.text).font(KursbulFont.smallStrong)
                                .foregroundStyle(change.isDown ? KursbulColor.error : KursbulColor.success)
                                .accessibilityLabel(Text("stats.change \(change.text)"))
                        }
                    }
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(KursbulSpacing.s4)
                .background(KursbulColor.surface, in: RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A round bar on a quiet track; the number is always written beside it.
private struct Track: View {
    let width: Double
    let color: Color

    var body: some View {
        Capsule().fill(KursbulColor.sunk)
            .overlay(alignment: .leading) {
                GeometryReader { box in
                    if width > 0 { Capsule().fill(color).frame(width: max(box.size.height * 2.4, box.size.width * width)) }
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)
    }
}

private struct FunnelSteps: View {
    let steps: [StatsStep]

    var body: some View {
        ForEach(steps) { step in
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                HStack {
                    Text(step.kind.name)
                    Spacer()
                    Text(step.count.formatted(.number.locale(.app))).font(KursbulFont.item)
                }
                Track(width: step.width, color: CourseType.education.color)
                if let rate = step.rate { StatsNote("stats.rate \(percent(rate))") }
            }
            .foregroundStyle(KursbulColor.ink)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct ApplicationsChart: View {
    let points: [FunnelStats.Point]
    let byMonth: Bool

    var body: some View {
        let last = points.last?.bucketStart
        Chart(points, id: \.bucketStart) { point in
            BarMark(x: .value("stats.weekly", name(point)), y: .value("stats.applications", point.numbers.applications), width: .ratio(0.6))
                .foregroundStyle(point.bucketStart == last ? CourseType.music.color : CourseType.education.color)
                .cornerRadius(4)
                .annotation(position: .top, spacing: 2) {
                    if point.numbers.applications > 0 {
                        Text(point.numbers.applications.formatted(.number.locale(.app))).font(KursbulFont.label).foregroundStyle(KursbulColor.ink)
                    }
                }
        }
        .chartXAxis {
            AxisMarks(values: labels) { _ in AxisValueLabel().font(KursbulFont.label).foregroundStyle(KursbulColor.muted) }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(KursbulColor.line)
                if let number = value.as(Double.self), number == number.rounded() {
                    AxisValueLabel().font(KursbulFont.label).foregroundStyle(KursbulColor.muted)
                }
            }
        }
        .frame(height: 200)
    }

    private func name(_ point: FunnelStats.Point) -> String {
        point.bucketStart.date.formatted(byMonth ? .dateTime.locale(.app).month(.abbreviated).year(.twoDigits) : .dateTime.locale(.app).day().month(.abbreviated))
    }

    /// At most five dates under the bars, the newest always.
    private var labels: [String] {
        let step = max(1, Int((Double(points.count) / 5).rounded(.up)))
        return points.enumerated().filter { (points.count - 1 - $0.offset) % step == 0 }.map { name($0.element) }
    }
}

private struct CourseBars: View {
    let rows: [StatsCourse]

    var body: some View {
        let views = rows.compactMap(\.views).max() ?? 0, applications = rows.map(\.applications).max() ?? 0
        ForEach(rows) { row in
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                Text(verbatim: row.name).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                if let count = row.views { line("stats.views", count, of: views, CourseType.education.color) }
                line("stats.applications", row.applications, of: applications, CourseType.music.color)
                HStack(spacing: KursbulSpacing.s4) {
                    if let rate = row.rate { StatsNote("stats.courseRate \(percent(rate))") }
                    if let accepted = row.accepted { StatsNote("stats.courseAccepted \(accepted)") }
                }
            }
            .accessibilityElement(children: .combine)
            if row.id != rows.last?.id { Divider() }
        }
    }

    private func line(_ title: LocalizedStringKey, _ count: Int, of most: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
            HStack {
                Text(title).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                Spacer()
                Text(count.formatted(.number.locale(.app))).font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.ink)
            }
            Track(width: StatsBar.width(count, of: most), color: color)
        }
    }
}

private struct BarRows: View {
    let bars: [StatsBar]
    let color: Color

    var body: some View {
        let most = bars.compactMap(\.value).max() ?? 0
        ForEach(bars) { bar in
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                HStack {
                    Text(verbatim: bar.label).foregroundStyle(KursbulColor.ink)
                    Spacer()
                    if let value = bar.value {
                        Text(value.formatted(.number.locale(.app))).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                    } else {
                        StatsNote("stats.notEnough")
                    }
                }
                if let value = bar.value { Track(width: StatsBar.width(value, of: most), color: color) }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// A ring with every slice named beside it.
private struct StatsRing: View {
    struct Slice: Identifiable {
        let name: String
        let count: Int
        let color: Color
        var id: String { name }
    }

    let slices: [Slice]

    var body: some View {
        let total = slices.reduce(0) { $0 + $1.count }
        HStack(spacing: KursbulSpacing.s4) {
            Chart(slices) { slice in
                SectorMark(angle: .value(slice.name, slice.count), innerRadius: .ratio(0.64), angularInset: slices.count > 1 ? 1.5 : 0)
                    .foregroundStyle(slice.color)
                    .cornerRadius(3)
            }
            .chartLegend(.hidden)
            .overlay { Text(total.formatted(.number.locale(.app))).font(KursbulFont.section).foregroundStyle(KursbulColor.ink) }
            .frame(width: 120, height: 120)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                ForEach(slices) { slice in
                    HStack(alignment: .firstTextBaseline, spacing: KursbulSpacing.s2) {
                        RoundedRectangle(cornerRadius: 3).fill(slice.color).frame(width: 12, height: 12).accessibilityHidden(true)
                        Text(verbatim: slice.name)
                        Spacer(minLength: 0)
                        Text(verbatim: "\(slice.count.formatted(.number.locale(.app))), \((Double(slice.count) / Double(total)).formatted(.percent.locale(.app).precision(.fractionLength(0))))")
                            .font(KursbulFont.smallStrong)
                            .fixedSize()
                    }
                    .font(KursbulFont.small)
                    .foregroundStyle(KursbulColor.ink)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// The period on the page as Excel, or the summary as PDF (doc 24; no personal data, so no KVKK step).
private struct StatsExportMenu: View {
    let provider: ProviderSummary
    let span: StatsSpan
    @Environment(AppModel.self) private var appModel
    @State private var file: URL?
    @State private var runner = ActionRunner()

    var body: some View {
        let api = appModel.api
        let p = provider.id
        let range = span.range(today: .todayInIstanbul())
        Menu {
            Button("export.stats") {
                Task { await runner.run { file = try await api.send(ProviderExportEndpoints.stats(providerId: p, from: range.from, to: range.to)).temporaryURL() } }
            }
            Button("export.summary") {
                Task { await runner.run { file = try await api.send(ProviderExportEndpoints.summary(providerId: p, from: range.from, to: range.to)).temporaryURL() } }
            }
        } label: {
            Label("export.title", systemImage: "square.and.arrow.down")
        }
        .disabled(runner.isBusy)
        // The numbers are about published courses.
        .offWhenNothing { try await api.send(ProviderPagesAPI.courseCounts(p)).byStatus["PUBLISHED", default: 0] > 0 }
        .shareFile($file)
        .actionAlert(runner)
    }
}
