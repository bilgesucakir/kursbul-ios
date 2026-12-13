import Foundation
import KursbulKit
import UIKit

/// Values set per build configuration in `project.yml` and read from Info.plist.
enum AppConfig {
    /// Debug: `http://localhost:8080` (simulator); Release: `https://api.kursbul.app`.
    static let apiBaseURL: URL = {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "KursbulAPIBaseURL") as? String,
              let url = URL(string: text), url.host != nil
        else {
            fatalError("KursbulAPIBaseURL is missing from Info.plist (set KURSBUL_API_BASE_URL in project.yml)")
        }
        #if !DEBUG
        precondition(url.scheme == "https", "Release builds talk to the API over HTTPS only")
        #endif
        return url
    }()

    /// Nil when the build has no Google client id: the Google button is hidden.
    static let googleOAuth: GoogleOAuthConfig? = {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "KursbulGoogleClientID") as? String else { return nil }
        return GoogleOAuthConfig(clientID: id)
    }()

    /// Coarse label for the API's session list (doc 13): the device model ("iPhone"), never the user's device name.
    @MainActor
    static var deviceLabel: String {
        "iOS app (\(UIDevice.current.model))"
    }
}
