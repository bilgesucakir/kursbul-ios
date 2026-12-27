import Foundation
import KursbulKit
import Testing
@testable import Kursbul

@MainActor
@Suite struct AppLanguageTests {
    private func make(phone: [String], own: [String]? = nil) throws -> (AppLanguage, UserDefaults, String) {
        let name = "language-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: name))
        if let own { store.set(own, forKey: "AppleLanguages") }
        return (AppLanguage(store: store, domain: name, phone: { phone }), store, name)
    }

    @Test func followsThePhoneUntilSomethingIsChosen() throws {
        #expect(try make(phone: ["en-GB", "tr-TR"]).0.locale.isTurkish == false)
        #expect(try make(phone: ["tr-TR", "en-GB"]).0.locale.isTurkish)
        #expect(try make(phone: ["de-DE"]).0.choice == .device)
    }

    @Test func aChoiceChangesTheTextsAtOnceAndIsKept() throws {
        let (language, store, name) = try make(phone: ["tr-TR"])
        #expect(String(localized: "common.any", bundle: language.bundle) == "Fark etmez")
        language.choose(.en)
        #expect(String(localized: "common.any", bundle: language.bundle) == "Any")
        #expect(language.locale.isTurkish == false)
        #expect(AppLanguage(store: store, domain: name, phone: { ["tr-TR"] }).choice == .en)
        language.choose(.device)
        #expect(language.locale.isTurkish)
        #expect(AppLanguage(store: store, domain: name, phone: { ["tr-TR"] }).choice == .device)
    }

    @Test func theChoiceMadeInTheIPhoneSettingsIsRead() throws {
        #expect(try make(phone: ["tr-TR"], own: ["en-TR"]).0.choice == .en)
    }

    @Test func textsMadeInCodeFollow() {
        let language = AppLanguage.shared, before = language.choice
        defer { language.choose(before) }
        let day = Date(timeIntervalSince1970: 1_798_329_600)
        var status: String { CourseStatus.published.statusLabel.text }
        language.choose(.tr)
        #expect(localizedValue("common.any") == "Fark etmez" && status == "Yayında")
        #expect(day.appText(date: .long, time: .omitted).contains("Aralık") && Calendar.app.weekdaySymbols[1] == "Pazartesi")
        language.choose(.en)
        #expect(localizedValue("common.any") == "Any" && status == "Published")
        #expect(day.appText(date: .long, time: .omitted).contains("December") && Calendar.app.weekdaySymbols[1] == "Monday")
    }
}
