import Foundation

/// The points of one layer of a Mapbox vector tile (MVT 2, protobuf): only what the stop suggestions read.
struct MapTilePoint: Equatable {
    /// 0 to 1 inside the tile, from its top left corner.
    let x: Double
    let y: Double
    /// Text attributes only.
    let texts: [String: String]
}

enum MapTile {
    struct Malformed: Error {}

    /// A tile comes from outside, so every length is checked before it is used.
    static func points(in data: Data, layer wanted: String) throws -> [MapTilePoint] {
        var found: [MapTilePoint] = []
        var tile = Reader(bytes: [UInt8](data))
        while let field = try tile.next() {
            guard field.number == 3, case .bytes(let layer) = field.value else { continue }
            found += try points(layer: layer, wanted: wanted)
        }
        return found
    }

    private static func points(layer bytes: ArraySlice<UInt8>, wanted: String) throws -> [MapTilePoint] {
        var name = ""
        var keys: [String] = []
        var values: [String?] = []
        var features: [ArraySlice<UInt8>] = []
        var extent = 4096.0
        var reader = Reader(bytes: bytes)
        while let field = try reader.next() {
            switch (field.number, field.value) {
            case (1, .bytes(let text)): name = string(text)
            case (2, .bytes(let feature)): features.append(feature)
            case (3, .bytes(let key)): keys.append(string(key))
            case (4, .bytes(let value)): values.append(try text(value))
            case (5, .varint(let size)) where size > 0: extent = Double(size)
            default: break
            }
        }
        guard name == wanted else { return [] }
        return try features.compactMap { try point($0, keys: keys, values: values, extent: extent) }
    }

    private static func text(_ bytes: ArraySlice<UInt8>) throws -> String? {
        var reader = Reader(bytes: bytes)
        while let field = try reader.next() {
            if field.number == 1, case .bytes(let text) = field.value { return string(text) }
        }
        return nil
    }

    private static func point(_ bytes: ArraySlice<UInt8>, keys: [String], values: [String?], extent: Double) throws -> MapTilePoint? {
        var tags: [UInt64] = []
        var geometry: [UInt64] = []
        var isPoint = false
        var reader = Reader(bytes: bytes)
        while let field = try reader.next() {
            switch (field.number, field.value) {
            case (2, .bytes(let packed)): tags = try Reader.varints(packed)
            case (3, .varint(let type)): isPoint = type == 1
            case (4, .bytes(let packed)): geometry = try Reader.varints(packed)
            default: break
            }
        }
        // MoveTo (command 1), then the zigzag x and y of the first point.
        guard isPoint, geometry.count >= 3, geometry[0] & 7 == 1 else { return nil }
        var texts: [String: String] = [:]
        for pair in stride(from: 0, to: tags.count - 1, by: 2) {
            guard tags[pair] < UInt64(keys.count), tags[pair + 1] < UInt64(values.count) else { throw Malformed() }
            if let value = values[Int(tags[pair + 1])] { texts[keys[Int(tags[pair])]] = value }
        }
        return MapTilePoint(x: Double(unzigzag(geometry[1])) / extent, y: Double(unzigzag(geometry[2])) / extent, texts: texts)
    }

    private static func unzigzag(_ n: UInt64) -> Int64 { Int64(bitPattern: n >> 1) ^ -Int64(bitPattern: n & 1) }
    private static func string(_ bytes: ArraySlice<UInt8>) -> String { String(decoding: bytes, as: UTF8.self) }

    private struct Reader {
        enum Value { case varint(UInt64), bytes(ArraySlice<UInt8>), skipped }

        private let bytes: ArraySlice<UInt8>
        private var at: Int

        init(bytes: ArraySlice<UInt8>) {
            self.bytes = bytes
            at = bytes.startIndex
        }

        init(bytes: [UInt8]) { self.init(bytes: bytes[...]) }

        /// Nil at the end.
        mutating func next() throws -> (number: UInt64, value: Value)? {
            guard at < bytes.endIndex else { return nil }
            let key = try varint()
            switch key & 7 {
            case 0: return (key >> 3, .varint(try varint()))
            case 1: return (key >> 3, try skip(8))
            case 2:
                let length = try varint()
                guard length <= UInt64(bytes.endIndex - at) else { throw Malformed() }
                let start = at
                at += Int(length)
                return (key >> 3, .bytes(bytes[start..<at]))
            case 5: return (key >> 3, try skip(4))
            default: throw Malformed()
            }
        }

        private mutating func skip(_ count: Int) throws -> Value {
            guard count <= bytes.endIndex - at else { throw Malformed() }
            at += count
            return .skipped
        }

        private mutating func varint() throws -> UInt64 {
            var result: UInt64 = 0
            for shift in stride(from: UInt64(0), to: 70, by: 7) {
                guard at < bytes.endIndex else { throw Malformed() }
                let byte = bytes[at]
                at += 1
                result |= UInt64(byte & 0x7F) << shift
                if byte & 0x80 == 0 { return result }
            }
            throw Malformed()
        }

        static func varints(_ packed: ArraySlice<UInt8>) throws -> [UInt64] {
            var reader = Reader(bytes: packed)
            var all: [UInt64] = []
            while reader.at < packed.endIndex { all.append(try reader.varint()) }
            return all
        }
    }
}
