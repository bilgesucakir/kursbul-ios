import KursbulKit
import SwiftUI

// The filters that are on, as pills that can be taken away one by one (web `ActiveFilters.vue`).

struct SearchTag: Identifiable {
    let id: String
    let label: String
    let remove: (inout CourseSearchRequest) -> Void
}

extension CourseSearchRequest {
    /// `place`: the name of the chosen city or district. The course types are left out: they show on the page itself.
    func tags(place: String?) -> [SearchTag] {
        let f = normalized
        var tags: [SearchTag] = []
        func add(_ id: String, _ label: String, _ remove: @escaping (inout CourseSearchRequest) -> Void) {
            tags.append(SearchTag(id: id, label: label, remove: remove))
        }
        func text(_ key: String.LocalizationValue) -> String { String(localized: key) }
        func flag(_ path: WritableKeyPath<CourseSearchRequest, Bool?>, _ id: String, _ label: String) {
            if f[keyPath: path] == true { add(id, label) { $0[keyPath: path] = nil } }
        }
        func each<Value: Hashable>(_ path: WritableKeyPath<CourseSearchRequest, [Value]?>, _ id: String, _ name: (Value) -> String) {
            for value in f[keyPath: path] ?? [] {
                add("\(id)-\(value)", name(value)) {
                    let left = ($0[keyPath: path] ?? []).filter { $0 != value }
                    $0[keyPath: path] = left.isEmpty ? nil : left
                }
            }
        }
        func least(_ value: Decimal?) -> String { value.map { $0.formatted(.number.locale(.app)) } ?? "" }
        func span(_ from: Decimal?, _ to: Decimal?) -> String { from == to ? least(from) : "\(least(from)) – \(least(to))".trimmingCharacters(in: .whitespaces) }

        if f.hasPoint {
            add("place", text("search.near \(NSDecimalNumber(decimal: f.radiusKm ?? Self.defaultRadius).intValue)")) { $0.clearPlace() }
        } else if f.cityId != nil, let place { add("place", place) { $0.clearPlace() } }
        if let branches = f.branchIds, !branches.isEmpty { add("branches", text("filter.branches \(branches.count)")) { $0.branchIds = nil } }
        if let age = f.age { add("age", text("search.tag.age \(age)")) { $0.age = nil } }
        if let grade = f.grade { add("grade", gradeText(grade)) { $0.grade = nil } }
        if let gender = f.gender { add("gender", text(gender == .male ? "filter.participants.male" : "filter.participants.female")) { $0.gender = nil } }
        if let days = f.days, !days.isEmpty { add("days", days.sorted().map { Calendar.app.shortWeekdaySymbols[$0 % 7] }.joined(separator: ", ")) { $0.days = nil } }
        if let time = f.startAfter { add("startAfter", text("search.tag.startAfter \(time)")) { $0.startAfter = nil } }
        if let time = f.endBefore { add("endBefore", text("search.tag.endBefore \(time)")) { $0.endBefore = nil } }
        if let free = f.free { add("free", text(free ? "filter.free" : "filter.paid")) { $0.free = nil } }
        flag(\.discounted, "discounted", text("filter.discounted"))
        flag(\.freeTrial, "freeTrial", text("filter.freeTrial"))
        flag(\.noExtraFees, "noExtraFees", text("filter.noExtraFees"))
        if let price = f.minPrice { add("minPrice", text("search.tag.from \(moneyText(price))")) { $0.minPrice = nil } }
        if let price = f.maxPrice { add("maxPrice", text("search.tag.upTo \(moneyText(price))")) { $0.maxPrice = nil } }
        flag(\.para, "para", text("filter.para"))
        if let tryout = f.tryoutRequired { add("tryout", text(tryout ? "filter.tryout.yes" : "filter.tryout.no")) { $0.tryoutRequired = nil } }
        flag(\.acceptingApplications, "accepting", text("filter.accepting"))
        each(\.deliveryModes, "delivery") { enumText($0) }
        each(\.lessonFormat, "format") { enumText($0) }
        if f.minSessionsPerWeek != nil || f.maxSessionsPerWeek != nil {
            add("sessions", text("search.tag.sessions \(span(f.minSessionsPerWeek.map { Decimal($0) }, f.maxSessionsPerWeek.map { Decimal($0) }))")) { ($0.minSessionsPerWeek, $0.maxSessionsPerWeek) = (nil, nil) }
        }
        if f.minHoursPerWeek != nil || f.maxHoursPerWeek != nil {
            add("hours", text("search.tag.hours \(span(f.minHoursPerWeek, f.maxHoursPerWeek))")) { ($0.minHoursPerWeek, $0.maxHoursPerWeek) = (nil, nil) }
        }
        each(\.periodTypes, "period") { enumText($0) }
        if f.dateFrom != nil || f.dateTo != nil {
            add("dates", "\(dayText(f.dateFrom)) – \(dayText(f.dateTo))".trimmingCharacters(in: .whitespaces)) { ($0.dateFrom, $0.dateTo) = (nil, nil) }
        }
        each(\.providerTypes, "provider") { enumText($0) }
        if let equipment = f.equipment { add("equipment", enumText(equipment)) { $0.equipment = nil } }
        flag(\.openToDisabilities, "open", text("filter.openToDisabilities"))
        flag(\.wheelchairAccessible, "wheelchair", text("filter.wheelchair"))
        each(\.disabilityTypes, "disability") { enumText($0) }
        if let approach = f.disabilityApproach { add("approach", enumText(approach)) { $0.disabilityApproach = nil } }
        each(\.accessibilityFeatures, "feature") { enumText($0) }
        return tags
    }

    /// The next distance around the person, nil at the widest.
    var widerRadius: Decimal? { hasPoint ? Self.radii.first { $0 > radiusKm ?? Self.defaultRadius } : nil }
}

/// The pills on the navy, in one line that scrolls sideways.
struct SearchTagsBar: View {
    @Binding var request: CourseSearchRequest
    let changed: () -> Void
    @Environment(AppModel.self) private var appModel
    @State private var place: String?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: KursbulSpacing.s2) {
                ForEach(request.tags(place: place)) { tag in
                    RemovableChip(tag.label, onBand: true) { tag.remove(&request); changed() }
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .task(id: [request.cityId, request.districtId]) { await readPlace() }
    }

    private func readPlace() async {
        place = nil
        guard let city = request.cityId else { return }
        let cityName = (try? await appModel.api.send(ReferenceAPI.cities()))?.first { $0.id == city }?.name
        guard let district = request.districtId else { place = cityName; return }
        let name = (try? await appModel.api.send(ReferenceDataEndpoints.districts(cityId: city)))?.first { $0.id == district }?.name
        place = [name, cityName].compactMap { $0 }.joined(separator: ", ")
    }
}

/// A small pill with a cross: what it says goes away with a tap.
struct RemovableChip: View {
    let label: String
    let onBand: Bool
    let action: () -> Void

    init(_ label: String, onBand: Bool = false, action: @escaping () -> Void) {
        (self.label, self.onBand, self.action) = (label, onBand, action)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: KursbulSpacing.s2) {
                Text(verbatim: label)
                Image(systemName: "xmark").imageScale(.small).accessibilityHidden(true)
            }
            .font(KursbulFont.smallStrong)
            .foregroundStyle(onBand ? KursbulColor.band : KursbulColor.ink)
            .padding(.horizontal, KursbulSpacing.s3)
            .frame(minHeight: 32)
            .background(onBand ? Color.white : KursbulColor.surface, in: Capsule())
            // The pill is small, what can be tapped is not.
            .frame(minHeight: KursbulSpacing.tapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("search.tag.remove"))
    }
}
