import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@Suite struct PushTapTests {
    private let id = UUID(), other = UUID()

    private func tap(_ type: String, _ more: [String: String], side: String = "user") -> PushTap? {
        PushTap(userInfo: ["notificationId": id.uuidString, "type": type, "side": side, "aps": ["alert": "x"]].merging(more) { $1 })
    }

    @Test func aPushOpensThePageOfItsRow() {
        #expect(tap("NEW_MESSAGE", ["conversationId": other.uuidString])?.notification.target == .conversation(other))
        #expect(tap("APPLICATION_STATUS", ["applicationId": other.uuidString])?.notification.target == .application(other))
        #expect(tap("NEW_ANNOUNCEMENT", ["courseId": other.uuidString])?.notification.target == .courseSpace(other, .announcements))
        #expect(tap("DUES_REMINDER", ["courseId": other.uuidString])?.notification.target == .courseSpace(other, .dues))
        #expect(tap("NEW_COURSE_MATCH", ["courseId": other.uuidString])?.notification.target == .course(other))
    }

    @Test func theWeeklyListAndNewTypesLeadNowhereOnTheirOwn() {
        let digest = tap("NEW_COURSE_MATCH", ["courseCount": "4"])
        #expect(digest != nil && digest?.notification.target == nil)
        let new = tap("SOMETHING_NEW", [:])
        #expect(new != nil && new?.notification.target == nil)
    }

    @Test func theSideComesFromTheData() {
        #expect(tap("NEW_APPLICATION", [:], side: "manager")?.isManager == true)
        #expect(tap("NEW_MESSAGE", [:])?.isManager == false)
    }

    @Test func otherPushesAreIgnored() {
        #expect(PushTap(userInfo: ["aps": ["alert": "x"]]) == nil)
        #expect(PushTap(userInfo: ["notificationId": "7", "type": "NEW_MESSAGE"]) == nil)
        #expect(PushTap(userInfo: ["notificationId": id.uuidString]) == nil)
    }
}

/// Records what happened, in order: calls to the API and to the push service.
private final class Journal: HTTPTransport, @unchecked Sendable {
    static let account = UUID(), device = UUID()
    private let lock = NSLock()
    private var lines: [String] = []
    private let deviceDelay: Duration
    init(deviceDelay: Duration = .zero) { self.deviceDelay = deviceDelay }

    var entries: [String] { lock.withLock { lines } }
    func add(_ line: String) { lock.withLock { lines.append(line) } }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let path = request.url!.path, method = request.httpMethod ?? ""
        var json = "{}", status = 200
        if path.hasSuffix("/auth/login") {
            json = #"{"accessToken":"a","refreshToken":"r","accessTokenExpiresIn":900,"accountId":"\#(Self.account)","emailVerified":true}"#
        } else if path.contains("/devices") {
            add("\(method) \(path.components(separatedBy: "/").suffix(method == "DELETE" ? 2 : 1).joined(separator: "/"))")
            try await Task.sleep(for: deviceDelay)
            json = #"{"id":"\#(Self.device)","platform":"IOS"}"#
            if method == "DELETE" { status = 204; json = "" }
        }
        return (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

@MainActor
private final class FakeMessaging: PushMessaging {
    let journal: Journal
    var isConfigured = true
    var unregisters = true
    var onInstallationId: ((String) -> Void)?
    init(_ journal: Journal) { self.journal = journal }
    func register() async { journal.add("register"); onInstallationId?("fid") }
    func unregister() async -> Bool { journal.add("unregister"); return unregisters }
}

@MainActor
@Suite struct PushRegistrationTests {
    private let removed = "DELETE devices/\(Journal.device.uuidString.lowercased())"

    private func make(_ journal: Journal, limit: Duration = .seconds(4)) async throws -> (PushRegistration, FakeMessaging) {
        let api = APIClient(baseURL: URL(string: "https://api.example.test")!, transport: journal,
                            tokenStore: InMemoryTokenStore(), deviceLabel: "test")
        try await api.signIn(email: "veli@example.test", password: "made-up")
        let messaging = FakeMessaging(journal)
        let store = try #require(UserDefaults(suiteName: "push-\(UUID().uuidString)"))
        return (PushRegistration(api: api, messaging: messaging, store: store, signOutLimit: limit), messaging)
    }

    private func lower(_ journal: Journal) -> [String] {
        journal.entries.map { $0.hasPrefix("DELETE") ? "DELETE " + $0.dropFirst(7).lowercased() : $0 }
    }

    @Test func signInRegistersAndSignOutRemovesTheDeviceFirst() async throws {
        let journal = Journal()
        let (push, _) = try await make(journal)
        push.signedIn(Journal.account)
        await push.settled()
        #expect(lower(journal) == ["register", "POST devices"])
        await push.signingOut()
        push.signedOut()
        await push.settled()
        #expect(lower(journal) == ["register", "POST devices", removed, "unregister"])
    }

    @Test func aSessionThatEndedOnlyUnregisters() async throws {
        let journal = Journal()
        let (push, _) = try await make(journal)
        push.signedIn(Journal.account)
        await push.settled()
        push.signedOut()
        await push.settled()
        #expect(lower(journal) == ["register", "POST devices", "unregister"])
    }

    @Test func aFailedUnregisterIsTriedAgainAndNothingRunsWithoutARegistration() async throws {
        let journal = Journal()
        let (push, messaging) = try await make(journal)
        push.signedOut()
        await push.settled()
        #expect(journal.entries.isEmpty)
        push.signedIn(Journal.account)
        await push.settled()
        messaging.unregisters = false
        push.signedOut()
        await push.settled()
        messaging.unregisters = true
        push.signedOut()
        await push.settled()
        push.signedOut()
        await push.settled()
        #expect(journal.entries.filter { $0 == "unregister" }.count == 2)
    }

    @Test func aQuickSignInAfterSignOutEndsRegistered() async throws {
        let journal = Journal()
        let (push, _) = try await make(journal)
        push.signedIn(Journal.account)
        await push.settled()
        push.signedOut()
        push.signedIn(Journal.account)
        await push.settled()
        #expect(journal.entries.last { $0.hasSuffix("register") } == "register")
    }

    @Test func aSlowApiDoesNotHoldTheSignOut() async throws {
        let journal = Journal(deviceDelay: .seconds(20))
        let (push, _) = try await make(journal, limit: .milliseconds(200))
        push.signedIn(Journal.account)
        try await Task.sleep(for: .milliseconds(100))
        let start = ContinuousClock.now
        await push.signingOut()
        #expect(ContinuousClock.now - start < .seconds(5))
        await push.settled()
        #expect(journal.entries.last == "unregister")
    }

    @Test func withoutTheFirebaseFileNothingHappens() async throws {
        let journal = Journal()
        let (push, messaging) = try await make(journal)
        messaging.isConfigured = false
        push.signedIn(Journal.account)
        await push.settled()
        await push.signingOut()
        push.signedOut()
        await push.settled()
        #expect(journal.entries.isEmpty)
    }
}
