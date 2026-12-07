import Foundation

/// A form problem. The app shows its own text for each (string catalog keys `validation.*`).
public enum ValidationIssue: String, Sendable, Equatable, CaseIterable {
    case nameRequired
    case nameTooLong
    case nameInvalid
    case emailRequired
    case emailInvalid
    case passwordWeak
    case birthDateRequired
    case birthDateInvalid
    /// Under 18 (web `register.adultNote`).
    case underage
}

/// The same checks as the web (`kursbul-vue-ui/src/validation.ts`), which mirror the API
/// (`Text.PERSON_NAME`, `Text.EMAIL`, `PasswordService`, `AgePolicy`). The API always checks again;
/// these only show the message under the field before sending.
///
/// Lengths are counted in UTF-16 units, like JavaScript `length` and Java `String.length()`.
public enum FormValidation {
    public static let nameMaxLength = 100
    public static let emailMaxLength = 254
    public static let passwordMinLength = 10
    public static let passwordMaxLength = 128
    public static let minimumAge = 18

    /// Trim and collapse runs of white space (also no-break spaces) into one space, as the API does.
    public static func normalizeName(_ value: String) -> String {
        var scalars = String.UnicodeScalarView()
        var lastWasSpace = false
        for scalar in value.unicodeScalars {
            if isWhitespace(scalar) {
                if !lastWasSpace { scalars.append(" ") }
                lastWasSpace = true
            } else {
                scalars.append(scalar)
                lastWasSpace = false
            }
        }
        var result = String(scalars)
        while result.hasPrefix(" ") { result.removeFirst() }
        while result.hasSuffix(" ") { result.removeLast() }
        return result
    }

    /// Starts with a letter; then letters (any language, with accents), spaces, `'`, `’`, `-` and `.`.
    public static func checkName(_ value: String) -> ValidationIssue? {
        let name = normalizeName(value)
        if name.isEmpty { return .nameRequired }
        if name.utf16.count > nameMaxLength { return .nameTooLong }
        var scalars = name.unicodeScalars.makeIterator()
        guard let first = scalars.next(), isLetter(first) else { return .nameInvalid }
        while let scalar = scalars.next() {
            guard isLetter(scalar) || isMark(scalar) || allowedNamePunctuation.contains(scalar) else {
                return .nameInvalid
            }
        }
        return nil
    }

    /// One `@`, no white space, a dot inside the domain (`a@b` is refused), at most 254 characters.
    public static func checkEmail(_ value: String) -> ValidationIssue? {
        let email = trim(value)
        if email.isEmpty { return .emailRequired }
        if email.utf16.count > emailMaxLength { return .emailInvalid }
        let scalars = Array(email.unicodeScalars)
        if scalars.contains(where: isWhitespace) { return .emailInvalid }
        let parts = scalars.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty else { return .emailInvalid }
        let domain = Array(parts[1])
        // `[^@\s]+\.[^@\s]+`: a dot with at least one character before and after it.
        guard domain.count >= 3, domain.dropFirst().dropLast().contains(".") else { return .emailInvalid }
        return nil
    }

    /// 10 to 128 characters, at least one letter and one decimal digit.
    public static func checkNewPassword(_ value: String) -> ValidationIssue? {
        let length = value.utf16.count
        guard length >= passwordMinLength, length <= passwordMaxLength,
              value.unicodeScalars.contains(where: isLetter),
              value.unicodeScalars.contains(where: { $0.properties.generalCategory == .decimalNumber })
        else { return .passwordWeak }
        return nil
    }

    /// Nil `value` = not chosen yet, or an impossible day. Not before 1900, not after today, 18 or older.
    /// `today` should be `LocalDate.todayInIstanbul()` (the API's zone).
    public static func checkBirthDate(_ value: LocalDate?, today: LocalDate) -> ValidationIssue? {
        guard let birth = value else { return .birthDateRequired }
        if birth.year < 1900 || birth > today { return .birthDateInvalid }
        if adultDate(for: birth) > today { return .underage }
        return nil
    }

    // MARK: Helpers

    /// The 18th birthday. 29 February rolls over to 1 March, as JavaScript `new Date(y + 18, 1, 29)` does on the web.
    static func adultDate(for birth: LocalDate) -> LocalDate {
        let year = birth.year + minimumAge
        if let date = LocalDate(year: year, month: birth.month, day: birth.day) { return date }
        return LocalDate(year: year, month: birth.month + 1, day: 1) ?? birth
    }

    private static let allowedNamePunctuation: Set<Unicode.Scalar> = [" ", ".", "'", "\u{2019}", "-"]

    /// `\p{L}`
    static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
        default: return false
        }
    }

    /// `\p{M}`
    static func isMark(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return true
        default: return false
        }
    }

    /// JavaScript `\s` (and what `String.prototype.trim` removes).
    static func isWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            return true
        default:
            return false
        }
    }

    static func trim(_ value: String) -> String {
        var scalars = Array(value.unicodeScalars)
        while let first = scalars.first, isWhitespace(first) { scalars.removeFirst() }
        while let last = scalars.last, isWhitespace(last) { scalars.removeLast() }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }
}
