import KursbulKit
import MapKit
import SwiftUI

// Maps and places of the course page, the kurum page and the search map.

/// The sums of the search map (web `search/mapArea.ts`, API doc 18).
enum MapArea {
    /// The API gives pins only for a smaller box than this; a wider view gets clusters.
    static let maxHeight = 1.49, maxWidth = 1.99

    static func isTooWide(_ region: MKCoordinateRegion) -> Bool {
        region.span.latitudeDelta > maxHeight || region.span.longitudeDelta > maxWidth
    }

    static func bounds(of region: MKCoordinateRegion) -> MapBoundsRequest {
        func decimal(_ value: Double, _ limit: Double) -> Decimal {
            // Three decimals (about 100 m) are enough, and the sum cannot leave the world.
            Decimal((min(limit, max(-limit, value)) * 1000).rounded()) / 1000
        }
        let (centre, span) = (region.center, region.span)
        return MapBoundsRequest(minLat: decimal(centre.latitude - span.latitudeDelta / 2, 90), minLng: decimal(centre.longitude - span.longitudeDelta / 2, 180),
                                maxLat: decimal(centre.latitude + span.latitudeDelta / 2, 90), maxLng: decimal(centre.longitude + span.longitudeDelta / 2, 180))
    }

    /// The zoom of a web map that shows this width on a phone (about 1.5 tiles of 256 points).
    static func zoom(of region: MKCoordinateRegion) -> Int {
        min(22, max(0, Int(log2(360 * 1.5 / max(region.span.longitudeDelta, 0.0001)).rounded())))
    }

    private static func region(minLat: Double, maxLat: Double, minLng: Double, maxLng: Double, smallest: Double) -> MKCoordinateRegion {
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLng + maxLng) / 2),
                           span: MKCoordinateSpan(latitudeDelta: max(smallest, (maxLat - minLat) * 1.4), longitudeDelta: max(smallest, (maxLng - minLng) * 1.4)))
    }

    /// Close enough to see what is in the cluster.
    static func region(of cluster: CourseMapClustersResponseCluster) -> MKCoordinateRegion {
        region(minLat: cluster.minLat, maxLat: cluster.maxLat, minLng: cluster.minLng, maxLng: cluster.maxLng, smallest: 0.03)
    }

    static func region(around clusters: [CourseMapClustersResponseCluster]) -> MKCoordinateRegion? {
        guard let minLat = clusters.map(\.minLat).min(), let maxLat = clusters.map(\.maxLat).max(),
              let minLng = clusters.map(\.minLng).min(), let maxLng = clusters.map(\.maxLng).max() else { return nil }
        return region(minLat: minLat, maxLat: maxLat, minLng: minLng, maxLng: maxLng, smallest: 0.1)
    }

    /// A district, or all the districts of a city.
    static func region(of districts: [DistrictResponse], districtId: Int?) -> MKCoordinateRegion? {
        if let districtId {
            guard let centre = districts.first(where: { $0.id == districtId })?.centroid else { return nil }
            return region(minLat: centre.lat, maxLat: centre.lat, minLng: centre.lon, maxLng: centre.lon, smallest: 0.12)
        }
        let centres = districts.compactMap(\.centroid)
        guard !centres.isEmpty else { return nil }
        let lat = centres.map(\.lat).reduce(0, +) / Double(centres.count), lng = centres.map(\.lon).reduce(0, +) / Double(centres.count)
        return region(minLat: lat, maxLat: lat, minLng: lng, maxLng: lng, smallest: 0.5)
    }
}

/// A place with an exact pin. A kurum that shows only its district has none.
struct VenuePoint: Hashable {
    let name: String
    let latitude: Double
    let longitude: Double

    init?(_ venue: ExactVenueResponse?, name: String?) {
        guard let latitude = venue?.latitude, let longitude = venue?.longitude else { return nil }
        self.latitude = latitude
        self.longitude = longitude
        self.name = venue?.label ?? name ?? ""
    }

    init(latitude: Double, longitude: Double, name: String) {
        self.latitude = latitude
        self.longitude = longitude
        self.name = name
    }

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    @MainActor func openInMaps() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = name
        item.openInMaps()
    }
}

/// A still map with the pins; a tap opens it large, where it moves.
struct VenueMap: View {
    let points: [VenuePoint]
    @State private var isLarge = false

    var body: some View {
        Button { isLarge = true } label: { map }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("map.big"))
        .sheet(isPresented: $isLarge) {
            NavigationStack {
                Map(initialPosition: position) { markers }
                    .pageTitle("search.map")
                    .navyBar()
                    .toolbar { CloseToolbarItem() }
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private var map: some View {
        Map(initialPosition: position, interactionModes: []) { markers }
        .allowsHitTesting(false)
        .frame(height: 170)
        .contentShape(Rectangle())
    }

    private var markers: some MapContent {
        ForEach(points, id: \.self) { Marker($0.name, coordinate: $0.coordinate).tint(KursbulColor.action) }
    }

    private var position: MapCameraPosition {
        guard points.count == 1, let point = points.first else { return .automatic }
        return .region(MKCoordinateRegion(center: point.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))
    }
}

/// One place of a kurum: its address, the stops nearby, and Apple Maps when the pin is known.
struct VenueRow: View {
    let venue: PublicProviderResponseVenueResponse
    let point: VenuePoint?

    var body: some View {
        VStack(alignment: .leading, spacing: KursbulSpacing.s2) {
            HStack(alignment: .top) {
                TitledRow(venue.exact?.label ?? venue.place?.districtName ?? "", venue.exact?.addressLine, venue.place?.line)
                Spacer(minLength: 0)
                if let point {
                    Button { point.openInMaps() } label: {
                        Image(systemName: "arrow.triangle.turn.up.right.circle").font(.title2).foregroundStyle(KursbulColor.primary)
                            .frame(minWidth: KursbulSpacing.tapTarget, minHeight: KursbulSpacing.tapTarget)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text("map.directions"))
                }
            }
            ForEach(Array((venue.transitStops ?? []).enumerated()), id: \.offset) { _, stop in TransitRow(stop: stop) }
        }
    }
}

/// The stops are OpenStreetMap data; its licence asks for this line (architecture section 6).
struct TransitCredit: View {
    let isShown: Bool

    var body: some View {
        if isShown { Text("transit.credit").font(KursbulFont.small) }
    }
}

/// "Metro  Kadıköy  350 m"
struct TransitRow: View {
    let stop: PublicTransitStopResponse

    var body: some View {
        HStack(spacing: KursbulSpacing.s2) {
            Image(systemName: symbol).foregroundStyle(KursbulColor.primary).frame(width: KursbulSpacing.s5).accessibilityLabel(Text(enumText(stop.mode)))
            Text([stop.stopName, stop.lineRefs?.joined(separator: ", ")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
            Spacer(minLength: KursbulSpacing.s2)
            if let metres = stop.distanceM { Text("map.metres \(metres)").foregroundStyle(KursbulColor.muted) }
        }
        .font(KursbulFont.small)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch stop.mode {
        case .metro: "tram.fill.tunnel"
        case .bus: "bus"
        case .tram: "tram"
        case .ferry: "ferry"
        case .train: "train.side.front.car"
        default: "mappin"
        }
    }
}

extension PlaceResponse {
    /// "Moda, Kadıköy, İstanbul"
    var line: String { [neighborhoodName, districtName, cityName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ") }
}

/// A name on the left and what opens on the right.
struct ContactLink: View {
    private let label: Text
    private let value: String
    private let url: URL

    init(label: LocalizedStringKey, value: String, url: URL) { self.label = Text(label); self.value = value; self.url = url }
    init(verbatim label: String, value: String, url: URL) { self.label = Text(verbatim: label); self.value = value; self.url = url }

    var body: some View {
        Link(destination: url) {
            HStack {
                label.foregroundStyle(KursbulColor.muted)
                Spacer(minLength: KursbulSpacing.s2)
                Text(verbatim: value).foregroundStyle(KursbulColor.primary).multilineTextAlignment(.trailing)
            }
            .frame(minHeight: KursbulSpacing.s6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A social media address as the account's name (web `search/socialLink.ts`). Only `https` addresses are shown.
struct SocialLink: Identifiable, Equatable {
    let key: String
    let url: URL
    let handle: String
    var id: String { key }

    private static let names = ["instagram": "Instagram", "facebook": "Facebook", "x": "X", "youtube": "YouTube", "tiktok": "TikTok", "linkedin": "LinkedIn"]
    private static let order = ["instagram", "facebook", "x", "youtube", "tiktok", "linkedin", "other"]

    var name: String { Self.names[key] ?? String(localized: "provider.otherLink") }

    static func links(_ all: [String: String]?) -> [SocialLink] {
        let all = all ?? [:]
        let keys = order.filter { all[$0] != nil } + all.keys.filter { !order.contains($0) }.sorted()
        return keys.compactMap { key in
            safeURL(all[key]).map { SocialLink(key: key, url: $0, handle: handle(key, $0)) }
        }
    }

    static func handle(_ key: String, _ url: URL) -> String {
        let parts = url.pathComponents.filter { $0 != "/" }
        let host = (url.host() ?? "").replacingOccurrences(of: "www.", with: "", options: .anchored)
        let short = String(([host] + parts).joined(separator: "/").prefix(60))
        guard let first = parts.first else { return short }
        if ["instagram", "x", "tiktok"].contains(key), parts.count == 1 { return first.hasPrefix("@") ? first : "@\(first)" }
        if key == "youtube", first.hasPrefix("@") { return first }
        if key == "linkedin", first == "in" || first == "company", parts.count > 1 { return parts[1] }
        if key == "facebook", parts.count == 1 { return first }
        return short
    }
}
