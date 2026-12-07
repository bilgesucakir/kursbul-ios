import Foundation

/// A string enum from the API that decodes a value it does not know to `.unknown` instead of failing,
/// so a new API value never breaks a whole answer. Encoding writes the raw value.
public protocol UnknownCaseCodable: RawRepresentable, Codable, Sendable, Hashable where RawValue == String {
    static var unknown: Self { get }
}

extension UnknownCaseCodable {
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .unknown
    }
    // Encoding uses the standard library's `RawRepresentable` encoding (the raw string).
}
