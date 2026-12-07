import XCTest
@testable import KursbulKit

/// The same cases as the web `src/validation.test.ts`.
final class ValidationTests: XCTestCase {
    private let today = LocalDate(year: 2026, month: 12, day: 6)!

    // MARK: Names

    func testAcceptsTurkishAndOtherLettersSpacesApostrophesHyphensDots() {
        for name in ["Ayşe", "Çağrı Öztürk", "O'Brien", "Jean-Luc", "Mehmet A.", "İpek", "D\u{2019}Angelo"] {
            XCTAssertNil(FormValidation.checkName(name), name)
        }
    }

    func testRefusesEmptyDigitsLeadingSymbolAndTooLong() {
        XCTAssertEqual(FormValidation.checkName("   "), .nameRequired)
        XCTAssertEqual(FormValidation.checkName("Ali2"), .nameInvalid)
        XCTAssertEqual(FormValidation.checkName("-Ali"), .nameInvalid)
        XCTAssertEqual(FormValidation.checkName(String(repeating: "a", count: 101)), .nameTooLong)
        XCTAssertNil(FormValidation.checkName(String(repeating: "a", count: 100)))
        XCTAssertEqual(FormValidation.checkName("<b>Ali</b>"), .nameInvalid)
        XCTAssertEqual(FormValidation.checkName("Ali\u{200B}"), .nameInvalid) // zero-width space
    }

    func testCollapsesSpacesLikeTheAPI() {
        XCTAssertEqual(FormValidation.normalizeName("  Ayşe   Nur "), "Ayşe Nur")
        XCTAssertEqual(FormValidation.normalizeName("Ayşe\u{00A0}\u{00A0}Nur"), "Ayşe Nur")
    }

    // MARK: Email

    func testEmail() {
        XCTAssertNil(FormValidation.checkEmail(" veli@example.com "))
        XCTAssertEqual(FormValidation.checkEmail(""), .emailRequired)
        XCTAssertEqual(FormValidation.checkEmail("   "), .emailRequired)
        for email in ["veli@", "veli@example", "a b@example.com", "a@@example.com", "@example.com", "veli@.com", "veli@example."] {
            XCTAssertEqual(FormValidation.checkEmail(email), .emailInvalid, email)
        }
        let tooLong = String(repeating: "a", count: 245) + "@example.com"
        XCTAssertEqual(FormValidation.checkEmail(tooLong), .emailInvalid)
    }

    // MARK: Password

    func testNewPasswordNeeds10To128WithLetterAndDigit() {
        XCTAssertNil(FormValidation.checkNewPassword("kursbul2026"))
        XCTAssertEqual(FormValidation.checkNewPassword("kısa1"), .passwordWeak)
        XCTAssertEqual(FormValidation.checkNewPassword("sadeceharfler"), .passwordWeak)
        XCTAssertEqual(FormValidation.checkNewPassword("1234567890"), .passwordWeak)
        XCTAssertEqual(FormValidation.checkNewPassword("a1" + String(repeating: "x", count: 127)), .passwordWeak)
        XCTAssertNil(FormValidation.checkNewPassword("a1" + String(repeating: "x", count: 126)))
    }

    // MARK: Birth date

    func testBirthDateNeedsFullDateNotInFutureAnd18OrOlder() {
        XCTAssertEqual(FormValidation.checkBirthDate(nil, today: today), .birthDateRequired)
        XCTAssertEqual(FormValidation.checkBirthDate(LocalDate(year: 2030, month: 1, day: 1), today: today), .birthDateInvalid)
        XCTAssertEqual(FormValidation.checkBirthDate(LocalDate(year: 1899, month: 12, day: 31), today: today), .birthDateInvalid)
        XCTAssertEqual(FormValidation.checkBirthDate(LocalDate(year: 2008, month: 12, day: 7), today: today), .underage)
        XCTAssertNil(FormValidation.checkBirthDate(LocalDate(year: 2008, month: 12, day: 6), today: today))
    }

    func testLeapDayBirthdayRollsToFirstOfMarchLikeTheWeb() {
        let leap = LocalDate(year: 2008, month: 2, day: 29)!
        XCTAssertEqual(FormValidation.adultDate(for: leap), LocalDate(year: 2026, month: 3, day: 1))
        XCTAssertEqual(FormValidation.checkBirthDate(leap, today: LocalDate(year: 2026, month: 2, day: 28)!), .underage)
        XCTAssertNil(FormValidation.checkBirthDate(leap, today: LocalDate(year: 2026, month: 3, day: 1)!))
    }
}
