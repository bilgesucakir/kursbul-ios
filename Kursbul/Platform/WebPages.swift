import Foundation

/// The pages of the website the app points to, the same as on Android.
enum WebPages {
    private static let site = "https://kursbul.app"

    /// Questions and the contact address; opened in the browser.
    static var support: URL? { URL(string: site + (Locale.app.isTurkish ? "/destek" : "/en/support")) }
    static func course(_ id: UUID) -> URL? { URL(string: "\(site)/courses/\(id.uuidString.lowercased())") }
    static func provider(_ id: UUID) -> URL? { URL(string: "\(site)/providers/\(id.uuidString.lowercased())") }
}
