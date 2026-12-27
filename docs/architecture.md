# Architecture

Planned 2026-12-07. Nothing is compiled yet (no Mac); this is the structure the skeleton follows.

## 1. Folders

```
kursbul-ios/
  project.yml                 XcodeGen: generates Kursbul.xcodeproj on the Mac (never committed)
  KursbulKit/                 Swift package, no SwiftUI / UIKit: builds on Windows too
    Package.swift
    Sources/KursbulKit/
      API/                    APIClient, Endpoint, APIError (codes from the API docs), JSON coding
      Auth/                   TokenStore protocol, AuthSession (refresh with rotation)
      Models/                 Codable request / response types, one file per API area (doc 13–28)
      Generated/              APIModels, APIEnums, APIEndpoints: made by tools/generate-api.py from the kursbul-api
                              sources for every endpoint the hand-written Models/ do not wrap; never edit by hand
      Validation/             the same form rules as the web (names, phone, email, password)
    Tests/KursbulKitTests/    decoding fixtures with made-up data, validation, refresh logic
  Kursbul/                    the app target (Apple-only code)
    App/                      KursbulApp (entry), AppModel (session, which side), RootView
    Platform/                 KeychainTokenStore, AppleSignIn, StoreKitMembership, Haptics
    Design/                   KursbulColor, KursbulFont, spacing values, shared views (Row, EmptyState, ErrorState, ConfirmButton)
    Features/
      Auth/                   sign in, sign up, verify email, forgot password, social sign-up
      Search/                 Kurs ara: filters, list, map (MapKit), course page
      MyCourses/  Saved/  Applications/  Messages/  Profile/
      Panel/                  Genel bakış, Kurslar, Başvurular, Mesajlar, İstatistikler, Kurum (Bilgiler, Konumlar, Ekip, Üyelik, Ayarlar)
    Resources/
      Assets.xcassets         colours (light / dark), app icon
      Fonts/                  Figtree.ttf + Figtree-OFL.txt
      Localizable.xcstrings   tr (main), en
      PrivacyInfo.xcprivacy
  KursbulTests/               app-side unit tests (view models with a fake APIClient)
  docs/
```

One feature folder holds its views and their `@Observable` models. Features talk to the API only through `KursbulKit`.

Pages (2026-12-13): `Features/Search` (Ara, course and kurum pages, saved), `Features/User` (`ApplyView` with its rules in `ApplyRules`, Başvurularım, Kurslarım, Kurs alanı, joins, `MessagesView`), `Features/Notifications`, `Features/Auth` (sign-in, sign-up, forgot password, gates), `Features/Panel` (`KurumCoursePages`, `KurumManagePages` next to the earlier panel pages); shared plain building blocks in `Design/PageKit.swift`. Regenerate the API layer with `python3 tools/generate-api.py` (reads `../kursbul-api`) after an API change, then run `swift test`. Earlier skeleton note (iOS 0): the empty screens lived together in `Features/Placeholders.swift` (removed), the user tab bar in `Features/UserTabView.swift`, the panel tab bar with Özet and the Kurum list in `Features/Panel/PanelTabView.swift`; each screen moves to its own folder when it is built. `Design/UserFacingText.swift` maps `ValidationIssue` and `APIError` to string-catalog keys. `KursbulKit` has `API/` (APIClient, Endpoint, APIError, JSONCoding, LocalDate, HTTPTransport, UnknownCaseCodable), `Auth/` (TokenStore, AuthSession), `Models/` (Auth, Accounts: doc 13 and 17) and `Validation/`.

## 2. Layers

| Layer | Knows about | Does |
|---|---|---|
| View (SwiftUI) | its model | layout, text from the string catalog, no API calls |
| Model (`@Observable`, `@MainActor`) | `APIClient`, `AppModel` | loading / error / empty states, form state, calls |
| `APIClient` (actor, KursbulKit) | `AuthSession`, base URL | builds requests, adds `Authorization`, decodes, maps errors |
| `AuthSession` (actor) | `TokenStore` | keeps the access token in memory, refreshes once for many waiting calls |
| `TokenStore` | Keychain (app) or memory (tests) | stores only the refresh token |

## 3. Networking

- Base URL per build configuration: Debug `http://localhost:8080` (simulator; for a real phone the PC's LAN address, changed locally and not committed), Release `https://api.kursbul.app` (doc 08 "Environments"). Set in `project.yml` as `KURSBUL_API_BASE_URL`, read from Info.plist key `KursbulAPIBaseURL`. Info.plist is preprocessed so `NSAllowsLocalNetworking` exists in Debug only; Release refuses a non-HTTPS base URL at start.
- `URLSessionTransport` uses an ephemeral session: no cookies, no cache of answers on disk.
- Path segments are percent-encoded one by one (an id can never add a `/`).
- JSON: `JSONDecoder` with ISO-8601 dates (with fractional seconds) and `LocalDate` strings as their own type; unknown enum values decode to `.unknown` so a new API value never crashes the app.
- Errors: the API answers `{code, message}` (doc 13, `ApiError`). `APIError.server` keeps the HTTP status, `code`, `fieldErrors` (if the API ever sends them) and `Retry-After`; the server `message` is not even decoded. The UI shows our own text for each code.
- 401 on a call: `AuthSession` refreshes once (`POST /auth/refresh` with `deviceLabel` = "iOS app (iPhone)", the device model, never the user's device name) and retries; many calls waiting at once share that one refresh (rotation would treat a second use as theft). The access token is also refreshed 30 s before it expires. A refused refresh (400 / 401 / 403) ends the session and the app goes to sign-in; a network failure keeps the refresh token.
- A reinstalled app starts signed out (Keychain items survive deletion; one "launched before" flag in `UserDefaults`, no token).
- Rate limits (429) show "Çok fazla deneme" with the `Retry-After` time.

## 4. Sign-in

- **One sign-in screen** with three ways in: email + password, a **Sign in with Apple** button and a **Sign in with Google** button (owner decision 2026-12-07; built in step iOS 2).
  - Apple: `AuthenticationServices` button (required by App Review because Google is offered); a random `rawNonce`, its SHA-256 (lowercase hex, CryptoKit) goes to Apple, then `POST /auth/apple` with `identityToken`, `rawNonce`, `authorizationCode` and the name Apple gives only the first time (doc 13 part 2).
  - Google: an ID token for the iOS OAuth client, then `POST /auth/google`. How the token is obtained is still open (GoogleSignIn package after an OSV check and owner approval, or `ASWebAuthenticationSession` with PKCE); see STATUS "Open decisions".
  - Both answer `SESSION` (signed in) or `SIGNUP_REQUIRED` (show the sign-up form prefilled, then `POST /auth/social/complete`). The `signupToken` stays in memory only.
- New social accounts finish with `POST /auth/social/complete` and both consents (terms, privacy) from `GET /legal/versions`.
- After sign-in: `GET /accounts/{accountId}`; `legalUpdateRequired: true` shows the accept screen first (doc 26); the account type picks the user side or the panel (`GET /accounts/{accountId}/provider`).
- Apple's "Hide my email" relay addresses are normal emails for us.

## 5. The two sides

Same screens and words as the web spec (`kursbul-vue-ui/docs/sides/*.md`, `docs/tabs/*.md`).

| Side | Tab bar |
|---|---|
| User | **Ara** (search), **Kurslarım**, **Başvurularım**, **Mesajlar**, **Profil** (Kaydettiklerim inside Profil; Bildirimler from the bell at the top right of every tab) |
| Kurum manager | **Kurs ara**, **Kurum paneli**, **Bildirimler**, **Profil**. Kurum paneli opens on Özet with the page list: Kurslar, Öğrenciler, Aidat, Malzeme, Başvurular, Mesajlar, İstatistikler, Kurum (Bilgiler, Konumlar, Ekip, Üyelik, Ayarlar) |

Owner decision 2026-12-13, same on iOS and Android; written in web `docs/sides/user.md` section 3 and `docs/sides/provider.md` section 7. Details: [roadmap.md](roadmap.md) section 1.

## 6. Platform pieces

| Need | iOS piece | Notes |
|---|---|---|
| Map | MapKit (`Map` in SwiftUI) | Apple's map tiles; pins from our API; "© OpenStreetMap contributors" where our OSM data (stops, geocoding) is shown |
| Photos | PhotosUI picker, upload flow of API doc 25 | Location metadata is removed by the server; no camera permission needed with the picker |
| Membership | StoreKit 2 | `appAccountToken` = provider id; send the JWS to the attach endpoint (doc 27); restore purchases button |
| Push | Firebase Messaging 13.3.0 (`FirebasePush.swift` behind the protocol in `PushRegistration.swift`), API doc 35 `/accounts/{id}/devices`; permission is asked once after sign-in on both sides | the app's only third-party package; no Analytics, no data collection, no swizzling. Without `GoogleService-Info.plist` (git-ignored) push is off and the app works. Versions are pinned in `Package.resolved` at the root, copied into the generated project |
| Exports (xlsx / pdf) | share sheet | download to a temporary file, offer the share sheet, delete the file after |

## 7. Tests

- `KursbulKit`: decoding of every response type from fixtures (made-up data), error mapping, refresh with concurrent calls, form validation (same cases as web `src/validation.test.ts`).
- App: view models with a fake `APIClient`; no test touches the network, the Keychain of the real device or a system prompt.
- UI tests and real-device runs are the owner's, on the Mac.

## 8. On the Mac (later)

```
brew install xcodegen
xcodegen generate
open Kursbul.xcodeproj
```

Signing team, capabilities (Sign in with Apple, In-App Purchase) and the App Store Connect app record are set up by the owner then. A GitHub Actions macOS job that runs `xcodebuild build` on each pull request can be added when the repo is on GitHub, so compile errors show up before the first Mac session.
