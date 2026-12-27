import KursbulKit
import UIKit
import XCTest
@testable import Kursbul

final class CourseTextTests: XCTestCase {
    func testDaysWithTheSameStartShareTheTime() {
        let names = Calendar.current.shortWeekdaySymbols
        let slots = [ScheduleSlotResponse(dayOfWeek: 7, startTime: "14:00:00"),
                     ScheduleSlotResponse(dayOfWeek: 3, startTime: "17:00:00"),
                     ScheduleSlotResponse(dayOfWeek: 1, startTime: "17:00:00")]
        // Day 1 is Monday, day 7 is Sunday; `shortWeekdaySymbols` starts on Sunday.
        XCTAssertEqual(scheduleText(slots), "\(names[1]), \(names[3]) 17:00, \(names[0]) 14:00")
        XCTAssertNil(scheduleText([]))
        XCTAssertNil(scheduleText(nil))
    }

    func testInitials() {
        XCTAssertEqual(initials("Örnek Spor ve Sanat"), "ÖS")
        XCTAssertEqual(initials("izmir 1. kulüp"), "İK")
        XCTAssertEqual(initials(""), "")
    }

    /// The bundled font is found under the names `KursbulFont` uses; a wrong name silently falls back to the system font.
    func testFigtreeIsBundled() {
        for name in ["Regular", "SemiBold", "Bold", "ExtraBold", "Black"] {
            XCTAssertNotNil(UIFont(name: "Figtree-\(name)", size: 17), name)
        }
    }
}
