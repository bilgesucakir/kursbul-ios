import Foundation
import XCTest
@testable import KursbulKit

@MainActor
final class SocialSignupViewModelTests: XCTestCase {
    private let prefill = SignupPrefill(signupToken: "TOKEN", email: "ayse@example.com", firstName: "Ayşe", lastName: nil)
    private let clock = TestClock()

    private var versions: LegalVersions {
        let doc = #"{"version":"%@","urlTr":"https://x.test/tr","urlEn":"https://x.test/en"}"#
        let json = """
        {"terms":\(String(format: doc, "T-1")),"privacy":\(String(format: doc, "P-1")),"healthConsent":\(String(format: doc, "H-1")),
         "guardian":\(String(format: doc, "G-1")),"cookies":\(String(format: doc, "C-1"))}
        """
        return try! JSONDecoder().decode(LegalVersions.self, from: Data(json.utf8))
    }

    private func makeModel(captured: RequestBox = RequestBox(), answer: @escaping @Sendable () throws -> SocialSignInResponse = { .unknown },
                           signedIn: @escaping @MainActor (SignedInAccount) async -> Void = { _ in }) -> SocialSignupViewModel {
        let versions = self.versions
        let clock = self.clock
        return SocialSignupViewModel(
            prefill: prefill, deviceLabel: "iOS app (iPhone)", now: { clock.now },
            loadVersions: { versions },
            complete: { request in captured.value = request; return try answer() },
            begin: { SignedInAccount(accountId: $0.accountId, emailVerified: $0.emailVerified) },
            onSignedIn: signedIn)
    }

    private func fill(_ model: SocialSignupViewModel) {
        model.firstName = "Ayşe"
        model.lastName = "Yılmaz"
        model.birthDate = LocalDate(year: 1990, month: 5, day: 4)
        model.acceptedTerms = true
        model.acceptedPrivacy = true
    }

    func testPrefillComesFromGoogle() {
        let model = makeModel()
        XCTAssertEqual(model.firstName, "Ayşe")
        XCTAssertEqual(model.lastName, "")
        XCTAssertEqual(model.email, "ayse@example.com")
    }

    func testSubmitSendsTokenVersionsAndSignsIn() async {
        let box = RequestBox()
        var received: SignedInAccount?
        let auth = AuthResponse(accessToken: "A", refreshToken: "R", accessTokenExpiresIn: 900, accountId: Fixture.accountId, emailVerified: true)
        let model = makeModel(captured: box, answer: { .session(auth) }, signedIn: { received = $0 })
        fill(model)
        model.accountType = .providerManager
        await model.submit()

        XCTAssertEqual(received?.accountId, Fixture.accountId)
        XCTAssertNil(model.failure)
        let request = box.value
        XCTAssertEqual(request?.signupToken, "TOKEN")
        XCTAssertEqual(request?.acceptedTermsVersion, "T-1")
        XCTAssertEqual(request?.acceptedPrivacyVersion, "P-1")
        XCTAssertEqual(request?.accountType, .providerManager)
        XCTAssertEqual(request?.lastName, "Yılmaz")
    }

    func testConsentsAreRequired() async {
        let box = RequestBox()
        let model = makeModel(captured: box)
        fill(model)
        model.acceptedPrivacy = false
        await model.submit()
        XCTAssertEqual(model.failure, .consentsMissing)
        XCTAssertNil(box.value)
    }

    func testUnderageAndMissingNameAreStoppedLocally() async {
        let box = RequestBox()
        let model = makeModel(captured: box)
        fill(model)
        model.birthDate = LocalDate(year: LocalDate.todayInIstanbul(now: clock.now).year - 10, month: 1, day: 1)
        await model.submit()
        XCTAssertEqual(model.failure, .invalid(.underage))

        model.birthDate = LocalDate(year: 1990, month: 5, day: 4)
        model.lastName = "  "
        await model.submit()
        XCTAssertEqual(model.failure, .invalid(.nameRequired))
        XCTAssertNil(box.value)
    }

    func testTheBirthDateStartsEmptyAndIsAskedFor() async {
        let box = RequestBox()
        let model = makeModel(captured: box)
        XCTAssertNil(model.birthDate)
        fill(model)
        model.birthDate = nil
        await model.submit()
        XCTAssertEqual(model.failure, .invalid(.birthDateRequired))
        XCTAssertNil(box.value)
    }

    func testServerCodesMap() async {
        let cases: [(ErrorCode, SocialSignupFailure)] = [(.invalidSignupToken, .signupExpired), (.accountExists, .accountExists),
                                                          (.identityInUse, .accountExists), (.underage, .invalid(.underage))]
        for (code, expected) in cases {
            let model = makeModel(answer: { throw APIError.server(ServerError(status: 400, code: code)) })
            fill(model)
            await model.submit()
            XCTAssertEqual(model.failure, expected, "\(code)")
        }
    }
}

final class RequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: SocialCompleteRequest?
    var value: SocialCompleteRequest? {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}
