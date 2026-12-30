import Foundation

/// A bus, metro, tram, train or ferry stop near a pin, from OpenStreetMap.
public struct NearbyStop: Sendable, Equatable, Identifiable {
    public let name: String
    public let mode: TransitMode
    public let distanceM: Int

    public init(name: String, mode: TransitMode, distanceM: Int) {
        self.name = name
        self.mode = mode
        self.distanceM = distanceM
    }

    public var id: String { NearbyStopRules.key(name, mode) }
}

/// The same rules as the web (`nearbyStops.ts`) and Android (`NearbyStops.kt`), so a kurum gets the same suggestions everywhere.
public enum NearbyStopRules {
    static let most = 20
    static let busRadius = 800
    /// People walk farther to rail and ferries.
    static let railRadius = 1200
    static let zoom = 14

    /// Same name and mode is the same stop, whatever the letter case, accents or spaces.
    public static func key(_ name: String, _ mode: TransitMode) -> String {
        let turkish = Locale(identifier: "tr_TR")
        let plain = name.lowercased(with: turkish).folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")).replacingOccurrences(of: "ı", with: "i")
        return plain.split(whereSeparator: \.isWhitespace).joined(separator: " ") + "|" + mode.rawValue
    }

    /// Nil: not a stop.
    static func mode(class kind: String, subclass: String, name: String) -> TransitMode? {
        let c = kind.lowercased(), s = subclass.lowercased()
        if c == "ferry_terminal" || s == "ferry_terminal" { return .ferry }
        if c == "bus" || s == "bus_stop" || s == "bus_station" { return .bus }
        switch s {
        case "tram_stop": return .tram
        case "subway": return .metro
        case "station", "halt": return name.range(of: "metro|subway", options: [.regularExpression, .caseInsensitive]) == nil ? .train : .metro
        default: return c == "railway" ? .other : nil
        }
    }

    static func metres(_ a: (lat: Double, lon: Double), _ b: (lat: Double, lon: Double)) -> Double {
        let rad = Double.pi / 180
        let dLat = (b.lat - a.lat) * rad, dLon = (b.lon - a.lon) * rad
        let h = pow(sin(dLat / 2), 2) + cos(a.lat * rad) * cos(b.lat * rad) * pow(sin(dLon / 2), 2)
        return 2 * 6_371_008.8 * asin(min(1, sqrt(h)))
    }

    /// Nearest first; of two with the same name and mode the nearer one stays.
    static func group(_ stops: [NearbyStop]) -> [NearbyStop] {
        var seen: Set<String> = []
        let turkish = Locale(identifier: "tr_TR")
        let sorted = stops.sorted { $0.distanceM != $1.distanceM ? $0.distanceM < $1.distanceM : $0.name.compare($1.name, locale: turkish) == .orderedAscending }
        return Array(sorted.filter { seen.insert($0.id).inserted }.prefix(most))
    }

    static func stops(_ points: [MapTilePoint], tile: TileAddress, latitude: Double, longitude: Double) -> [NearbyStop] {
        points.compactMap { point in
            let name = ["name:tr", "name", "name:latin"].lazy
                .compactMap { point.texts[$0]?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
            guard let name, let mode = mode(class: point.texts["class"] ?? "", subclass: point.texts["subclass"] ?? "", name: name) else { return nil }
            let far = metres((latitude, longitude), tile.coordinate(x: point.x, y: point.y))
            guard far.rounded() <= Double(mode == .bus ? busRadius : railRadius) else { return nil }
            return NearbyStop(name: name, mode: mode, distanceM: Int(far.rounded()))
        }
    }
}

/// A map tile in the usual web map grid.
struct TileAddress: Hashable, Sendable {
    let zoom: Int
    let x: Int
    let y: Int

    /// Every tile a square of `radius` metres around the point touches.
    static func around(latitude: Double, longitude: Double, radius: Double, zoom: Int) -> [TileAddress] {
        let dLat = radius / 111_320
        let dLon = radius / (111_320 * max(cos(latitude * .pi / 180), 0.01))
        let low = position(latitude + dLat, longitude - dLon, zoom), high = position(latitude - dLat, longitude + dLon, zoom)
        let last = (1 << zoom) - 1
        func clamp(_ v: Double) -> Int { min(max(Int(v.rounded(.down)), 0), last) }
        return (clamp(low.y)...clamp(high.y)).flatMap { y in (clamp(low.x)...clamp(high.x)).map { TileAddress(zoom: zoom, x: $0, y: y) } }
    }

    private static func position(_ latitude: Double, _ longitude: Double, _ zoom: Int) -> (x: Double, y: Double) {
        let n = Double(1 << zoom), lat = min(max(latitude, -85), 85) * .pi / 180
        return ((longitude + 180) / 360 * n, (1 - log(tan(lat) + 1 / cos(lat)) / .pi) / 2 * n)
    }

    func coordinate(x: Double, y: Double) -> (lat: Double, lon: Double) {
        let n = Double(1 << zoom)
        return (atan(sinh(.pi * (1 - 2 * (Double(self.y) + y) / n))) * 180 / .pi, (Double(self.x) + x) / n * 360 - 180)
    }
}

/// Reads the stops from OpenFreeMap, the map the website and Android use. No account, no token, nothing about the person: the request
/// only says which tile of the map is wanted.
public struct NearbyStopsClient: Sendable {
    static let host = "tiles.openfreemap.org"
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) { self.transport = transport }

    public func stops(latitude: Double, longitude: Double) async throws -> [NearbyStop] {
        guard (-85...85).contains(latitude), (-180...180).contains(longitude) else { return [] }
        let template = try await template()
        let tiles = TileAddress.around(latitude: latitude, longitude: longitude, radius: Double(NearbyStopRules.railRadius), zoom: NearbyStopRules.zoom)
        let found = try await withThrowingTaskGroup(of: [NearbyStop].self) { group in
            for tile in tiles {
                group.addTask {
                    let address = template.replacingOccurrences(of: "{z}", with: String(tile.zoom)).replacingOccurrences(of: "{x}", with: String(tile.x))
                        .replacingOccurrences(of: "{y}", with: String(tile.y))
                    let points = try MapTile.points(in: try await get(address), layer: "poi")
                    return NearbyStopRules.stops(points, tile: tile, latitude: latitude, longitude: longitude)
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        return NearbyStopRules.group(found)
    }

    private struct TileJSON: Decodable { let tiles: [String] }

    private func template() async throws -> String {
        let answer = try await get("https://\(Self.host)/planet")
        guard let first = try? JSONDecoder().decode(TileJSON.self, from: answer).tiles.first else { throw APIError.decoding }
        return first
    }

    /// Only this one host, only over https.
    private func get(_ address: String) async throws -> Data {
        guard let url = URL(string: address), url.scheme == "https", url.host() == Self.host else { throw APIError.invalidResponse }
        let (data, response) = try await transport.send(URLRequest(url: url))
        // An empty tile (the sea) has no body.
        if response.statusCode == 204 || response.statusCode == 404 { return Data() }
        guard response.statusCode == 200 else { throw APIError.invalidResponse }
        return data
    }
}
