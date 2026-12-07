import Foundation

/// The JSON coders for the API. Dates are ISO-8601 instants (Java `Instant`, e.g. `2026-12-07T09:15:30.123456Z`,
/// any number of fractional digits or none); calendar days (`LocalDate`) are their own type, see `LocalDate`.
/// A new coder per call: `JSONEncoder` / `JSONDecoder` are classes and are not shared across tasks.
public enum JSONCoding {
    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = InstantFormat.parse(text) else {
                // The value is not repeated in the message (it may be personal data).
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an ISO-8601 instant")
            }
            return date
        }
        return decoder
    }

    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(InstantFormat.format(date))
        }
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

/// ISO-8601 instants without `DateFormatter` (not `Sendable`, and its fractional-second support differs by platform).
public enum InstantFormat {
    /// Parses `YYYY-MM-DDTHH:MM:SS[.fraction](Z|±HH:MM|±HHMM)`. Returns nil for anything else.
    public static func parse(_ text: String) -> Date? {
        let b = Array(text.utf8)
        guard b.count >= 20 else { return nil }

        func number(_ range: Range<Int>) -> Int? {
            guard range.upperBound <= b.count else { return nil }
            var value = 0
            for i in range {
                let c = b[i]
                guard c >= 0x30, c <= 0x39 else { return nil }
                value = value * 10 + Int(c - 0x30)
            }
            return value
        }

        guard let year = number(0..<4), b[4] == 0x2D,
              let month = number(5..<7), b[7] == 0x2D,
              let day = number(8..<10), b[10] == 0x54 || b[10] == 0x74,
              let hour = number(11..<13), b[13] == 0x3A,
              let minute = number(14..<16), b[16] == 0x3A,
              let second = number(17..<19)
        else { return nil }

        guard (1...12).contains(month), day >= 1, day <= CivilCalendar.daysInMonth(year: year, month: month),
              hour < 24, minute < 60, second < 60
        else { return nil }

        var i = 19
        var nanoseconds = 0
        if i < b.count, b[i] == 0x2E {
            i += 1
            let start = i
            var digits = 0
            while i < b.count, b[i] >= 0x30, b[i] <= 0x39 {
                if digits < 9 {
                    nanoseconds = nanoseconds * 10 + Int(b[i] - 0x30)
                    digits += 1
                }
                i += 1
            }
            guard i > start else { return nil }
            while digits < 9 {
                nanoseconds *= 10
                digits += 1
            }
        }

        guard i < b.count else { return nil }
        var offsetSeconds = 0
        switch b[i] {
        case 0x5A, 0x7A: // Z z
            i += 1
        case 0x2B, 0x2D: // + -
            let sign = b[i] == 0x2B ? 1 : -1
            i += 1
            guard let offsetHour = number(i..<(i + 2)) else { return nil }
            i += 2
            if i < b.count, b[i] == 0x3A { i += 1 }
            guard let offsetMinute = number(i..<(i + 2)), offsetHour < 24, offsetMinute < 60 else { return nil }
            i += 2
            offsetSeconds = sign * (offsetHour * 3600 + offsetMinute * 60)
        default:
            return nil
        }
        guard i == b.count else { return nil }

        let days = CivilCalendar.daysFromCivil(year: year, month: month, day: day)
        let seconds = days * 86_400 + hour * 3600 + minute * 60 + second - offsetSeconds
        return Date(timeIntervalSince1970: TimeInterval(seconds) + TimeInterval(nanoseconds) / 1_000_000_000)
    }

    /// `YYYY-MM-DDTHH:MM:SS.mmmZ` in UTC.
    public static func format(_ date: Date) -> String {
        let interval = date.timeIntervalSince1970
        var totalMilliseconds = Int((interval * 1000).rounded(.down))
        let milliseconds = ((totalMilliseconds % 1000) + 1000) % 1000
        totalMilliseconds -= milliseconds
        let totalSeconds = totalMilliseconds / 1000
        var days = totalSeconds / 86_400
        var secondsOfDay = totalSeconds % 86_400
        if secondsOfDay < 0 {
            secondsOfDay += 86_400
            days -= 1
        }
        let (year, month, day) = CivilCalendar.civilFromDays(days)
        return pad(year, 4) + "-" + pad(month, 2) + "-" + pad(day, 2) + "T"
            + pad(secondsOfDay / 3600, 2) + ":" + pad(secondsOfDay % 3600 / 60, 2) + ":" + pad(secondsOfDay % 60, 2)
            + "." + pad(milliseconds, 3) + "Z"
    }

    private static func pad(_ value: Int, _ width: Int) -> String {
        let text = String(value)
        return text.count >= width ? text : String(repeating: "0", count: width - text.count) + text
    }
}

/// Proleptic Gregorian day arithmetic (H. Hinnant's algorithms), no `Calendar` needed.
enum CivilCalendar {
    static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 2: return isLeapYear(year) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// Days since 1970-01-01.
    static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let m = month > 2 ? month - 3 : month + 9
        let dayOfYear = (153 * m + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    static func civilFromDays(_ days: Int) -> (year: Int, month: Int, day: Int) {
        let z = days + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let mp = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * mp + 2) / 5 + 1
        let month = mp < 10 ? mp + 3 : mp - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return (year, month, day)
    }
}
