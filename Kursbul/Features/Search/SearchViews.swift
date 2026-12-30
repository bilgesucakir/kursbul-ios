import KursbulKit
import MapKit
import SwiftUI

// Ara / Kurs ara (web `docs/tabs/course-search.md`, API doc 22): list and map, filters, the public course page
// and the public kurum page. Plain styling for now; the visual pass comes later.

/// What a signed-in person may do on the public pages: users save and apply, kurum accounts only look.
struct PublicActions: Equatable {
    var canSaveAndApply: Bool
    /// Signed out: save, apply and message are shown and ask to sign in; reporting is hidden.
    var isGuest = false
    /// Whether the save, apply and message buttons are shown at all.
    var showsUserActions: Bool { canSaveAndApply || isGuest }
}

private struct PublicActionsKey: EnvironmentKey {
    static let defaultValue = PublicActions(canSaveAndApply: false)
}

extension EnvironmentValues {
    var publicActions: PublicActions {
        get { self[PublicActionsKey.self] }
        set { self[PublicActionsKey.self] = newValue }
    }
}

/// The ids of the saved courses (the heart on every card), loaded once per tab.
@MainActor
@Observable
final class SavedCourses {
    private(set) var ids: Set<UUID> = []
    @ObservationIgnored private var loaded = false

    func loadIfNeeded(_ api: APIClient) async {
        guard !loaded, let account = try? await api.accountId(),
              let answer = try? await api.send(SavedCourseEndpoints.ids(accountId: account)) else { return }
        loaded = true
        ids = Set(answer.courseIds ?? [])
    }

    func toggle(_ courseId: UUID, api: APIClient) async throws {
        let account = try await api.accountId()
        if ids.contains(courseId) {
            _ = try await api.send(SavedCourseEndpoints.unsave(accountId: account, courseId: courseId))
            ids.remove(courseId)
        } else {
            _ = try await api.send(SavedCourseEndpoints.save(accountId: account, courseId: courseId))
            ids.insert(courseId)
        }
    }
}

struct SearchView: View {
    enum Mode: Hashable { case list, map }

    @Environment(AppModel.self) private var appModel
    @State private var request: CourseSearchRequest
    @State private var query = ""
    @State private var mode: Mode = .list
    @State private var showsFilters = false
    @State private var showsFinder = false
    @State private var token = 0
    /// How many courses fit; nil while it is not known.
    @State private var total: Int?

    init(request: CourseSearchRequest = CourseSearchRequest()) { _request = State(initialValue: request) }

    var body: some View {
        Group {
            switch mode {
            case .list: list
            case .map: CourseMapView(request: request)
            }
        }
        .bandHead { head }
        .navyBar()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showsFilters = true } label: { FilterSymbol(on: request.hasFilters) }
                    .accessibilityAddTraits(request.hasFilters ? .isSelected : [])
            }
            ToolbarItem(placement: .topBarLeading) { sortMenu }
        }
        .pageTitle("tab.search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(verbatim: String(localized: "search.prompt")))
        .onChange(of: request.types) { token += 1 }
        .onChange(of: request.sort) { token += 1 }
        .onSubmit(of: .search) {
            request.q = query.isEmpty ? nil : query
            token += 1
        }
        .onChange(of: query) { _, text in
            if text.isEmpty, request.q != nil { request.q = nil; token += 1 }
        }
        .sheet(isPresented: $showsFilters) {
            NavigationStack {
                SearchFiltersView(request: $request) { token += 1 }
            }
        }
        .sheet(isPresented: $showsFinder) {
            NavigationStack {
                CourseFinderView { found in
                    query = ""
                    mode = .list
                    request = found
                    token += 1
                }
            }
        }
    }

    /// On the navy: the course types, then Liste / Harita on its own line (owner).
    private var head: some View {
        VStack(spacing: KursbulSpacing.s3) {
            TypePills(selection: $request.types)
            if request.hasFilters { SearchTagsBar(request: $request) { token += 1 } }
            modePicker.padding(.horizontal)
        }
    }

    private var modePicker: some View {
        Picker("search.mode", selection: $mode) {
            Text("search.list").tag(Mode.list)
            Text("search.map").tag(Mode.map)
        }
        .pickerStyle(.segmented)
    }

    /// The map has no order.
    private var sortMenu: some View {
        Menu {
            Picker("filter.sort", selection: Binding(get: { request.effectiveSort }, set: { request.sort = $0 })) {
                ForEach(request.availableSorts, id: \.self) { Text(enumText($0)).tag($0) }
            }
        } label: {
            SortSymbol()
        }
        .tint(.white)
        .accessibilityValue(enumText(request.effectiveSort))
        .disabled(mode == .map)
    }

    private var list: some View {
        let api = appModel.api
        let current = request
        return List {
            if request.isUntouched { Section { FinderCard { showsFinder = true } } }
            Section {
                PagedRows(empty: "search.empty", action: emptyAction, fetch: { page in
                    let answer = try await api.send(PublicCourseEndpoints.search(request: current.forList(page: page)))
                    await show(total: answer.totalElements)
                    return answer
                }) { card in
                    NavigationLink { PublicCoursePage(courseId: card.id) } label: { CourseCardRow(card: card) }
                        .listRowBackground(KursbulColor.surface)
                        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                .id(token)
            } header: {
                if let total, total > 0 { Text("search.count \(total)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted).textCase(nil) }
            }
        }
        .onChange(of: token) { total = nil }
        .listStyle(.insetGrouped)
        .contentMargins(.top, KursbulSpacing.s4, for: .scrollContent)
        .bandFoot()
        .kursbulList()
        .refreshable { token += 1 }
    }

    private func show(total: Int) { self.total = total }

    /// Out of an empty list: first a wider distance, then everything off.
    private var emptyAction: (LocalizedStringKey, () -> Void)? {
        if let wider = request.widerRadius {
            return ("search.wider", { request.radiusKm = wider; token += 1 })
        }
        guard !request.isUntouched else { return nil }
        return ("search.clearAll", {
            query = ""
            request = CourseSearchRequest()
            token += 1
        })
    }
}

/// Saves a course, or takes it back. Only for users and guests.
struct HeartButton: View {
    let courseId: UUID
    @Environment(\.publicActions) private var actions
    @Environment(SavedCourses.self) private var saved: SavedCourses?
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()

    var body: some View {
        if let saved, actions.showsUserActions {
            let on = saved.ids.contains(courseId)
            Button {
                if actions.isGuest { appModel.askGuest(.save); return }
                Task { await runner.run { try await saved.toggle(courseId, api: appModel.api) } }
            } label: {
                Image(systemName: on ? "heart.fill" : "heart")
                    .font(.title3)
                    .foregroundStyle(on ? KursbulColor.saved : KursbulColor.muted)
                    .frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text(on ? "course.unsave" : "course.save"))
            .actionAlert(runner)
            .task { if actions.canSaveAndApply { await saved.loadIfNeeded(appModel.api) } }
        }
    }
}

struct CourseCardRow: View {
    let card: CourseCardResponse
    var showsHeart = true
    /// A list keeps room for its arrow at the right end.
    var inList = true

    var body: some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            LogoSquare(name: card.provider?.name ?? "", url: card.thumbnailUrl, color: (card.type ?? .unknown).color)
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                if let branch = branchText(card) { TintLabel(text: branch) }
                Text(card.name ?? "").font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                if let provider = card.provider?.name { fact(provider) }
                if let when = scheduleText(card.schedule) { Text(when).font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.ink) }
                fact([placeText(card), peopleText(card)].filter { !$0.isEmpty }.joined(separator: " · "))
                PriceLine(card: card, font: KursbulFont.item)
                if !card.acceptingApplications { Text("courses.notAccepting").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
            }
        }
        .padding(.vertical, KursbulSpacing.s1)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The first line leaves room for the heart in the corner, above the arrow of the row.
        .overlay(alignment: .topTrailing) { if showsHeart { HeartButton(courseId: card.id).offset(x: inList ? KursbulSpacing.s6 : KursbulSpacing.s2, y: -KursbulSpacing.s2) } }
    }

    @ViewBuilder
    private func fact(_ text: String) -> some View {
        if !text.isEmpty { Text(text).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
    }
}

/// The price now; with an İndirim the old one stands before it, struck through.
struct PriceLine: View {
    let card: CourseCardResponse
    let font: Font

    var body: some View {
        if card.free {
            TintLabel(text: priceText(card), fill: CourseType.sports.color, ink: KursbulColor.onType)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: KursbulSpacing.s2) {
                if card.hasActiveDiscount, card.discountedPriceAmount != nil, let old = card.priceAmount {
                    let money = cardMoney(old, card.currency)
                    Text(verbatim: money).strikethrough().font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                        .accessibilityLabel(Text("price.old \(money)"))
                }
                Text(priceText(card)).font(font).foregroundStyle(KursbulColor.ink)
            }
        }
    }
}

/// Whole amounts without kuruş on the card ("₺600"), owner 2026-12-13.
private func cardMoney(_ amount: Decimal, _ currency: String?) -> String {
    let whole = amount == amount.rounded(0)
    return amount.formatted(.currency(code: currency ?? "TRY").locale(.app).precision(.fractionLength(whole ? 0 : 2)))
}

private func branchText(_ card: CourseCardResponse) -> String? {
    card.branch.map(branchName) ?? card.customBranchName
}

private func placeText(_ card: CourseCardResponse) -> String {
    var parts = [card.districtName, card.cityName].compactMap { $0 }
    if card.online { parts.append(String(localized: "course.online")) }
    if let km = card.distanceKm { parts.append(String(localized: "course.distance \(NSDecimalNumber(decimal: km).doubleValue)")) }
    return parts.joined(separator: ", ")
}

private func peopleText(_ card: CourseCardResponse) -> String {
    var parts: [String] = []
    if let min = card.ageMin, let max = card.ageMax { parts.append(String(localized: "course.ages \(min) \(max)")) }
    if let format = card.lessonFormat { parts.append(enumText(format)) }
    return parts.joined(separator: ", ")
}

/// "Pzt, Çar 17:00": days that start at the same time share it. Day 1 is Monday.
func scheduleText(_ slots: [ScheduleSlotResponse]?) -> String? {
    guard let slots, !slots.isEmpty else { return nil }
    let names = Calendar.app.shortWeekdaySymbols
    var times: [String] = []
    var days: [String: [Int]] = [:]
    for slot in slots.sorted(by: { ($0.dayOfWeek, $0.startTime ?? "") < ($1.dayOfWeek, $1.startTime ?? "") }) {
        let time = String((slot.startTime ?? "").prefix(5))
        if days[time] == nil { times.append(time) }
        if days[time]?.contains(slot.dayOfWeek) != true { days[time, default: []].append(slot.dayOfWeek) }
    }
    return times.map { time in
        ((days[time] ?? []).map { names[$0 % 7] }.joined(separator: ", ") + " " + time).trimmingCharacters(in: .whitespaces)
    }.joined(separator: ", ")
}

func courseFacts(_ card: CourseCardResponse) -> String {
    var parts: [String] = []
    if let branch = card.branch { parts.append(branchName(branch)) } else if let custom = card.customBranchName { parts.append(custom) }
    if card.online { parts.append(String(localized: "course.online")) }
    let place = [card.districtName, card.cityName].compactMap { $0 }.joined(separator: ", ")
    if !place.isEmpty { parts.append(place) }
    if let min = card.ageMin, let max = card.ageMax { parts.append(String(localized: "course.ages \(min) \(max)")) }
    if let km = card.distanceKm { parts.append(String(localized: "course.distance \(NSDecimalNumber(decimal: km).doubleValue)")) }
    return parts.joined(separator: " · ")
}

func priceText(_ card: CourseCardResponse) -> String {
    if card.free { return String(localized: "courses.free") }
    let amount = card.hasActiveDiscount ? card.discountedPriceAmount ?? card.priceAmount : card.priceAmount
    guard let amount else { return "" }
    let money = cardMoney(amount, card.currency)
    switch card.billingPeriod {
    case .perSession: return String(localized: "price.perSession \(money)")
    case .monthly: return String(localized: "price.monthly \(money)")
    case .yearly: return String(localized: "price.yearly \(money)")
    case .perTerm: return String(localized: "price.perTerm \(money)")
    // A one-time price has no unit to put after a slash.
    case let period?: return "\(money) · \(enumText(period))"
    case nil: return money
    }
}

func branchName(_ ref: NamedRefResponse) -> String {
    (Locale.app.isTurkish ? ref.nameTr : ref.nameEn) ?? ref.nameTr ?? ""
}

// MARK: Map

struct CourseMapView: View {
    let request: CourseSearchRequest
    @Environment(AppModel.self) private var appModel
    @State private var position: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 41.015, longitude: 28.979),
        span: MKCoordinateSpan(latitudeDelta: 0.4, longitudeDelta: 0.4)))
    @State private var region: MKCoordinateRegion?
    @State private var pins: [CourseMapResponsePin] = []
    /// In a wide view: how many courses are where, instead of the pins.
    @State private var clusters: [CourseMapClustersResponseCluster] = []
    @State private var truncated = false
    /// Without a place the map opens where the courses are.
    @State private var opened = false
    @State private var selected: PinSelection?
    @State private var isLocating = false
    @State private var placeNote: LocalizedStringKey?

    /// The courses of the pins on screen, each once.
    private var courses: [CourseMapResponseMapCourse] {
        var seen: Set<UUID> = []
        return pins.flatMap { $0.courses ?? [] }.filter { seen.insert($0.id).inserted }
    }

    /// One line over the map at a time: what went wrong comes first.
    private var note: LocalizedStringKey? {
        if isLocating { return "place.locating" }
        if let placeNote { return placeNote }
        if request.onlineOnly { return "map.onlineNote" }
        return truncated ? "map.truncated" : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            map
            if !courses.isEmpty {
                KursbulList {
                    KursbulSection("map.courses", isFirst: true) { ForEach(courses) { courseRow($0) } }
                }
                .containerRelativeFrame(.vertical) { height, _ in height * 0.4 }
            }
        }
    }

    private func courseRow(_ course: CourseMapResponseMapCourse) -> some View {
        NavigationLink { PublicCoursePage(courseId: course.id) } label: {
            HStack(spacing: KursbulSpacing.s3) {
                LogoSquare(name: course.providerName ?? course.name ?? "", url: course.thumbnailUrl, color: (course.type ?? .unknown).color)
                TitledRow(course.name ?? "", course.providerName)
            }
        }
    }

    /// Moves the map to the person; the search stays as it is.
    private func findMe() async {
        guard !isLocating else { return }
        isLocating = true
        placeNote = nil
        let answer = await DeviceLocation.shared.current()
        isLocating = false
        placeNote = answer.note
        if case .found(let latitude, let longitude) = answer {
            withAnimation {
                position = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                                                      span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)))
            }
        }
    }

    private var locateButton: some View {
        Button { Task { await findMe() } } label: {
            Image(systemName: "location")
                .font(.body.bold())
                .foregroundStyle(KursbulColor.primary)
                .frame(width: KursbulSpacing.tapTarget, height: KursbulSpacing.tapTarget)
                .background(KursbulColor.surface, in: Circle())
                .overlay(Circle().strokeBorder(KursbulColor.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .padding(KursbulSpacing.s4)
        .disabled(isLocating)
        .accessibilityLabel(Text("map.myLocation"))
    }

    private var map: some View {
        Map(position: $position) {
            // Drawn by the system once the permission is there; it asks for nothing.
            UserAnnotation()
            ForEach(Array(clusters.enumerated()), id: \.offset) { _, cluster in
                Annotation("", coordinate: CLLocationCoordinate2D(latitude: cluster.lat, longitude: cluster.lng)) {
                    Button { withAnimation { position = .region(MapArea.region(of: cluster)) } } label: {
                        bubble(cluster.courseCount, size: KursbulSpacing.logo)
                    }
                    .accessibilityLabel(Text("map.pin \(cluster.courseCount)"))
                    .accessibilityHint(Text("map.cluster.hint"))
                }
            }
            ForEach(Array(pins.enumerated()), id: \.offset) { index, pin in
                Annotation("", coordinate: CLLocationCoordinate2D(latitude: pin.lat, longitude: pin.lng)) {
                    Button { selected = PinSelection(id: index, pin: pin) } label: {
                        bubble(pin.courseCount, size: KursbulSpacing.tapTarget)
                    }
                    .accessibilityLabel(Text("map.pin \(pin.courseCount)"))
                }
            }
        }
        .onMapCameraChange(frequency: .onEnd) { context in region = context.region }
        // "Konumumu kullan": the map opens there.
        .onChange(of: request.lat, initial: true) {
            guard let lat = request.lat, let lng = request.lng else { return }
            position = .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: NSDecimalNumber(decimal: lat).doubleValue, longitude: NSDecimalNumber(decimal: lng).doubleValue),
                span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2)))
        }
        .task(id: [request.cityId, request.districtId]) { await showPlace() }
        .task(id: RegionKey(region: region, request: request)) { await load() }
        .overlay(alignment: .top) {
            if let note {
                Text(note).font(KursbulFont.small).multilineTextAlignment(.center)
                    .padding(.horizontal, KursbulSpacing.s3).padding(.vertical, KursbulSpacing.s2)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: KursbulSpacing.radius, style: .continuous))
                    .padding(KursbulSpacing.s2)
            }
        }
        .overlay(alignment: .bottomTrailing) { locateButton }
        .sheet(item: $selected) { selection in
            NavigationStack {
                KursbulList {
                    ForEach(selection.pin.courses ?? []) { courseRow($0) }
                }
                .pageTitle("map.courses")
                .toolbar { CloseToolbarItem() }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func bubble(_ count: Int, size: CGFloat) -> some View {
        Text("\(count)")
            .font(KursbulFont.smallStrong)
            .foregroundStyle(KursbulColor.onPrimary)
            .frame(minWidth: size, minHeight: size)
            .background(KursbulColor.action, in: Circle())
            .overlay(Circle().strokeBorder(KursbulColor.surface, lineWidth: 2))
    }

    /// The chosen city or district; without any place, all the courses there are.
    private func showPlace() async {
        if let city = request.cityId {
            guard let districts = try? await appModel.api.send(ReferenceDataEndpoints.districts(cityId: city)),
                  let target = MapArea.region(of: districts, districtId: request.districtId) else { return }
            position = .region(target)
        } else if !request.hasPoint, !opened {
            guard let all = try? await appModel.api.send(PublicCourseEndpoints.mapClusters(request: request.forMap, zoom: ClusterZoomRequest(zoom: 5))),
                  let target = MapArea.region(around: all.clusters ?? []) else { return }
            position = .region(target)
        }
        opened = true
    }

    private func load() async {
        guard let region else { return }
        let bounds = MapArea.bounds(of: region)
        if MapArea.isTooWide(region) {
            guard let answer = try? await appModel.api.send(PublicCourseEndpoints.mapClusters(
                request: request.forMap, bounds: bounds, zoom: ClusterZoomRequest(zoom: MapArea.zoom(of: region)))) else { return }
            clusters = answer.clusters ?? []
            pins = []
            truncated = answer.truncated
        } else {
            guard let answer = try? await appModel.api.send(PublicCourseEndpoints.map(request: request.forMap, bounds: bounds)) else { return }
            pins = answer.pins ?? []
            clusters = []
            truncated = answer.truncated
        }
    }
}

private struct RegionKey: Equatable {
    let region: MKCoordinateRegion?
    let request: CourseSearchRequest

    static func == (a: RegionKey, b: RegionKey) -> Bool {
        a.request == b.request && a.region?.center.latitude == b.region?.center.latitude
            && a.region?.center.longitude == b.region?.center.longitude
            && a.region?.span.latitudeDelta == b.region?.span.latitudeDelta
    }
}

private struct PinSelection: Identifiable {
    let id: Int
    let pin: CourseMapResponsePin
}

// MARK: Course page

struct PublicCoursePage: View {
    let courseId: UUID
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let api = appModel.api
        let id = courseId
        LoadingView(fetch: { try await api.send(PublicCourseEndpoints.get(courseId: id)) }) { course, _ in
            PublicCourseContent(courseId: id, course: course)
        }
    }
}

private struct PublicCourseContent: View {
    let courseId: UUID
    let course: PublicCourseResponse
    @Environment(\.publicActions) private var actions
    @Environment(AppModel.self) private var appModel
    @Environment(\.openURL) private var openURL
    @State private var applying = false
    @State private var messaging = false

    var body: some View {
        let card = course.card
        KursbulList {
            if let photos = course.photos, !photos.isEmpty { Section { PhotoStrip(photos: photos) } }
            Section {
                if let card { head(card) }
                if let provider = card?.provider {
                    NavigationLink { PublicProviderPage(providerId: provider.id) } label: {
                        Text(provider.name ?? "").font(KursbulFont.item).foregroundStyle(KursbulColor.primary)
                    }
                }
            }
            if actions.showsUserActions {
                Section {
                    // Başvur stands at the bottom of the screen the whole time.
                    if card?.acceptingApplications != true { Text("courses.notAccepting").foregroundStyle(KursbulColor.muted) }
                    MessageButton {
                        if actions.isGuest { appModel.askGuest(.message) } else { messaging = true }
                    }
                }
            }
            if hasPriceDetails { KursbulSection("course.price") {
                if let notes = course.priceNotes { Text(notes) }
                if course.hasOtherFees { LabeledText(label: "course.otherFees", text: course.otherFees?.joined(separator: "\n")) }
                if let ends = card?.discountEndsAt, card?.hasActiveDiscount == true { InfoRow(label: "course.discountEnds", value: dayText(ends)) }
            } }
            if let schedule = card?.schedule, !schedule.isEmpty {
                KursbulSection("course.schedule") {
                    ForEach(Array(schedule.enumerated()), id: \.offset) { _, slot in
                        ValueRow(verbatim: Calendar.app.weekdaySymbols[slot.dayOfWeek % 7],
                                 value: "\((slot.startTime ?? "").prefix(5)) – \((slot.endTime ?? "").prefix(5))")
                    }
                }
            }
            if let text = course.description, !text.isEmpty { KursbulSection("course.about") { Text(text) } }
            KursbulSection("course.details") {
                InfoRow(label: "course.level", value: enumText(card?.level))
                InfoRow(label: "course.gender", value: enumText(card?.gender))
                InfoRow(label: "course.period", value: enumText(card?.periodType))
                InfoRow(label: "course.start", value: dayText(card?.startDate))
                InfoRow(label: "course.end", value: dayText(card?.endDate))
                InfoRow(label: "course.capacity", value: card?.capacity.map(String.init))
                InfoRow(label: "course.instructorCount", value: course.instructorCount.map(String.init))
                InfoRow(label: "course.instructors", value: course.instructorNames)
                if card?.badges?.tryoutRequired == true { Text("course.tryoutRequired") }
                if card?.badges?.freeTrial == true { Text("course.freeTrial") }
            }
            EquipmentSection(course: course)
            AccessSection(course: course)
            HealthSection(course: course)
            if let venue = card?.exactVenue {
                Section {
                    InfoRow(label: "course.venueName", value: venue.label)
                    InfoRow(label: "course.address", value: venue.addressLine)
                    if let point = VenuePoint(venue, name: card?.name) {
                        VenueMap(points: [point])
                        Button("map.directions", systemImage: "arrow.triangle.turn.up.right.circle") { point.openInMaps() }.compactRow()
                    }
                    ForEach(Array((course.transitStops ?? []).enumerated()), id: \.offset) { _, stop in TransitRow(stop: stop) }
                } header: { SectionHeading("course.venue") } footer: { TransitCredit(isShown: course.transitStops?.isEmpty == false) }
            }
            if let photos = course.venuePhotos, !photos.isEmpty { KursbulSection("course.venuePhotos") { PhotoStrip(photos: photos) } }
            if let contact = course.providerContact {
                KursbulSection("course.contact") {
                    if let phone = contact.phone, let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") {
                        Button(phone) { track(.phone); openURL(url) }
                    }
                    if let email = contact.email, let url = URL(string: "mailto:\(email)") {
                        Button(email) { track(.email); openURL(url) }
                    }
                }
            }
            if !actions.isGuest {
                Section { ReportButton(targetType: .course, targetId: courseId) }
            }
        }
        .bottomAction("course.apply", isShown: actions.showsUserActions && card?.acceptingApplications == true) {
            if actions.isGuest { appModel.askGuest(.apply); return }
            Task { _ = try? await appModel.api.send(TrackingEndpoints.applyStart(courseId: courseId)) }
            applying = true
        }
        .sharesPage(WebPages.course(courseId), name: card?.name)
        .pageTitle("students.course")
        .sheet(isPresented: $applying) {
            NavigationStack {
                ApplicationFormView(courseId: courseId, courseName: card?.name ?? "", course: ApplyCourse(course))
            }
        }
        .sheet(isPresented: $messaging) {
            if let provider = card?.provider {
                NavigationStack { StartConversationView(providerId: provider.id, providerName: provider.name, courseId: courseId, courseName: card?.name) }
            }
        }
    }

    private func head(_ card: CourseCardResponse) -> some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            LogoSquare(name: card.provider?.name ?? "", url: card.thumbnailUrl, color: (card.type ?? .unknown).color)
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                if let branch = branchText(card) { TintLabel(text: branch) }
                Text(card.name ?? "").font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                Text([placeText(card), peopleText(card)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                PriceLine(card: card, font: KursbulFont.section)
                // Other payment plans, put side by side with monthly prices.
                if !card.free, let monthly = card.monthlyPrice, card.billingPeriod != .monthly {
                    Text("price.monthlyEquivalent \(cardMoney(monthly, card.currency))").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
            }
            Spacer(minLength: 0)
            HeartButton(courseId: courseId)
        }
        .padding(.vertical, KursbulSpacing.s1)
    }

    /// Only when there is more to say than the price in the head.
    private var hasPriceDetails: Bool {
        course.priceNotes != nil || !(course.otherFees ?? []).isEmpty || (course.card?.hasActiveDiscount == true && course.card?.discountEndsAt != nil)
    }

    private func track(_ kind: ContactKind) {
        let api = appModel.api
        let id = courseId
        Task { _ = try? await api.send(TrackingEndpoints.contactTap(courseId: id, ContactTapRequest(kind: kind))) }
    }
}

// MARK: Kurum page

struct PublicProviderPage: View {
    let providerId: UUID
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let api = appModel.api
        let id = providerId
        LoadingView(fetch: { try await api.send(PublicProviderEndpoints.get(providerId: id)) }) { provider, _ in
            PublicProviderContent(provider: provider)
        }
    }
}

private struct PublicProviderContent: View {
    let provider: PublicProviderResponse
    @Environment(\.publicActions) private var actions
    @Environment(AppModel.self) private var appModel
    private static let coursesAtOnce = 10
    @State private var messaging = false
    @State private var shownCourses = coursesAtOnce

    private var social: [SocialLink] { SocialLink.links(provider.socialLinks) }

    private var hasDetails: Bool {
        provider.activitiesText?.isEmpty == false || (provider.ageMin != nil && provider.ageMax != nil) || provider.activeAthleteCount != nil
    }

    private var hasContact: Bool {
        provider.contact?.phone != nil || provider.contact?.email != nil || safeURL(provider.website) != nil || !social.isEmpty
    }

    var body: some View {
        KursbulList {
            Section {
                HStack(spacing: KursbulSpacing.s3) {
                    LogoSquare(name: provider.name ?? "", url: provider.logo?.urls?.small, color: kurumColor(provider.id))
                    VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                        Text(provider.name ?? "").font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                        Text(enumText(provider.providerType)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                    }
                }
                .padding(.vertical, KursbulSpacing.s1)
                if actions.showsUserActions {
                    MessageButton { if actions.isGuest { appModel.askGuest(.message) } else { messaging = true } }
                }
            }
            if let text = provider.description, !text.isEmpty { KursbulSection("provider.about") { Text(text) } }
            if hasDetails {
                KursbulSection("provider.details") {
                    InfoRow(label: "provider.activities", value: provider.activitiesText)
                    if let min = provider.ageMin, let max = provider.ageMax { InfoRow(label: "provider.ages", value: "\(min)–\(max)") }
                    InfoRow(label: "provider.athletes", value: provider.activeAthleteCount.map(String.init))
                }
            }
            if provider.workingHours != nil || provider.workingHoursText?.isEmpty == false {
                KursbulSection("info.hours") { WorkingHoursRows(hours: provider.workingHours, note: provider.workingHoursText) }
            }
            if hasContact {
                KursbulSection("course.contact") {
                    if let phone = provider.contact?.phone, let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") {
                        ContactLink(label: "provider.phone", value: phone, url: url)
                    }
                    if let email = provider.contact?.email, let url = URL(string: "mailto:\(email)") {
                        ContactLink(label: "provider.email", value: email, url: url)
                    }
                    if let url = safeURL(provider.website) { ContactLink(label: "provider.website", value: url.host() ?? "", url: url) }
                    ForEach(social) { ContactLink(verbatim: $0.name, value: $0.handle, url: $0.url) }
                }
            }
            if provider.worksWithDisabilities == true {
                KursbulSection("course.accessibility") {
                    InfoRow(label: "provider.approach", value: enumText(provider.disabilityApproach))
                    ForEach(provider.disabilityTypes ?? [], id: \.self) { Text(enumText($0)) }
                    if let text = provider.staffExperienceText { Text(text) }
                }
            }
            if let venues = provider.venues, !venues.isEmpty {
                let points = venues.compactMap { VenuePoint($0.exact, name: provider.name) }
                Section {
                    if !points.isEmpty { VenueMap(points: points) }
                    ForEach(Array(venues.enumerated()), id: \.offset) { _, venue in
                        VenueRow(venue: venue, point: VenuePoint(venue.exact, name: provider.name))
                    }
                } header: { SectionHeading("provider.venues") } footer: {
                    TransitCredit(isShown: venues.contains { $0.transitStops?.isEmpty == false })
                }
            }
            if let areas = provider.serviceAreas, !areas.isEmpty {
                KursbulSection("provider.serviceAreas") {
                    ForEach(Array(areas.enumerated()), id: \.offset) { _, area in Text(area.line) }
                }
            }
            KursbulSection("provider.courses \(provider.publishedCourseCount)") {
                let courses = provider.courses ?? []
                ForEach(courses.prefix(shownCourses)) { card in
                    NavigationLink { PublicCoursePage(courseId: card.id) } label: { CourseCardRow(card: card) }
                }
                if courses.count > shownCourses {
                    Button("courses.showMore") { shownCourses += Self.coursesAtOnce }.compactRow()
                } else if provider.publishedCourseCount > courses.count {
                    // The API sends the first 50.
                    Text("provider.firstOnly \(courses.count)").font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                }
            }
            if !actions.isGuest {
                Section { ReportButton(targetType: .provider, targetId: provider.id) }
            }
        }
        .sharesPage(WebPages.provider(provider.id), name: provider.name)
        .pageTitle("panel.pages.kurum")
        .sheet(isPresented: $messaging) {
            NavigationStack { StartConversationView(providerId: provider.id, providerName: provider.name, courseId: nil, courseName: nil) }
        }
    }
}

// MARK: Kaydettiklerim

struct SavedCoursesView: View {
    @Environment(\.openSearch) private var openSearch
    @Environment(AppModel.self) fileprivate var appModel
    @Environment(SavedCourses.self) fileprivate var saved
    @State private var token = 0
    /// Taken away on this page: hidden at once, and one tap brings the last one back.
    @State fileprivate var removed: [CourseCardResponse] = []
    @State fileprivate var runner = ActionRunner()

    var body: some View {
        let api = appModel.api
        KursbulList {
            IndexedPagedRows(empty: "saved.empty", action: openSearch.map { ("apps.find", $0) }, fetch: { page in
                let id = try await api.accountId()
                return try await api.send(SavedCourseEndpoints.list(accountId: id, page: page, size: 20))
            }) { item in
                if let card = item.card, !removed.contains(where: { $0.id == card.id }) {
                    NavigationLink { PublicCoursePage(courseId: card.id) } label: { CourseCardRow(card: card) }
                        .onChange(of: saved.ids.contains(card.id)) { was, now in if was, !now { removed.append(card) } }
                }
            }
            .id(token)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { undoBar }
        .actionAlert(runner)
        .pageTitle("profile.saved")
        .refreshable { token += 1 }
        .onChange(of: token) { removed = [] }
        .reloadOnReturn($token)
    }
}

private extension SavedCoursesView {
    @ViewBuilder var undoBar: some View {
        if let last = removed.last {
            HStack {
                Text("saved.removed \(last.name ?? "")").font(KursbulFont.small).foregroundStyle(KursbulColor.ink)
                Spacer(minLength: KursbulSpacing.s2)
                Button("saved.undo") {
                    Task {
                        if await runner.run({ if !saved.ids.contains(last.id) { try await saved.toggle(last.id, api: appModel.api) } }) {
                            removed.removeAll { $0.id == last.id }
                        }
                    }
                }
                .font(KursbulFont.button)
                .frame(minHeight: KursbulSpacing.tapTarget)
                .disabled(runner.isBusy)
            }
            .padding(.horizontal)
            .padding(.vertical, KursbulSpacing.s2)
            .background(KursbulColor.surface)
        }
    }
}

private extension View {
    /// The phone's own share sheet with the address of the page (owner 2026-12-28).
    func sharesPage(_ url: URL?, name: String?) -> some View {
        toolbar {
            if let url {
                ToolbarItem(placement: .primaryAction) { ShareLink(item: url, subject: Text(verbatim: name ?? ""), message: Text(verbatim: name ?? "")) }
            }
        }
    }
}

/// Şikayet et (API doc 21): asks for a reason and reports one target. Every verified account may, a kurum account too.
private struct ReportForm: View {
    let targetType: ReportTargetType
    let targetId: UUID
    private static let limit = 500
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var runner = ActionRunner()
    @State private var sent = false

    private var trimmed: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        KursbulForm {
            VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
                TextField("report.reason", text: $reason, axis: .vertical).lineLimit(4...10)
                CharactersLeft(text: reason, limit: Self.limit)
            }
            FilledButton("action.send", isBusy: runner.isBusy) {
                Task {
                    sent = await runner.run {
                        let id = try await appModel.api.accountId()
                        _ = try await appModel.api.send(AccountReportEndpoints.create(
                            accountId: id, CreateReportRequest(targetType: targetType, targetId: targetId, reason: trimmed)))
                    }
                }
            }
            .disabled(trimmed.isEmpty || reason.count > Self.limit)
        }
        .pageTitle("report.title")
        .toolbar { CloseToolbarItem() }
        .actionAlert(runner)
        .alert("report.sent", isPresented: $sent) { Button("action.ok") { dismiss() } }
    }
}

private struct ReportTarget: Identifiable {
    let id: UUID
}

extension View {
    /// `target` nil hides it.
    func reportSheet(_ target: Binding<UUID?>, type: ReportTargetType) -> some View {
        sheet(item: Binding(get: { target.wrappedValue.map(ReportTarget.init) }, set: { if $0 == nil { target.wrappedValue = nil } })) { item in
            NavigationStack { ReportForm(targetType: type, targetId: item.id) }.presentationDetents([.medium, .large])
        }
    }
}

struct ReportButton: View {
    let targetType: ReportTargetType
    let targetId: UUID
    @State private var target: UUID?

    var body: some View {
        Button("report.action", role: .destructive) { target = targetId }
            .compactRow()
            .reportSheet($target, type: targetType)
    }
}

extension Decimal {
    func rounded(_ scale: Int) -> Decimal {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }
}
