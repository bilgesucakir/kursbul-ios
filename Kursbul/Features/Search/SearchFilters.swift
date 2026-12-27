import KursbulKit
import SwiftUI

// The filter page of Ara: the same filters as the web's panel (`SearchFilterPanel.vue`), with native rows.

struct SearchFiltersView: View {
    @Binding var request: CourseSearchRequest
    let apply: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CourseSearchRequest()

    var body: some View {
        KursbulForm {
            KursbulSection("filter.where", isFirst: true) { PlaceFields(request: $draft) }
            KursbulSection("filter.typeBranch") {
                MultiChoiceRow(title: "filter.type", options: knownCases(CourseType.self), name: enumText, selection: $draft.types)
                NavigationLink { BranchChoicePage(types: draft.types ?? [], selection: $draft.branchIds) } label: {
                    LabeledContent {
                        Text(draft.branchIds.map { String(localized: "filter.branches \($0.count)") } ?? String(localized: "common.any"))
                            .foregroundStyle(KursbulColor.primary)
                    } label: { Text("filter.branch").foregroundStyle(KursbulColor.ink) }
                }
            }
            KursbulSection("filter.ageGrade") {
                LabeledField("filter.age") { TextField("common.any", text: $draft.age.asText).keyboardType(.numberPad) }
                Picker("filter.grade", selection: $draft.grade) {
                    Text("common.any").tag(Int?.none)
                    ForEach(1...13, id: \.self) { Text(gradeText($0)).tag(Int?.some($0)) }
                }
            }
            KursbulSection("filter.format") {
                MultiChoiceRow(title: "filter.delivery", options: knownCases(DeliveryMode.self), name: enumText, selection: $draft.deliveryModes)
                MultiChoiceRow(title: "filter.lesson", options: knownCases(LessonFormat.self), name: enumText, selection: $draft.lessonFormat)
            }
            KursbulSection("filter.when") {
                MultiChoiceRow(title: "filter.days", options: Array(1...7), name: { Calendar.current.weekdaySymbols[$0 % 7] }, selection: $draft.days)
                TimePicker(title: "filter.startAfter", selection: $draft.startAfter)
                TimePicker(title: "filter.endBefore", selection: $draft.endBefore)
            }
            KursbulSection("filter.price") {
                YesNoPicker(title: "filter.price", yes: "filter.free", no: "filter.paid", selection: $draft.free)
                if draft.free != true {
                    RangeRow(title: "filter.monthlyPrice", min: $draft.minPrice, max: $draft.maxPrice)
                    Toggle("filter.discounted", isOn: $draft.discounted.orFalse)
                }
                Toggle("filter.freeTrial", isOn: $draft.freeTrial.orFalse)
                Toggle("filter.noExtraFees", isOn: $draft.noExtraFees.orFalse)
            }
            if draft.types?.contains(.sports) == true {
                KursbulSection("filter.sports") {
                    Picker("filter.participants", selection: $draft.gender) {
                        Text("common.any").tag(CourseGender?.none)
                        Text("filter.participants.female").tag(CourseGender?.some(.female))
                        Text("filter.participants.male").tag(CourseGender?.some(.male))
                    }
                    YesNoPicker(title: "filter.tryout", yes: "filter.tryout.yes", no: "filter.tryout.no", selection: $draft.tryoutRequired)
                    Toggle("filter.para", isOn: $draft.para.orFalse)
                }
            }
            KursbulSection("filter.more") {
                Toggle("filter.accepting", isOn: $draft.acceptingApplications.orFalse)
                RangeRow(title: "filter.sessions", min: $draft.minSessionsPerWeek.asDecimal, max: $draft.maxSessionsPerWeek.asDecimal)
                RangeRow(title: "filter.hours", min: $draft.minHoursPerWeek, max: $draft.maxHoursPerWeek)
                MultiChoiceRow(title: "filter.period", options: knownCases(PeriodType.self), name: enumText, selection: $draft.periodTypes)
                OptionalDayRow(title: "filter.dateFrom", day: $draft.dateFrom)
                OptionalDayRow(title: "filter.dateTo", day: $draft.dateTo)
                MultiChoiceRow(title: "filter.providerType", options: knownCases(ProviderType.self), name: enumText, selection: $draft.providerTypes)
                OptionalEnumPicker(title: "filter.equipment", selection: $draft.equipment)
            }
            KursbulSection("course.accessibility") {
                Toggle("filter.openToDisabilities", isOn: $draft.openToDisabilities.orFalse)
                Toggle("filter.wheelchair", isOn: $draft.wheelchairAccessible.orFalse)
                MultiChoiceRow(title: "filter.disabilityTypes", options: knownCases(DisabilityType.self), name: enumText, selection: $draft.disabilityTypes)
                OptionalEnumPicker(title: "filter.approach", selection: $draft.disabilityApproach)
                MultiChoiceRow(title: "filter.features", options: knownCases(AccessibilityFeature.self), name: enumText, selection: $draft.accessibilityFeatures)
            }
            Section { Button("filter.clear") { draft = draft.cleared }.compactRow() }
        }
        .navigationTitle("search.filters")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("filter.apply") {
                    request = draft.normalized
                    apply()
                    dismiss()
                }
            }
        }
        .onAppear { draft = request }
        // As on the web: branches belong to a type, a grade belongs to Eğitim, and age and grade exclude each other.
        .onChange(of: draft.types) { old, _ in if old != nil || draft.types != request.types { draft.branchIds = nil } }
        .onChange(of: draft.grade) { _, grade in
            guard grade != nil else { return }
            draft.age = nil
            if draft.types?.contains(.education) != true { draft.types = (draft.types ?? []) + [.education] }
        }
        .onChange(of: draft.age) { _, age in if age != nil { draft.grade = nil } }
    }
}

func gradeText(_ grade: Int) -> String {
    grade == 13 ? String(localized: "grade.university") : String(localized: "grade.year \(grade)")
}

// MARK: Place

/// Near me, or city, district and neighbourhood. One place at a time.
struct PlaceFields: View {
    @Binding var request: CourseSearchRequest
    var showsNeighborhood = true
    @Environment(AppModel.self) private var appModel
    @State private var cities: [City] = []
    @State private var districts: [DistrictResponse] = []
    @State private var neighborhoods: [NeighborhoodResponse] = []
    @State private var locating = false
    @State private var note: LocalizedStringKey?

    var body: some View {
        if request.hasPoint {
            Picker("place.distance", selection: Binding(get: { request.radiusKm ?? CourseSearchRequest.defaultRadius }, set: { request.radiusKm = $0 })) {
                ForEach(CourseSearchRequest.radii, id: \.self) { Text(verbatim: "\($0) km").tag($0) }
            }
            Button("place.remove") { request.clearPlace() }.compactRow()
        } else {
            Button { Task { await locate() } } label: {
                Label(locating ? "place.locating" : "place.useMine", systemImage: "location")
            }
            .compactRow()
            .disabled(locating)
            if let note { Text(note).font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
            Picker("filter.city", selection: Binding(get: { request.cityId }, set: { request.clearPlace(); request.cityId = $0 })) {
                Text("place.anyCity").tag(Int?.none)
                ForEach(cities) { Text($0.name).tag(Int?.some($0.id)) }
            }
            .task { if cities.isEmpty { cities = (try? await appModel.api.send(ReferenceAPI.cities())) ?? [] } }
            if request.cityId != nil {
                Picker("filter.district", selection: Binding(get: { request.districtId }, set: { request.districtId = $0; request.neighborhoodId = nil })) {
                    Text("place.anyDistrict").tag(Int?.none)
                    ForEach(districts, id: \.id) { Text($0.name ?? "").tag($0.id) }
                }
                .task(id: request.cityId) {
                    districts = []
                    guard let city = request.cityId else { return }
                    districts = (try? await appModel.api.send(ReferenceDataEndpoints.districts(cityId: city))) ?? []
                }
            }
            if showsNeighborhood, request.districtId != nil {
                Picker("filter.neighborhood", selection: $request.neighborhoodId) {
                    Text("place.anyNeighborhood").tag(Int?.none)
                    ForEach(neighborhoods, id: \.id) { Text($0.name ?? "").tag($0.id) }
                }
                .task(id: request.districtId) {
                    neighborhoods = []
                    guard let district = request.districtId else { return }
                    neighborhoods = (try? await appModel.api.send(ReferenceDataEndpoints.neighborhoods(districtId: district))) ?? []
                }
            }
        }
    }

    private func locate() async {
        locating = true
        note = nil
        defer { locating = false }
        switch await DeviceLocation.shared.current() {
        case .found(let latitude, let longitude): request.setPoint(latitude: latitude, longitude: longitude)
        case .denied: note = "place.denied"
        case .failed: note = "place.failed"
        }
    }
}

// MARK: Branches

/// Several branches of the chosen types (of every type when none is chosen), with a search field.
private struct BranchChoicePage: View {
    let types: [CourseType]
    @Binding var selection: [Int]?
    @Environment(AppModel.self) private var appModel
    @State private var groups: [(type: CourseType, branches: [ReferenceBranch])]?
    @State private var query = ""

    var body: some View {
        KursbulList {
            if let groups {
                let shown = groups.map { (type: $0.type, branches: $0.branches.filter { query.isEmpty || $0.localizedName.localizedStandardContains(query) }) }
                    .filter { !$0.branches.isEmpty }
                ForEach(shown, id: \.type) { group in
                    Section { ForEach(group.branches) { row($0) } } header: {
                        SectionHeading(verbatim: enumText(group.type), isFirst: group.type == shown.first?.type)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("filter.branch")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("filter.branchSearch"))
        .task {
            var loaded: [(CourseType, [ReferenceBranch])] = []
            for type in types.isEmpty ? knownCases(CourseType.self) : types {
                let list = (try? await appModel.api.send(AccountSettingsAPI.branches(type: type.rawValue))) ?? []
                loaded.append((type, list.sortedByName))
            }
            groups = loaded.map { (type: $0.0, branches: $0.1) }
        }
    }

    private func row(_ branch: ReferenceBranch) -> some View {
        let on = selection?.contains(branch.id) ?? false
        return Button {
            var list = selection ?? []
            if on { list.removeAll { $0 == branch.id } } else { list.append(branch.id) }
            selection = list.isEmpty ? nil : list.sorted()
        } label: {
            HStack {
                Text(branch.localizedName).foregroundStyle(KursbulColor.ink)
                Spacer()
                if on { Image(systemName: "checkmark").foregroundStyle(KursbulColor.primary).fontWeight(.semibold) }
            }
        }
        .compactRow()
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension ReferenceBranch {
    var localizedName: String { Locale.current.language.languageCode?.identifier == "tr" || nameEn.isEmpty ? nameTr : nameEn }
}

extension [ReferenceBranch] {
    var sortedByName: [ReferenceBranch] { sorted { $0.localizedName.localizedStandardCompare($1.localizedName) == .orderedAscending } }
}

// MARK: Rows

private struct YesNoPicker: View {
    let title: LocalizedStringKey
    let yes: LocalizedStringKey
    let no: LocalizedStringKey
    @Binding var selection: Bool?

    var body: some View {
        Picker(title, selection: $selection) {
            Text("common.any").tag(Bool?.none)
            Text(yes).tag(Bool?.some(true))
            Text(no).tag(Bool?.some(false))
        }
    }
}

/// "17:30", every half hour from 06:00 to 23:30.
private struct TimePicker: View {
    let title: LocalizedStringKey
    @Binding var selection: String?

    var body: some View {
        Picker(title, selection: $selection) {
            Text("common.any").tag(String?.none)
            ForEach(12..<48, id: \.self) { half in
                let time = String(format: "%02d:%02d", half / 2, half % 2 * 30)
                Text(verbatim: time).tag(String?.some(time))
            }
        }
    }
}

/// "En az – En çok" in one row.
private struct RangeRow: View {
    let title: LocalizedStringKey
    @Binding var min: Decimal?
    @Binding var max: Decimal?

    var body: some View {
        LabeledContent {
            HStack(spacing: KursbulSpacing.s2) {
                NumberBox(prompt: "filter.min", title: title, value: $min)
                Text(verbatim: "–").foregroundStyle(KursbulColor.muted).accessibilityHidden(true)
                NumberBox(prompt: "filter.max", title: title, value: $max)
            }
        } label: {
            Text(title).foregroundStyle(KursbulColor.ink)
        }
    }
}

/// Keeps what was typed, so "1," can become "1,5".
private struct NumberBox: View {
    let prompt: LocalizedStringKey
    let title: LocalizedStringKey
    @Binding var value: Decimal?
    @State private var text = ""

    var body: some View {
        TextField(prompt, text: $text)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.center)
            .foregroundStyle(KursbulColor.ink)
            .frame(width: 72)
            .padding(.vertical, KursbulSpacing.s2)
            .background(KursbulColor.sunk, in: Capsule())
            .accessibilityLabel(Text(title) + Text(verbatim: ", ") + Text(prompt))
            .onAppear { show() }
            .onChange(of: value) { if value != parsed { show() } }
            .onChange(of: text) { if value != parsed { value = parsed } }
    }

    private var parsed: Decimal? { Decimal(string: text.replacingOccurrences(of: ",", with: ".")) }
    private func show() { text = value.map { $0.formatted(.number.grouping(.never)) } ?? "" }
}

/// A day that may stay empty.
private struct OptionalDayRow: View {
    let title: LocalizedStringKey
    @Binding var day: LocalDate?

    var body: some View {
        if day == nil {
            LabeledContent {
                Button("common.any") { day = .today }.foregroundStyle(KursbulColor.primary)
            } label: { Text(title).foregroundStyle(KursbulColor.ink) }
        } else {
            HStack {
                DatePicker(title, selection: $day.asDate, displayedComponents: .date)
                Button { day = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(KursbulColor.muted) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text("action.delete"))
            }
        }
    }
}

private extension Binding where Value == Int? {
    var asDecimal: Binding<Decimal?> {
        Binding<Decimal?>(get: { wrappedValue.map { Decimal($0) } }, set: { wrappedValue = $0.map { NSDecimalNumber(decimal: $0).intValue } })
    }
}
