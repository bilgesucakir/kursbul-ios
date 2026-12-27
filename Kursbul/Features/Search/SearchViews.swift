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
    @State private var request = CourseSearchRequest()
    @State private var query = ""
    @State private var mode: Mode = .list
    @State private var showsFilters = false
    @State private var token = 0

    var body: some View {
        Group {
            switch mode {
            case .list: list
            case .map: CourseMapView(request: request)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { head }
        .navyBar()
        .navigationTitle("tab.search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("search.prompt"))
        .onChange(of: request.types) { token += 1 }
        .onSubmit(of: .search) {
            request.q = query.isEmpty ? nil : query
            token += 1
        }
        .onChange(of: query) { _, text in
            if text.isEmpty, request.q != nil { request.q = nil; token += 1 }
        }
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                NavigationLink { ProviderSearchView() } label: { Label("search.providers", systemImage: "building.2") }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showsFilters = true } label: {
                    Label("search.filters", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
        }
        .sheet(isPresented: $showsFilters) {
            NavigationStack {
                SearchFiltersView(request: $request) { token += 1 }
            }
        }
    }

    /// Under the navigation bar, on the same navy: the course types, then Liste / Harita.
    private var head: some View {
        VStack(spacing: KursbulSpacing.s3) {
            TypePills(selection: $request.types)
            Picker("search.mode", selection: $mode) {
                Text("search.list").tag(Mode.list)
                Text("search.map").tag(Mode.map)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
        }
        .padding(.vertical, KursbulSpacing.s3)
        .background(KursbulColor.band)
        .environment(\.colorScheme, .dark)
    }

    private var list: some View {
        let api = appModel.api
        let current = request
        return List {
            PagedRows(fetch: { page in
                var paged = current
                // Doc 18: relevance needs text (SORT_NEEDS_QUERY), distance needs a place (SORT_NEEDS_LOCATION).
                if paged.sort == .relevance, (paged.q ?? "").trimmingCharacters(in: .whitespaces).isEmpty { paged.sort = nil }
                if paged.sort == .distance, paged.lat == nil { paged.sort = nil }
                paged.page = page
                paged.size = 20
                return try await api.send(PublicCourseEndpoints.search(request: paged))
            }) { card in
                NavigationLink { PublicCoursePage(courseId: card.id) } label: { CourseCardRow(card: card) }
                    .listRowBackground(KursbulColor.surface)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            }
            .id(token)
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, KursbulSpacing.s4, for: .scrollContent)
        .kursbulList()
        .refreshable { token += 1 }
    }
}

struct CourseCardRow: View {
    let card: CourseCardResponse
    @Environment(\.publicActions) private var actions
    @Environment(SavedCourses.self) private var saved
    @Environment(AppModel.self) private var appModel
    @State private var runner = ActionRunner()

    var body: some View {
        HStack(alignment: .top, spacing: KursbulSpacing.s3) {
            LogoSquare(name: card.provider?.name ?? "", url: card.thumbnailUrl, color: (card.type ?? .unknown).color)
            VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                if let branch = branchText(card) { TintLabel(text: branch) }
                Text(card.name ?? "").font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                if let provider = card.provider?.name { fact(provider) }
                if let when = scheduleText(card.schedule) { Text(when).font(KursbulFont.smallStrong).foregroundStyle(KursbulColor.ink) }
                fact([placeText(card), peopleText(card)].filter { !$0.isEmpty }.joined(separator: " · "))
                HStack {
                    if card.free {
                        TintLabel(text: priceText(card), fill: CourseType.sports.color, ink: KursbulColor.onType)
                    } else {
                        Text(priceText(card)).font(KursbulFont.item).foregroundStyle(KursbulColor.ink)
                    }
                    Spacer(minLength: 0)
                    heart
                }
                if !card.acceptingApplications { Text("courses.notAccepting").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
            }
        }
        .padding(.vertical, KursbulSpacing.s1)
        .actionAlert(runner)
        .task { if actions.canSaveAndApply { await saved.loadIfNeeded(appModel.api) } }
    }

    @ViewBuilder
    private var heart: some View {
        if actions.showsUserActions {
            Button {
                if actions.isGuest { appModel.askGuest(.save); return }
                Task { await runner.run { try await saved.toggle(card.id, api: appModel.api) } }
            } label: {
                Image(systemName: saved.ids.contains(card.id) ? "heart.fill" : "heart")
                    .foregroundStyle(saved.ids.contains(card.id) ? KursbulColor.saved : KursbulColor.muted)
                    .frame(minWidth: KursbulSpacing.tapTarget, minHeight: KursbulSpacing.tapTarget)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text(saved.ids.contains(card.id) ? "course.unsave" : "course.save"))
        }
    }

    @ViewBuilder
    private func fact(_ text: String) -> some View {
        if !text.isEmpty { Text(text).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
    }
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
    let names = Calendar.current.shortWeekdaySymbols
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
    // Whole amounts without kuruş on the card ("₺600"), owner 2026-12-13.
    let whole = amount == amount.rounded(0)
    let money = amount.formatted(.currency(code: card.currency ?? "TRY").locale(Locale.current).precision(.fractionLength(whole ? 0 : 2)))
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
    (Locale.current.language.languageCode?.identifier == "tr" ? ref.nameTr : ref.nameEn) ?? ref.nameTr ?? ""
}

// MARK: Filters

struct SearchFiltersView: View {
    @Binding var request: CourseSearchRequest
    let apply: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CourseSearchRequest()
    @State private var cities: [City] = []
    @State private var districts: [DistrictResponse] = []
    @Environment(AppModel.self) private var appModel

    var body: some View {
        KursbulForm {
            Section {
                MultiChoiceRow(title: "filter.type", options: knownCases(CourseType.self), name: enumText, selection: $draft.types)
                MultiChoiceRow(title: "filter.format", options: knownCases(LessonFormat.self), name: enumText, selection: $draft.lessonFormat)
                MultiChoiceRow(title: "filter.days", options: Array(1...7), name: { Calendar.current.weekdaySymbols[$0 % 7] }, selection: $draft.days)
            }
            KursbulSection("filter.who") {
                LabeledField("filter.age") { TextField("", text: $draft.age.asText).keyboardType(.numberPad) }
                LabeledField("filter.grade") { TextField("", text: $draft.grade.asText).keyboardType(.numberPad) }
                OptionalEnumPicker(title: "filter.gender", selection: $draft.gender)
            }
            KursbulSection("filter.where") {
                Picker("filter.city", selection: $draft.cityId) {
                    Text("common.any").tag(Int?.none)
                    ForEach(cities) { Text($0.name).tag(Int?.some($0.id)) }
                }
                if draft.cityId != nil {
                    Picker("filter.district", selection: $draft.districtId) {
                        Text("common.any").tag(Int?.none)
                        ForEach(districts, id: \.id) { Text($0.name ?? "").tag($0.id) }
                    }
                }
                Toggle("filter.online", isOn: $draft.includeOnline.orFalse)
            }
            KursbulSection("filter.price") {
                Toggle("filter.free", isOn: $draft.free.orFalse)
                Toggle("filter.discounted", isOn: $draft.discounted.orFalse)
                LabeledField("filter.minPrice") { TextField("", text: $draft.minPrice.asText).keyboardType(.decimalPad) }
                LabeledField("filter.maxPrice") { TextField("", text: $draft.maxPrice.asText).keyboardType(.decimalPad) }
            }
            KursbulSection("filter.more") {
                Toggle("filter.accepting", isOn: $draft.acceptingApplications.orFalse)
                Toggle("filter.freeTrial", isOn: $draft.freeTrial.orFalse)
                Toggle("filter.para", isOn: $draft.para.orFalse)
                Toggle("filter.openToDisabilities", isOn: $draft.openToDisabilities.orFalse)
                Toggle("filter.wheelchair", isOn: $draft.wheelchairAccessible.orFalse)
                Toggle("filter.noExtraFees", isOn: $draft.noExtraFees.orFalse)
            }
            Section { OptionalEnumPicker(title: "filter.sort", selection: $draft.sort) }
            Section {
                Button("filter.clear") { draft = CourseSearchRequest(q: request.q) }.compactRow()
            }
        }
        .navigationTitle("search.filters")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("filter.apply") {
                    request = draft
                    apply()
                    dismiss()
                }
            }
        }
        .task {
            draft = request
            cities = (try? await appModel.api.send(ReferenceAPI.cities())) ?? []
        }
        .task(id: draft.cityId) {
            guard let city = draft.cityId else { districts = []; return }
            districts = (try? await appModel.api.send(ReferenceDataEndpoints.districts(cityId: city))) ?? []
        }
    }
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
    @State private var truncated = false
    @State private var selected: PinSelection?

    var body: some View {
        Map(position: $position) {
            ForEach(Array(pins.enumerated()), id: \.offset) { index, pin in
                Annotation("", coordinate: CLLocationCoordinate2D(latitude: pin.lat, longitude: pin.lng)) {
                    Button { selected = PinSelection(id: index, pin: pin) } label: {
                        Text("\(pin.courseCount)")
                            .font(KursbulFont.smallStrong)
                            .foregroundStyle(KursbulColor.onPrimary)
                            .frame(minWidth: KursbulSpacing.tapTarget, minHeight: KursbulSpacing.tapTarget)
                            .background(KursbulColor.action, in: Circle())
                            .overlay(Circle().strokeBorder(KursbulColor.surface, lineWidth: 2))
                    }
                    .accessibilityLabel(Text("map.pin \(pin.courseCount)"))
                }
            }
        }
        .onMapCameraChange(frequency: .onEnd) { context in region = context.region }
        .task(id: RegionKey(region: region, request: request)) { await load() }
        .overlay(alignment: .top) {
            if truncated { Text("map.truncated").font(KursbulFont.small).padding(.horizontal, KursbulSpacing.s3).padding(.vertical, KursbulSpacing.s2).background(.regularMaterial, in: Capsule()).padding(.top, KursbulSpacing.s2) }
        }
        .sheet(item: $selected) { selection in
            NavigationStack {
                KursbulList {
                    ForEach(selection.pin.courses ?? []) { course in
                        NavigationLink { PublicCoursePage(courseId: course.id) } label: {
                            HStack(spacing: KursbulSpacing.s3) {
                                LogoSquare(name: course.providerName ?? course.name ?? "")
                                TitledRow(course.name ?? "", course.providerName)
                            }
                        }
                    }
                }
                .navigationTitle("map.courses")
                .toolbar { CloseToolbarItem() }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func load() async {
        guard let region else { return }
        let bounds = MapBoundsRequest(
            minLat: Decimal(region.center.latitude - region.span.latitudeDelta / 2),
            minLng: Decimal(region.center.longitude - region.span.longitudeDelta / 2),
            maxLat: Decimal(region.center.latitude + region.span.latitudeDelta / 2),
            maxLng: Decimal(region.center.longitude + region.span.longitudeDelta / 2))
        guard let answer = try? await appModel.api.send(PublicCourseEndpoints.map(request: request, bounds: bounds)) else { return }
        pins = answer.pins ?? []
        truncated = answer.truncated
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
    @Environment(SavedCourses.self) private var saved
    @Environment(AppModel.self) private var appModel
    @Environment(\.openURL) private var openURL
    @State private var runner = ActionRunner()
    @State private var applying = false
    @State private var messaging = false

    var body: some View {
        let card = course.card
        KursbulList {
            if let photos = course.photos, !photos.isEmpty {
                Section {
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
                    if card?.acceptingApplications == true {
                        FilledButton("course.apply") {
                            if actions.isGuest { appModel.askGuest(.apply); return }
                            Task { _ = try? await appModel.api.send(TrackingEndpoints.applyStart(courseId: courseId)) }
                            applying = true
                        }
                    } else {
                        Text("courses.notAccepting").foregroundStyle(KursbulColor.muted)
                    }
                    if actions.isGuest {
                        Button("course.save") { appModel.askGuest(.save) }.compactRow()
                        Button("course.message") { appModel.askGuest(.message) }.compactRow()
                    } else {
                        AsyncButton(saved.ids.contains(courseId) ? "course.unsave" : "course.save", runner: runner) {
                            try await saved.toggle(courseId, api: appModel.api)
                        }
                        Button("course.message") { messaging = true }.compactRow()
                    }
                }
            }
            if hasPriceDetails { KursbulSection("course.price") {
                if let notes = course.priceNotes { Text(notes) }
                if course.hasOtherFees { ForEach(course.otherFees ?? [], id: \.self) { Text($0) } }
                if let ends = card?.discountEndsAt, card?.hasActiveDiscount == true { InfoRow(label: "course.discountEnds", value: dayText(ends)) }
            } }
            if let schedule = card?.schedule, !schedule.isEmpty {
                KursbulSection("course.schedule") {
                    ForEach(Array(schedule.enumerated()), id: \.offset) { _, slot in
                        ValueRow(verbatim: Calendar.current.weekdaySymbols[slot.dayOfWeek % 7],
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
                InfoRow(label: "course.instructors", value: course.instructorNames)
                if card?.badges?.tryoutRequired == true { Text("course.tryoutRequired") }
                if card?.badges?.freeTrial == true { Text("course.freeTrial") }
            }
            if course.equipmentNeeded {
                KursbulSection("course.equipment") {
                    if let text = course.equipmentDescription { Text(text) }
                    if let note = course.equipmentCostNote { Text(note).foregroundStyle(KursbulColor.muted) }
                }
            }
            if course.adaptationsText != nil || !(course.disabilityTypes ?? []).isEmpty {
                KursbulSection("course.accessibility") {
                    ForEach(course.disabilityTypes ?? [], id: \.self) { Text(enumText($0)) }
                    if let text = course.adaptationsText { Text(text) }
                    if course.companionAllowed == true { Text("course.companion") }
                }
            }
            if let warnings = course.healthWarnings { KursbulSection("course.health") { Text(warnings) } }
            if let venue = card?.exactVenue {
                KursbulSection("course.venue") {
                    InfoRow(label: "course.venueName", value: venue.label)
                    InfoRow(label: "course.address", value: venue.addressLine)
                    ForEach(Array((course.transitStops ?? []).enumerated()), id: \.offset) { _, stop in
                        Text("\(enumText(stop.mode)): \(stop.stopName ?? "")")
                    }
                }
            }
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
            if actions.canSaveAndApply {
                Section { ReportButton(targetType: .course, targetId: courseId) }
            }
        }
        .navigationTitle("students.course")
        .actionAlert(runner)
        .task { if actions.canSaveAndApply { await saved.loadIfNeeded(appModel.api) } }
        .sheet(isPresented: $applying) {
            NavigationStack {
                ApplicationFormView(courseId: courseId, courseName: card?.name ?? "", asksGrade: card?.type == .education,
                                    healthWarnings: course.healthWarnings)
            }
        }
        .sheet(isPresented: $messaging) {
            if let provider = card?.provider {
                NavigationStack { StartConversationView(providerId: provider.id, courseId: courseId) }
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
                if card.free {
                    TintLabel(text: priceText(card), fill: CourseType.sports.color, ink: KursbulColor.onType)
                } else {
                    Text(priceText(card)).font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                }
            }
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
    @State private var messaging = false

    var body: some View {
        KursbulList {
            Section {
                HStack(spacing: KursbulSpacing.s3) {
                    LogoSquare(name: provider.name ?? "", url: provider.logo?.urls?.small)
                    VStack(alignment: .leading, spacing: KursbulSpacing.s1) {
                        Text(provider.name ?? "").font(KursbulFont.section).foregroundStyle(KursbulColor.ink)
                        Text(enumText(provider.providerType)).font(KursbulFont.small).foregroundStyle(KursbulColor.muted)
                    }
                }
                .padding(.vertical, KursbulSpacing.s1)
                if actions.showsUserActions {
                    Button("course.message") { if actions.isGuest { appModel.askGuest(.message) } else { messaging = true } }.compactRow()
                }
            }
            if let text = provider.description, !text.isEmpty { KursbulSection("provider.about") { Text(text) } }
            KursbulSection("provider.details") {
                InfoRow(label: "provider.activities", value: provider.activitiesText)
                if let min = provider.ageMin, let max = provider.ageMax { InfoRow(label: "provider.ages", value: "\(min)–\(max)") }
                InfoRow(label: "provider.athletes", value: provider.activeAthleteCount.map(String.init))
                InfoRow(label: "provider.hours", value: provider.workingHoursText)
                if let url = safeURL(provider.website) { Link(provider.website ?? "", destination: url) }
                InfoRow(label: "provider.phone", value: provider.contact?.phone)
                InfoRow(label: "provider.email", value: provider.contact?.email)
            }
            if provider.worksWithDisabilities == true {
                KursbulSection("course.accessibility") {
                    InfoRow(label: "provider.approach", value: enumText(provider.disabilityApproach))
                    ForEach(provider.disabilityTypes ?? [], id: \.self) { Text(enumText($0)) }
                    if let text = provider.staffExperienceText { Text(text) }
                }
            }
            if let venues = provider.venues, !venues.isEmpty {
                KursbulSection("provider.venues") {
                    ForEach(Array(venues.enumerated()), id: \.offset) { _, venue in
                        TitledRow(venue.exact?.label ?? venue.place?.districtName ?? "",
                                  [venue.place?.districtName, venue.place?.cityName].compactMap { $0 }.joined(separator: ", "))
                    }
                }
            }
            KursbulSection("provider.courses \(provider.publishedCourseCount)") {
                ForEach(provider.courses ?? []) { card in
                    NavigationLink { PublicCoursePage(courseId: card.id) } label: { CourseCardRow(card: card) }
                }
            }
            if actions.canSaveAndApply {
                Section { ReportButton(targetType: .provider, targetId: provider.id) }
            }
        }
        .navigationTitle("panel.pages.kurum")
        .sheet(isPresented: $messaging) {
            NavigationStack { StartConversationView(providerId: provider.id, courseId: nil) }
        }
    }
}

struct ProviderSearchView: View {
    @Environment(AppModel.self) private var appModel
    @State private var query = ""
    @State private var submitted: String?

    var body: some View {
        let api = appModel.api
        let q = submitted
        KursbulList {
            PagedRows(fetch: { page in try await api.send(PublicProviderEndpoints.search(q: q, page: page, size: 20)) }) { card in
                NavigationLink { PublicProviderPage(providerId: card.id) } label: {
                    HStack(alignment: .top, spacing: KursbulSpacing.s3) {
                        LogoSquare(name: card.name ?? "")
                        TitledRow(card.name ?? "", enumText(card.providerType),
                                  (card.places ?? []).compactMap(\.districtName).prefix(3).joined(separator: ", "),
                                  String(localized: "provider.courses \(card.publishedCourseCount)")) {
                            if let text = card.shortDescription { Text(text).font(KursbulFont.small).foregroundStyle(KursbulColor.ink).lineLimit(2) }
                        }
                    }
                    .padding(.vertical, KursbulSpacing.s1)
                }
            }
            .id(q ?? "")
        }
        .navigationTitle("search.providers")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        .onSubmit(of: .search) { submitted = query.isEmpty ? nil : query }
    }
}

// MARK: Kaydettiklerim

struct SavedCoursesView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(SavedCourses.self) private var saved
    @State private var token = 0

    var body: some View {
        let api = appModel.api
        KursbulList {
            IndexedPagedRows(fetch: { page in
                let id = try await api.accountId()
                return try await api.send(SavedCourseEndpoints.list(accountId: id, page: page, size: 20))
            }) { item in
                if let card = item.card {
                    NavigationLink { PublicCoursePage(courseId: card.id) } label: { CourseCardRow(card: card) }
                }
            }
            .id(token)
        }
        .navigationTitle("profile.saved")
        .refreshable { token += 1 }
        .reloadOnReturn($token)
    }
}

/// Şikayet et (API doc 21 reports).
/// Asks for a reason and reports one target (doc 21; managers report as themselves). `target` nil hides it.
struct ReportAlert: ViewModifier {
    @Binding var target: UUID?
    let targetType: ReportTargetType
    @Environment(AppModel.self) private var appModel
    @State private var reason = ""
    @State private var runner = ActionRunner()
    @State private var sent = false

    func body(content: Content) -> some View {
        content
            .alert("report.title", isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } })) {
                TextField("report.reason", text: $reason)
                Button("action.send") {
                    guard let targetId = target else { return }
                    Task {
                        sent = await runner.run {
                            let id = try await appModel.api.accountId()
                            _ = try await appModel.api.send(AccountReportEndpoints.create(
                                accountId: id, CreateReportRequest(targetType: targetType, targetId: targetId, reason: reason)))
                            reason = ""
                        }
                    }
                }
                .disabled(reason.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("action.cancel", role: .cancel) { reason = "" }
            }
            .alert("report.sent", isPresented: $sent) { Button("action.ok") {} }
            .actionAlert(runner)
    }
}

extension View {
    func reportAlert(_ target: Binding<UUID?>, type: ReportTargetType) -> some View {
        modifier(ReportAlert(target: target, targetType: type))
    }
}

struct ReportButton: View {
    let targetType: ReportTargetType
    let targetId: UUID
    @Environment(AppModel.self) private var appModel
    @State private var asking = false
    @State private var reason = ""
    @State private var runner = ActionRunner()
    @State private var sent = false

    var body: some View {
        Button("report.action", role: .destructive) { asking = true }
            .compactRow()
            .alert("report.title", isPresented: $asking) {
                TextField("report.reason", text: $reason)
                Button("action.send") {
                    Task {
                        sent = await runner.run {
                            let id = try await appModel.api.accountId()
                            _ = try await appModel.api.send(AccountReportEndpoints.create(
                                accountId: id, CreateReportRequest(targetType: targetType, targetId: targetId, reason: reason)))
                            reason = ""
                        }
                    }
                }
                .disabled(reason.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("action.cancel", role: .cancel) {}
            }
            .alert("report.sent", isPresented: $sent) { Button("action.ok") {} }
            .actionAlert(runner)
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
