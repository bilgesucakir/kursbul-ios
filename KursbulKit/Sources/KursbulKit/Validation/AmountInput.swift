import Foundation

/// Money the way a person writes it (web `duesForm.ts`, `parseAmount`).
public enum AmountInput {
    public enum Problem: Error, Equatable, Sendable { case empty, invalid, zero, tooLarge, decimals }

    public static let most: Decimal = 1_000_000

    /// "1250,50", "1250.50", "1.250,50", "1,250.50", "1.800", "1800 TL". With both marks the last one is the decimal mark; one mark
    /// followed by exactly three digits is a thousands mark ("1.800" is 1800). At most two decimals, above 0.
    public static func read(_ typed: String) -> Result<Decimal, Problem> {
        var text = typed.filter { !$0.isWhitespace }
        for sign in ["tl", "₺"] where text.lowercased().hasSuffix(sign) { text.removeLast(sign.count) }
        if text.hasPrefix("₺") { text.removeFirst() }
        guard !text.isEmpty else { return .failure(.empty) }
        guard text.allSatisfy({ "0123456789.,".contains($0) }) else { return .failure(.invalid) }

        var whole = text, cents = ""
        if let dot = text.lastIndex(of: "."), let comma = text.lastIndex(of: ",") {
            let at = max(dot, comma)
            let thousands: Character = text[at] == "." ? "," : "."
            let left = String(text[..<at])
            guard !left.contains(text[at]), grouped(left, by: thousands) else { return .failure(.invalid) }
            whole = left.filter { $0 != thousands }
            cents = String(text[text.index(after: at)...])
        } else if let mark = text.first(where: { $0 == "." || $0 == "," }) {
            let parts = text.split(separator: mark, omittingEmptySubsequences: false).map(String.init)
            if parts.count > 2 || parts[parts.count - 1].count == 3 {
                guard grouped(text, by: mark) else { return .failure(.invalid) }
                whole = parts.joined()
            } else {
                whole = parts[0]
                cents = parts[1]
                guard !cents.isEmpty else { return .failure(.invalid) }
            }
        }
        guard whole.count <= 9 else { return .failure(.tooLarge) }
        guard let value = Decimal(string: "\(whole.isEmpty ? "0" : whole).\(cents.isEmpty ? "0" : cents)", locale: Locale(identifier: "en_US_POSIX"))
        else { return .failure(.invalid) }
        guard value <= most else { return .failure(.tooLarge) }
        guard cents.count <= 2 else { return .failure(.decimals) }
        guard value > 0 else { return .failure(.zero) }
        return .success(value)
    }

    /// "1800" or "1250,5" for a field.
    public static func text(_ amount: Decimal?, decimalMark: String) -> String {
        guard let amount else { return "" }
        return "\(amount)".replacingOccurrences(of: ".", with: decimalMark)
    }

    private static func grouped(_ digits: String, by mark: Character) -> Bool {
        let parts = digits.split(separator: mark, omittingEmptySubsequences: false)
        return parts.count >= 2 && (1...3).contains(parts[0].count) && parts[0].first != "0" && parts.dropFirst().allSatisfy { $0.count == 3 }
    }
}
