import Foundation
import Observation

/// The language of the app, chosen in Profilim › Görünüm and changed at once (owner, 2026-12-27).
/// It is kept where iOS keeps an app's own language (`AppleLanguages` of the app), so the iPhone's Settings show the same
/// choice, and the system's own texts (back button, photo picker) follow at the next start.
///
/// Texts in views follow `\.locale`, set at the root. Texts and dates made in code read `shared`, which a view that
/// uses them observes, so both change together.
@Observable
final class AppLanguage: @unchecked Sendable {
    enum Choice: String, CaseIterable {
        case device, tr, en
    }

    static let shared = AppLanguage()
    private static let key = "AppleLanguages"

    /// Written on the main thread only (the menu).
    private(set) var choice: Choice
    private(set) var locale: Locale
    private(set) var bundle: Bundle

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let domain: String
    @ObservationIgnored private let phone: () -> [String]

    init(store: UserDefaults = .standard, domain: String = Bundle.main.bundleIdentifier ?? "",
         phone: @escaping () -> [String] = AppLanguage.phoneLanguages) {
        self.store = store
        self.domain = domain
        self.phone = phone
        let own = (store.persistentDomain(forName: domain)?[Self.key] as? [String])?.first
        let choice: Choice = own.map { Self.code(for: [$0]) == "en" ? .en : .tr } ?? .device
        let code = Self.code(choice, phone: phone())
        self.choice = choice
        locale = Self.locale(code)
        bundle = Self.bundle(code)
    }

    @MainActor
    func choose(_ choice: Choice) {
        if choice == .device { store.removeObject(forKey: Self.key) } else { store.set([choice.rawValue], forKey: Self.key) }
        let code = Self.code(choice, phone: phone())
        locale = Self.locale(code)
        bundle = Self.bundle(code)
        self.choice = choice
    }

    /// The phone's languages in order, without the app's own choice.
    static func phoneLanguages() -> [String] {
        CFPreferencesCopyValue(key as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            as? [String] ?? Locale.preferredLanguages
    }

    static func code(_ choice: Choice, phone: [String]) -> String {
        choice == .device ? code(for: phone) : choice.rawValue
    }

    /// Turkish unless English comes first among the two.
    private static func code(for languages: [String]) -> String {
        Bundle.preferredLocalizations(from: ["tr", "en"], forPreferences: languages).first ?? "tr"
    }

    /// The phone's own locale when it already speaks the language (it knows the person's 12 or 24 hour clock).
    private static func locale(_ code: String) -> Locale {
        let current = Locale.current
        if current.language.languageCode?.identifier == code { return current }
        return Locale(identifier: "\(code)_\(current.region?.identifier ?? "TR")")
    }

    private static func bundle(_ code: String) -> Bundle {
        Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }
}

extension Locale {
    /// The locale of the app's chosen language. Use this in place of `.current` for everything a person reads.
    static var app: Locale { AppLanguage.shared.locale }
    /// Which of the API's two names or links to show.
    var isTurkish: Bool { language.languageCode?.identifier == "tr" }
}

extension Calendar {
    /// The phone's calendar with day names in the app's language.
    static var app: Calendar {
        var calendar = Calendar.current
        calendar.locale = .app
        return calendar
    }
}

// These two take the place of Foundation's in the whole app, so no text can miss the chosen language.
extension String {
    init(localized key: String.LocalizationValue) {
        self.init(localized: key, bundle: AppLanguage.shared.bundle, locale: AppLanguage.shared.locale)
    }

    @_disfavoredOverload
    init(localized resource: LocalizedStringResource) {
        var resource = resource
        resource.locale = .app
        self.init(localized: resource, options: .init())
    }
}

extension Date {
    /// A date in the app's language.
    func appText(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> String {
        formatted(Date.FormatStyle(date: date, time: time, locale: .app))
    }
}
