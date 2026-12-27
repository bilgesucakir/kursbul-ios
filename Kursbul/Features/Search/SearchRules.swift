import Foundation
import KursbulKit

// The rules of the search filters (web `src/search/filters.ts`, API doc 18): a combination the API would refuse is dropped, never sent.

extension CourseSearchRequest {
    /// The distances offered around the person, in km. The API uses 10 when none is sent.
    static let radii: [Decimal] = [1, 2, 5, 10, 20, 50]
    static let defaultRadius: Decimal = 10

    var onlineOnly: Bool { deliveryModes == [.online] }
    var hasPoint: Bool { lat != nil && lng != nil }

    var normalized: CourseSearchRequest {
        var f = self
        f.q = q.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : String($0.prefix(100)) }
        if !f.hasPoint { (f.lat, f.lng, f.radiusKm) = (nil, nil, nil) }
        if f.onlineOnly { f.clearPlace() }
        if f.cityId == nil { f.districtId = nil }
        if f.districtId == nil { f.neighborhoodId = nil }
        if let min = f.minPrice, let max = f.maxPrice, max < min { f.maxPrice = nil }
        if let min = f.minSessionsPerWeek, let max = f.maxSessionsPerWeek, max < min { f.maxSessionsPerWeek = nil }
        if let min = f.minHoursPerWeek, let max = f.maxHoursPerWeek, max < min { f.maxHoursPerWeek = nil }
        if let from = f.dateFrom, let to = f.dateTo, to < from { f.dateTo = nil }
        if f.free == true { (f.minPrice, f.maxPrice, f.discounted) = (nil, nil, nil) }
        if f.types?.contains(.sports) != true { (f.gender, f.para, f.tryoutRequired) = (nil, nil, nil) }
        if f.types?.contains(.education) != true { f.grade = nil }
        if f.age != nil { f.grade = nil }
        if let age = f.age, !(0...120).contains(age) { f.age = nil }
        if f.sort == .distance, !f.hasPoint { f.sort = nil }
        if f.sort == .relevance, f.q == nil { f.sort = nil }
        // A switch that is off is no filter.
        for flag in [\CourseSearchRequest.discounted, \.freeTrial, \.noExtraFees, \.para, \.acceptingApplications,
                     \.openToDisabilities, \.wheelchairAccessible] where f[keyPath: flag] == false { f[keyPath: flag] = nil }
        return f
    }

    /// One page of the list. With a place, online courses are asked for too, unless a way of teaching was picked.
    func forList(page: Int) -> CourseSearchRequest {
        var f = normalized
        if f.hasPoint || f.cityId != nil, f.deliveryModes == nil { f.includeOnline = true }
        f.page = page
        f.size = 20
        return f
    }

    /// The map's own area replaces the place, and online courses have no pin.
    var forMap: CourseSearchRequest {
        var f = normalized
        f.clearPlace()
        f.sort = nil
        if f.deliveryModes?.contains(.online) == true { f.deliveryModes = nil }
        return f
    }

    var effectiveSort: SearchSort { sort ?? (hasPoint ? .distance : .newest) }

    var availableSorts: [SearchSort] {
        knownCases(SearchSort.self).filter { $0 == .distance ? hasPoint : $0 == .relevance ? normalized.q != nil : true }
    }

    /// Something in the filter page is on. The course types are not counted: they show on the page itself.
    var hasFilters: Bool {
        var f = normalized
        f.types = nil
        f.q = nil
        f.sort = nil
        return f != CourseSearchRequest()
    }

    var isUntouched: Bool { !hasFilters && types == nil && normalized.q == nil }

    /// Everything off but the text and the order.
    var cleared: CourseSearchRequest { CourseSearchRequest(q: q, sort: sort).normalized }

    mutating func clearPlace() {
        (lat, lng, radiusKm, cityId, districtId, neighborhoodId, includeOnline) = (nil, nil, nil, nil, nil, nil, nil)
    }

    /// The person's place, rounded to about 1 km. One place at a time: it replaces the city.
    mutating func setPoint(latitude: Double, longitude: Double) {
        clearPlace()
        if onlineOnly { deliveryModes = nil }
        lat = Decimal((latitude * 100).rounded()) / 100
        lng = Decimal((longitude * 100).rounded()) / 100
    }
}
