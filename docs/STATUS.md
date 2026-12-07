# Status

## 1. Where we are

Skeleton written (iOS 0, 2026-12-07). The owner works on Windows for now; the first build happens on a Mac later. **Nothing has been compiled** (no Swift toolchain on the Windows machine yet: `KursbulKit` and its tests have not been built or run either).

## 2. Log

| Date | What | Where |
|---|---|---|
| 2026-12-07 | Project docs: README, CLAUDE.md, architecture, platform notes, this file | first change |
| 2026-12-07 | iOS 0 skeleton: `project.yml`; `KursbulKit` (APIClient, AuthSession with one shared refresh and rotation, APIError, JSON coding, `LocalDate`, auth and account models, form validation, XCTest tests); app target (KursbulApp, AppModel, RootView, KeychainTokenStore, design values, both tab bars with placeholder screens, string catalog tr + en, asset catalog, privacy manifest). Not compiled. Sign-in plan: Apple and Google buttons on the sign-in screen (iOS 2) | (this change) |

## 3. Steps

| Step | What | Needs | State |
|---|---|---|---|
| iOS 0 | **Skeleton (on Windows):** `project.yml`, `KursbulKit` package (APIClient, AuthSession, error mapping, models for auth and accounts, validation, tests), app target with entry point, `AppModel`, `RootView`, design values (colours, font helper), empty tab screens for both sides, string catalog with the first keys, `PrivacyInfo.xcprivacy` | these docs | ✅ Written, **not compiled** (checked on the first Mac build, iOS 1) |
| iOS 1 | **First Mac build:** `xcodegen generate`, fix compile errors, run `swift test` in `KursbulKit/` and the app tests, run on the simulator and the owner's iPhone, signing and capabilities. Check: the Info.plist preprocessing (Debug-only local-network ATS key), font fallback, Dark mode | a Mac | ⏳ Open |
| iOS 2 | **Sign-in:** one sign-in screen with email + password, **Sign in with Apple** and **Google** buttons (architecture section 4); sign-up with consents, social sign-up completion, verify email, forgot password, legal accept screen. `AppModel.didSignIn` and the `SignedOutView` placeholder are ready for it | iOS 1; Google: package decision below | ⏳ Open |
| iOS 3 | **User side:** Kurs ara (filters, list, map, course page), Kaydedilenler, Başvurularım with the apply flow, Kurslarım and Kurs alanı, Mesajlar, Profilim, Kampanyalar | iOS 2 | ⏳ Open |
| iOS 4 | **Kurum paneli:** same order as web UI 3–10 | iOS 2, web spec | ⏳ Open |
| iOS 5 | **Membership:** StoreKit 2 products, buy, upgrade, restore, attach to the API | iOS 4, App Store Connect products | ⏳ Open |
| iOS 6 | **Push** | API device-token step | ⏳ Open |
| iOS 7 | **App Store:** privacy answers, review notes, demo accounts for both sides, screenshots, TestFlight | all above | ⏳ Open |

## 4. Open decisions

- Google Sign-In on iOS (button decided for the sign-in screen, 2026-12-07): either the GoogleSignIn package (OSV check, owner approval) or Apple's `ASWebAuthenticationSession` with PKCE (no package, more code). Both need an iOS OAuth client in Google Cloud, added to the API's `GOOGLE_CLIENT_IDS`.
- API error body: the task brief said `{status, code, message, fieldErrors?}`; the API's `ApiError` record sends only `{code, message}` (doc 13). `APIError` reads `code` and takes `status` from HTTP; `fieldErrors` are decoded if the API ever adds them.
- Debug API address is `http://localhost:8080` (simulator). For a real iPhone change `KURSBUL_API_BASE_URL` in `project.yml` locally to the PC's LAN address and do not commit it; a git-ignored xcconfig could replace this later.
- Increase Contrast: the asset catalog has light and dark colours only; high-contrast variants are not chosen yet (needs design values).
- Fonts: Alegreya Sans .ttf files and `OFL.txt` are not in the repo yet (`Kursbul/Resources/Fonts/README.md`).
- App icon: the asset catalog has an empty `AppIcon` slot.
- GitHub repo `bilgesucakir/kursbul-ios`: create it (public, like the others) when the owner says so.
- iPad: not planned (iPhone only) unless the owner decides otherwise.
