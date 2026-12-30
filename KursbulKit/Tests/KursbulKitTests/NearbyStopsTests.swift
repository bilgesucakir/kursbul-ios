import Foundation
import Testing
@testable import KursbulKit

/// Writes the few protobuf fields a map tile needs.
private enum Tile {
    static func varint(_ n: UInt64) -> [UInt8] {
        var n = n, out: [UInt8] = []
        repeat { out.append(UInt8(n & 0x7F) | (n > 0x7F ? 0x80 : 0)); n >>= 7 } while n > 0
        return out
    }

    static func field(_ number: UInt64, _ bytes: [UInt8]) -> [UInt8] { varint(number << 3 | 2) + varint(UInt64(bytes.count)) + bytes }
    static func field(_ number: UInt64, _ value: UInt64) -> [UInt8] { varint(number << 3) + varint(value) }

    /// One point in the middle of the tile for each set of texts.
    static func poi(_ features: [[(String, String)]], layer: String = "poi", at position: Int64 = 2048) -> Data {
        var keys: [String] = [], values: [String] = [], body: [UInt8] = []
        func index(_ text: String, in list: inout [String]) -> UInt64 {
            if let i = list.firstIndex(of: text) { return UInt64(i) }
            list.append(text)
            return UInt64(list.count - 1)
        }
        let zigzag = UInt64(bitPattern: position << 1 ^ position >> 63)
        for texts in features {
            let tags = texts.flatMap { varint(index($0.0, in: &keys)) + varint(index($0.1, in: &values)) }
            body += field(2, field(2, tags) + field(3, 1) + field(4, varint(9) + varint(zigzag) + varint(zigzag)))
        }
        let all = field(1, Array(layer.utf8)) + body + keys.flatMap { field(3, Array($0.utf8)) } + values.flatMap { field(4, field(1, Array($0.utf8))) } + field(5, 4096)
        return Data(field(3, all))
    }
}

private struct TileServer: HTTPTransport {
    var template = "https://tiles.openfreemap.org/planet/20260101/{z}/{x}/{y}.pbf"
    let tile: Data
    let asked = Asked()

    actor Asked {
        var urls: [String] = []
        var hasHeaders = false
        func add(_ request: URLRequest) {
            urls.append(request.url?.absoluteString ?? "")
            if request.allHTTPHeaderFields?.isEmpty == false { hasHeaders = true }
        }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        await asked.add(request)
        let url = try #require(request.url)
        let isIndex = url.path == "/planet"
        let body = isIndex ? Data(#"{"tiles":["\#(template)"]}"#.utf8) : tile
        return (body, try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)))
    }
}

struct NearbyStopsTests {
    @Test func readsThePointsOfTheWantedLayer() throws {
        let data = Tile.poi([[("name", "Çarşı"), ("class", "bus")]]) + Tile.poi([[("name", "Yol")]], layer: "roads")
        #expect(try MapTile.points(in: data, layer: "poi") == [MapTilePoint(x: 0.5, y: 0.5, texts: ["name": "Çarşı", "class": "bus"])])
        #expect(try MapTile.points(in: Data(), layer: "poi").isEmpty)
    }

    /// Points in the margin of a tile are negative.
    @Test func readsNegativePositions() throws {
        #expect(try MapTile.points(in: Tile.poi([[("name", "A")]], at: -1024), layer: "poi").first?.x == -0.25)
    }

    @Test func aCutTileIsAnErrorNotACrash() {
        let whole = Tile.poi([[("name", "Çarşı"), ("class", "bus")]])
        for length in 1..<whole.count { #expect(throws: MapTile.Malformed.self) { try MapTile.points(in: whole.prefix(length), layer: "poi") } }
    }

    @Test(arguments: [("bus", "bus_stop", "A", TransitMode.bus), ("railway", "tram_stop", "A", .tram), ("railway", "subway", "A", .metro), ("railway", "station", "Osmangazi Metro", .metro),
                      ("railway", "station", "Gar", .train), ("railway", "x", "A", .other), ("ferry_terminal", "", "A", .ferry)])
    func knowsTheKindOfAStop(_ kind: String, _ subclass: String, _ name: String, _ mode: TransitMode) {
        #expect(NearbyStopRules.mode(class: kind, subclass: subclass, name: name) == mode)
    }

    @Test func otherPlacesAreNoStops() { #expect(NearbyStopRules.mode(class: "shop", subclass: "bakery", name: "Metro Market") == nil) }

    @Test func theSameStopIsShownOnce() {
        let stops = [NearbyStop(name: "ÇARŞI  Durağı", mode: .bus, distanceM: 300), NearbyStop(name: "Çarşı Durağı", mode: .bus, distanceM: 120),
                     NearbyStop(name: "Çarşı Durağı", mode: .tram, distanceM: 200)]
        #expect(NearbyStopRules.group(stops) == [stops[1], stops[2]])
        #expect(NearbyStopRules.key("ISPARTA Işık", .bus) == NearbyStopRules.key("ısparta ışık", .bus))
    }

    @Test func busStopsAreLookedForCloserThanRail() {
        let tile = TileAddress(zoom: 14, x: 9500, y: 6150)
        let middle = tile.coordinate(x: 0.5, y: 0.5)
        let points = [MapTilePoint(x: 0.5, y: 0.5, texts: ["name": "Otobüs", "class": "bus"]), MapTilePoint(x: 0.5, y: 0.5, texts: ["name": "Tren", "class": "railway", "subclass": "station"])]
        #expect(NearbyStopRules.stops(points, tile: tile, latitude: middle.lat + 0.009, longitude: middle.lon).map(\.name) == ["Tren"])
        #expect(NearbyStopRules.stops(points, tile: tile, latitude: middle.lat, longitude: middle.lon).map(\.distanceM) == [0, 0])
    }

    @Test func asksOnlyTheMapHostAndSendsNothingElse() async throws {
        let server = TileServer(tile: Tile.poi([[("name", "Gar"), ("class", "railway"), ("subclass", "station")]]))
        let tile = TileAddress.around(latitude: 40.19, longitude: 29.06, radius: 0, zoom: 14)[0]
        let at = tile.coordinate(x: 0.5, y: 0.5)
        let stops = try await NearbyStopsClient(transport: server).stops(latitude: at.lat, longitude: at.lon)
        #expect(stops == [NearbyStop(name: "Gar", mode: .train, distanceM: 0)])
        let urls = await server.asked.urls
        #expect(urls.first == "https://tiles.openfreemap.org/planet")
        #expect(urls.contains("https://tiles.openfreemap.org/planet/20260101/14/\(tile.x)/\(tile.y).pbf"))
        #expect(await !server.asked.hasHeaders)
    }

    @Test func anotherHostIsRefused() async {
        let server = TileServer(template: "https://example.test/{z}/{x}/{y}.pbf", tile: Data())
        await #expect(throws: APIError.invalidResponse) { try await NearbyStopsClient(transport: server).stops(latitude: 41, longitude: 29) }
        #expect(await server.asked.urls.count == 1)
    }
}
