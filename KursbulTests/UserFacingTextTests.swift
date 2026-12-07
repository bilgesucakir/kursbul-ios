import KursbulKit
import XCTest
@testable import Kursbul

/// Every form problem and the common errors have a text in the string catalog.
final class UserFacingTextTests: XCTestCase {
    func testEveryValidationIssueHasACatalogKey() {
        for issue in ValidationIssue.allCases {
            XCTAssertTrue(issue.message.key.hasPrefix("validation."), "\(issue)")
        }
    }

    func testErrorsMapToOwnTexts() {
        XCTAssertEqual(APIError.network(.offline).message.key, "error.offline")
        XCTAssertEqual(APIError.notSignedIn.message.key, "error.sessionExpired")
        XCTAssertEqual(APIError.server(ServerError(status: 409, code: .staleVersion)).message.key, "error.staleVersion")
        XCTAssertEqual(APIError.server(ServerError(status: 400, code: "SOMETHING_NEW")).message.key, "error.generic")
    }
}
