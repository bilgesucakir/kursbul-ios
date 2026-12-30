import Foundation
import Observation

// The account area (web `views/account/*`, API docs 13, 17, 20, 21): profile, notification switches, interests,
// blocked kurums, security, sign-in methods, data export and deletion. Never `/me`: the account id is in the path.

/// Any JSON value. Used to keep the data export as the API sent it, without knowing its shape.
public enum JSONValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    /// Readable JSON text, keys sorted, for the file the person saves.
    public func prettyData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

/// One email switch of doc 20. `type` stays a string so a new type from the API does not break the list.
public struct NotificationPreference: Codable, Sendable, Equatable {
    public let type: String
    public let channel: String
    public var enabled: Bool

    public init(type: String, channel: String, enabled: Bool) {
        self.type = type
        self.channel = channel
        self.enabled = enabled
    }
}

public struct NotificationPreferences: Codable, Sendable, Equatable {
    public let preferences: [NotificationPreference]
}

/// A kurum this user blocked in chat (doc 21). Unblock goes through the thread.
public struct BlockedProvider: Decodable, Sendable, Equatable, Identifiable {
    public let providerId: UUID
    public let providerName: String
    public let conversationId: UUID
    public let blockedAt: Date

    public var id: UUID { conversationId }
}

/// A branch of the reference lists (`GET /reference/branches?type=`).
public struct ReferenceBranch: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let slug: String
    public let type: String
    public let nameTr: String
    public let nameEn: String
    public let featured: Bool?
    public let subBranches: [SubBranch]?

    public struct SubBranch: Decodable, Sendable, Equatable, Identifiable {
        public let id: Int
        public let nameTr: String
        public let nameEn: String
    }
}

/// A branch this user follows (doc 17).
public struct BranchInterest: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let slug: String
    public let nameTr: String
    public let nameEn: String
    public let type: String
}

struct BranchInterestsRequest: Encodable, Sendable {
    let branchIds: [Int]
}

struct LinkGoogleRequest: Encodable, Sendable, CustomStringConvertible {
    let idToken: String
    var description: String { "LinkGoogleRequest(hidden)" }
}

struct LinkAppleRequest: Encodable, Sendable, CustomStringConvertible {
    let identityToken: String
    let rawNonce: String
    let authorizationCode: String?
    var description: String { "LinkAppleRequest(hidden)" }
}

struct SavePreferencesRequest: Encodable, Sendable {
    let preferences: [NotificationPreference]
}

public enum AccountSettingsAPI {
    private static func path(_ accountId: UUID, _ rest: String...) -> [String] {
        ["accounts", accountId.pathSegment] + rest
    }

    public static func linkGoogle(_ accountId: UUID, idToken: String) -> Endpoint<IdentityResponse> {
        Endpoint(.post, path(accountId, "identities", "google"), body: RequestBody(LinkGoogleRequest(idToken: idToken)))
    }

    public static func linkApple(_ accountId: UUID, credential: AppleCredential, nonce: AppleNonce) -> Endpoint<IdentityResponse> {
        let request = LinkAppleRequest(
            identityToken: credential.identityToken, rawNonce: nonce.raw, authorizationCode: credential.authorizationCode)
        return Endpoint(.post, path(accountId, "identities", "apple"), body: RequestBody(request))
    }

    /// "Download my data": 5 a day (429).
    public static func dataExport(_ accountId: UUID) -> Endpoint<JSONValue> {
        Endpoint(.get, path(accountId, "data-export"))
    }

    public static func notificationPreferences(_ accountId: UUID) -> Endpoint<NotificationPreferences> {
        Endpoint(.get, path(accountId, "notification-preferences"))
    }

    public static func savePreferences(_ accountId: UUID, _ preferences: [NotificationPreference]) -> Endpoint<NotificationPreferences> {
        Endpoint(.put, path(accountId, "notification-preferences"), body: RequestBody(SavePreferencesRequest(preferences: preferences)))
    }

    public static func blocks(_ accountId: UUID) -> Endpoint<[BlockedProvider]> {
        Endpoint(.get, path(accountId, "blocks"))
    }

    public static func unblock(_ accountId: UUID, conversationId: UUID) -> Endpoint<EmptyResponse> {
        Endpoint(.post, path(accountId, "conversations", conversationId.pathSegment, "unblock"))
    }

    public static func branchInterests(_ accountId: UUID) -> Endpoint<[BranchInterest]> {
        Endpoint(.get, path(accountId, "branch-interests"))
    }

    /// Replaces the whole set; at most 20.
    public static func setBranchInterests(_ accountId: UUID, _ ids: [Int]) -> Endpoint<[BranchInterest]> {
        Endpoint(.put, path(accountId, "branch-interests"), body: RequestBody(BranchInterestsRequest(branchIds: ids)))
    }

    public static func branches(type: String) -> Endpoint<[ReferenceBranch]> {
        Endpoint(.get, ["reference", "branches"], query: [QueryItem("type", type)], requiresAuth: false)
    }
}

/// The email switches the web shows (`AccountNotificationsView`): which ones depend on the account type.
public enum NotificationSwitches {
    public static func types(for accountType: AccountType) -> [String] {
        accountType == .providerManager
            ? ["NEW_APPLICATION", "APPLICATION_STATUS", "NEW_MESSAGE"]
            : ["APPLICATION_STATUS", "TRYOUT_INVITE", "NEW_MESSAGE"]
    }

    /// The weekly list of new courses in the branches a user follows. It is a push, and on until the person turns it off (doc 20).
    public static let weekly = "NEW_COURSE_MATCH"
}

// MARK: Models

/// A list with actions on its rows (sessions, sign-in methods, blocked kurums).
@MainActor
@Observable
public final class ManagedListModel<Item: Sendable> {
    public private(set) var state: ResourceState<[Item]> = .loading
    public private(set) var isBusy = false
    public private(set) var actionError: APIError?

    @ObservationIgnored private let fetch: @Sendable () async throws -> [Item]
    @ObservationIgnored private var started = false

    public init(fetch: @escaping @Sendable () async throws -> [Item]) {
        self.fetch = fetch
    }

    public func loadIfNeeded() async {
        guard !started else { return }
        started = true
        await load()
    }

    public func load() async {
        do {
            state = .loaded(try await fetch())
        } catch let error as APIError where error.status == 403 {
            state = .forbidden(error.code ?? .forbidden)
        } catch is CancellationError {
            started = false
        } catch {
            state = .failed
        }
    }

    public func clearActionError() { actionError = nil }

    /// Runs one action; on success the list is read again. Returns whether it worked.
    @discardableResult
    public func run(_ action: @Sendable () async throws -> Void) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        actionError = nil
        defer { isBusy = false }
        do {
            try await action()
            await load()
            return true
        } catch let error as APIError {
            actionError = error
        } catch {}
        return false
    }
}

/// Ad, soyad, telefon (web `AccountProfileView`). The home location is sent back as it is; the language is left out.
@MainActor
@Observable
public final class ProfileFormModel {
    public var firstName: String
    public var lastName: String
    public var phone: String
    /// Home location (doc 17): city and district go together; nil clears all three.
    public var homeCityId: Int?
    public var homeDistrictId: Int?
    public var homeNeighborhoodId: Int?
    /// The language of every email to the account (doc 13). The app's own language follows iOS.
    public var language: AccountLanguage
    public private(set) var firstNameIssue: ValidationIssue?
    public private(set) var lastNameIssue: ValidationIssue?
    public private(set) var isSaving = false
    public private(set) var saved = false
    public private(set) var error: APIError?
    public private(set) var account: AccountResponse

    @ObservationIgnored private let api: APIClient

    public init(api: APIClient, account: AccountResponse) {
        self.api = api
        self.account = account
        self.firstName = account.firstName
        self.lastName = account.lastName
        self.phone = account.phone ?? ""
        self.homeCityId = account.homeCityId
        self.homeDistrictId = account.homeDistrictId
        self.homeNeighborhoodId = account.homeNeighborhoodId
        self.language = account.language == .en ? .en : .tr
    }

    /// A city without a district is not sent (400 `HOME_LOCATION_INCOMPLETE`).
    public var homeLocationIncomplete: Bool { (homeCityId == nil) != (homeDistrictId == nil) }

    public var hasChanges: Bool {
        firstName != account.firstName || lastName != account.lastName || phone.trimmingCharacters(in: .whitespaces) != (account.phone ?? "")
            || homeCityId != account.homeCityId || homeDistrictId != account.homeDistrictId
            || homeNeighborhoodId != account.homeNeighborhoodId || language != (account.language == .en ? .en : .tr)
    }

    public func save() async {
        guard !isSaving else { return }
        saved = false
        error = nil
        firstNameIssue = FormValidation.checkName(firstName)
        lastNameIssue = FormValidation.checkName(lastName)
        guard firstNameIssue == nil, lastNameIssue == nil, !homeLocationIncomplete else { return }
        isSaving = true
        defer { isSaving = false }
        let trimmedPhone = phone.trimmingCharacters(in: .whitespaces)
        let request = UpdateProfileRequest(
            firstName: FormValidation.normalizeName(firstName), lastName: FormValidation.normalizeName(lastName),
            phone: trimmedPhone.isEmpty ? nil : trimmedPhone, homeCityId: homeCityId,
            homeDistrictId: homeCityId == nil ? nil : homeDistrictId,
            homeNeighborhoodId: homeDistrictId == nil ? nil : homeNeighborhoodId,
            language: language == (account.language == .en ? .en : .tr) ? nil : language)
        do {
            let updated = try await api.send(AccountAPI.updateProfile(account.id, request))
            account = updated
            firstName = updated.firstName
            lastName = updated.lastName
            phone = updated.phone ?? ""
            homeCityId = updated.homeCityId
            homeDistrictId = updated.homeDistrictId
            homeNeighborhoodId = updated.homeNeighborhoodId
            language = updated.language == .en ? .en : .tr
            saved = true
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }
}

/// The email switches: a switch the API does not list is on (its default). Save sends only the shown ones.
@MainActor
@Observable
public final class NotificationSwitchesModel {
    public private(set) var state: ResourceState<Void> = .loading
    public private(set) var isSaving = false
    public private(set) var saved = false
    public private(set) var error: APIError?
    public var enabled: [String: Bool] = [:]
    public let types: [String]
    /// Users only: `NotificationSwitches.weekly`.
    public let hasWeekly: Bool

    @ObservationIgnored private var savedValues: [String: Bool] = [:]
    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let accountId: UUID
    @ObservationIgnored private var started = false

    public init(api: APIClient, accountId: UUID, accountType: AccountType) {
        self.api = api
        self.accountId = accountId
        self.types = NotificationSwitches.types(for: accountType)
        self.hasWeekly = accountType == .user
    }

    public var hasChanges: Bool { enabled != savedValues }

    public func loadIfNeeded() async {
        guard !started else { return }
        started = true
        await load()
    }

    public func load() async {
        do {
            let answer = try await api.send(AccountSettingsAPI.notificationPreferences(accountId))
            var values: [String: Bool] = [:]
            for type in types {
                values[type] = answer.preferences.first { $0.type == type && $0.channel == "EMAIL" }?.enabled ?? true
            }
            if hasWeekly {
                let weekly = NotificationSwitches.weekly
                values[weekly] = answer.preferences.first { $0.type == weekly && $0.channel == "PUSH" }?.enabled ?? true
            }
            enabled = values
            savedValues = values
            state = .loaded(())
        } catch let apiError as APIError where apiError.status == 403 {
            state = .forbidden(apiError.code ?? .forbidden)
        } catch is CancellationError {
            started = false
        } catch {
            state = .failed
        }
    }

    public func save() async {
        guard !isSaving else { return }
        isSaving = true
        saved = false
        error = nil
        defer { isSaving = false }
        var list = types.map { NotificationPreference(type: $0, channel: "EMAIL", enabled: enabled[$0] ?? true) }
        if hasWeekly {
            let weekly = NotificationSwitches.weekly
            list.append(NotificationPreference(type: weekly, channel: "PUSH", enabled: enabled[weekly] ?? true))
        }
        do {
            _ = try await api.send(AccountSettingsAPI.savePreferences(accountId, list))
            savedValues = enabled
            saved = true
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }
}

/// İlgi alanlarım: the branches a user follows (USER accounts only). Replaces the whole set; at most 20.
@MainActor
@Observable
public final class InterestsModel {
    public static let maxInterests = 20
    public static let courseTypes = ["SPORTS", "ART", "MUSIC", "CRAFTS_HOBBIES", "EDUCATION"]

    public private(set) var state: ResourceState<Void> = .loading
    public private(set) var branches: [ReferenceBranch] = []
    public private(set) var selected: Set<Int> = []
    public private(set) var limitHit = false
    public private(set) var isSaving = false
    public private(set) var saved = false
    public private(set) var error: APIError?

    @ObservationIgnored private var savedSet: Set<Int> = []
    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let accountId: UUID
    @ObservationIgnored private var started = false

    public init(api: APIClient, accountId: UUID) {
        self.api = api
        self.accountId = accountId
    }

    public var hasChanges: Bool { selected != savedSet }

    public func loadIfNeeded() async {
        guard !started else { return }
        started = true
        await load()
    }

    public func load() async {
        do {
            var all: [ReferenceBranch] = []
            for type in Self.courseTypes {
                all += try await api.send(AccountSettingsAPI.branches(type: type))
            }
            let mine = try await api.send(AccountSettingsAPI.branchInterests(accountId))
            branches = all
            // A followed branch that is no longer listed cannot be shown or unticked, and the API would refuse it on save.
            let known = Set(all.map(\.id))
            savedSet = Set(mine.map(\.id))
            selected = savedSet.intersection(known)
            state = .loaded(())
        } catch let apiError as APIError where apiError.status == 403 {
            state = .forbidden(apiError.code ?? .forbidden)
        } catch is CancellationError {
            started = false
        } catch {
            state = .failed
        }
    }

    public func toggle(_ id: Int) {
        saved = false
        if selected.contains(id) {
            selected.remove(id)
            limitHit = false
        } else if selected.count >= Self.maxInterests {
            limitHit = true
        } else {
            selected.insert(id)
            limitHit = false
        }
    }

    public func save() async {
        guard !isSaving else { return }
        isSaving = true
        saved = false
        error = nil
        defer { isSaving = false }
        do {
            let answer = try await api.send(AccountSettingsAPI.setBranchInterests(accountId, selected.sorted()))
            savedSet = Set(answer.map(\.id))
            selected = savedSet
            saved = true
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }
}

/// Change the password. The API ends every session after it (this one too), so the caller signs out when `done`.
@MainActor
@Observable
public final class PasswordChangeModel {
    public var current = ""
    public var new = ""
    public private(set) var currentMissing = false
    public private(set) var newIssue: ValidationIssue?
    public private(set) var isSaving = false
    public private(set) var done = false
    public private(set) var error: APIError?

    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let accountId: UUID

    public init(api: APIClient, accountId: UUID) {
        self.api = api
        self.accountId = accountId
    }

    public func submit() async {
        guard !isSaving else { return }
        error = nil
        currentMissing = current.isEmpty
        newIssue = FormValidation.checkNewPassword(new)
        guard !currentMissing, newIssue == nil else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await api.send(AccountAPI.changePassword(accountId, ChangePasswordRequest(currentPassword: current, newPassword: new)))
            current = ""
            new = ""
            done = true
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }
}

/// Change the email in the steps of doc 13 "Settings":
/// with a password: new address + password, then the code sent to the NEW address;
/// without: a code goes to the CURRENT address first; that code + the new address, then the code of the new address.
@MainActor
@Observable
public final class EmailChangeModel {
    public enum Stage: Equatable, Sendable { case request, confirm }

    public var newEmail = ""
    public var secret = ""
    public var newCode = ""
    public private(set) var stage: Stage = .request
    public private(set) var emailIssue: ValidationIssue?
    public private(set) var oldCodeSent = false
    public private(set) var isBusy = false
    public private(set) var changed = false
    public private(set) var error: APIError?
    public let hasPassword: Bool

    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let accountId: UUID
    /// What was asked for, only until it is confirmed or given up, so the code can be sent again.
    @ObservationIgnored private var asked: EmailChangeRequest?

    public init(api: APIClient, accountId: UUID, hasPassword: Bool) {
        self.api = api
        self.accountId = accountId
        self.hasPassword = hasPassword
    }

    public static func isCode(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        return trimmed.count == 6 && trimmed.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// Accounts without a password: mail a code to the current address.
    public func sendOldCode() async {
        guard !isBusy else { return }
        isBusy = true
        error = nil
        defer { isBusy = false }
        do {
            _ = try await api.send(AccountAPI.requestEmailChangeCode(accountId))
            oldCodeSent = true
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }

    /// The new address and the password (or the code of the current address): a code goes to the new address.
    public func request() async {
        guard !isBusy else { return }
        error = nil
        emailIssue = FormValidation.checkEmail(newEmail)
        guard emailIssue == nil, !secret.isEmpty else { return }
        isBusy = true
        defer { isBusy = false }
        let email = newEmail.trimmingCharacters(in: .whitespaces)
        let body = hasPassword
            ? EmailChangeRequest(newEmail: email, currentPassword: secret)
            : EmailChangeRequest(newEmail: email, code: secret.trimmingCharacters(in: .whitespaces))
        do {
            _ = try await api.send(AccountAPI.requestEmailChange(accountId, body))
            asked = body
            secret = ""
            newCode = ""
            stage = .confirm
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }

    /// Only with a password: the code of the current address works once, so without a password the change starts again.
    public var canResend: Bool { hasPassword && asked != nil }

    /// Another code to the new address. True when it was sent.
    @discardableResult public func resend() async -> Bool {
        guard !isBusy, canResend, let asked else { return false }
        isBusy = true
        error = nil
        defer { isBusy = false }
        do {
            _ = try await api.send(AccountAPI.requestEmailChange(accountId, asked))
            return true
        } catch let apiError as APIError {
            error = apiError
        } catch {}
        return false
    }

    public func confirm() async {
        guard !isBusy, Self.isCode(newCode) else { return }
        isBusy = true
        error = nil
        defer { isBusy = false }
        do {
            _ = try await api.send(AccountAPI.confirmEmailChange(accountId, code: newCode.trimmingCharacters(in: .whitespaces)))
            changed = true
            restart()
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }

    public func restart() {
        asked = nil
        stage = .request
        newEmail = ""
        secret = ""
        newCode = ""
        oldCodeSent = false
        emailIssue = nil
    }
}

/// Delete the account. With a password the password is the proof; without one a code is mailed first.
@MainActor
@Observable
public final class DeleteAccountModel {
    public var secret = ""
    public private(set) var codeSent = false
    public private(set) var isBusy = false
    public private(set) var deleted = false
    public private(set) var error: APIError?
    public let hasPassword: Bool

    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let accountId: UUID

    public init(api: APIClient, accountId: UUID, hasPassword: Bool) {
        self.api = api
        self.accountId = accountId
        self.hasPassword = hasPassword
    }

    public func sendCode() async {
        guard !isBusy else { return }
        isBusy = true
        error = nil
        defer { isBusy = false }
        do {
            _ = try await api.send(AccountAPI.requestDeletionCode(accountId))
            codeSent = true
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }

    public func confirm() async {
        guard !isBusy, !secret.isEmpty else { return }
        isBusy = true
        error = nil
        defer { isBusy = false }
        let request = hasPassword
            ? DeleteAccountRequest(password: secret)
            : DeleteAccountRequest(code: secret.trimmingCharacters(in: .whitespaces))
        do {
            _ = try await api.send(AccountAPI.delete(accountId, request))
            secret = ""
            deleted = true
        } catch let apiError as APIError {
            error = apiError
        } catch {}
    }
}
