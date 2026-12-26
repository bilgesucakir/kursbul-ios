# Status

## 1. Where we are

2026-12-13: every screen of both sides exists ([roadmap.md](roadmap.md) section 2), with plain system styling (the visual pass comes later). The API layer for the endpoints the hand-written code did not wrap is **generated** from the kursbul-api sources (`tools/generate-api.py`, 160 endpoints). `swift test` in `KursbulKit/` passes (94 tests, 4 integration tests skipped without `KURSBUL_INTEGRATION_API`); `xcodegen generate` and the simulator build pass with no warnings. Guest Ara and the sign-in screen were run on the simulator on 2026-12-13; the rest is **not run** and not tried against the real API with a signed-in account.

## 2. Log

| Date | What | Where |
|---|---|---|
| 2026-12-26 | **Handover written:** the order of work, the owner's decisions on tabs, design, texts, plans and aidat, and which docs of the other repos to read | `docs/handover.md` |
| 2026-12-07 | Project docs: README, CLAUDE.md, architecture, platform notes, this file | first change |
| 2026-12-13 | **Email sign-in on the simulator fixed (build setting, no code change).** The app had been built with `CODE_SIGNING_ALLOWED=NO`, so it had no `application-identifier` entitlement and the Keychain refused to save the refresh token (`-34018` in the simulator log); the login call succeeded, then the app showed "Giriş yapılamadı". Simulator builds are now ad-hoc signed (README). Checked: the Keychain read at launch no longer fails; a full sign-in was not run by me (needs the owner's password) | `README.md` |
| 2026-12-13 | **Guest popups and the public course page fix.** Save, apply and message as a guest show a popup ("… için giriş yapmanız gerekiyor", Giriş yap / Vazgeç). The public course page was empty (no name, kurum link or price, "Başvuru almıyor"): the API flattens the card into the course (Jackson `@JsonUnwrapped`); `tools/generate-api.py` now writes a decoder for unwrapped fields, with a kit test (95 pass). Prices with a slash (/ay, /ders, /dönem, /yıl); lesson times without seconds. Checked on the simulator: list, course page, kurum page, both popups, no Şikayet et for guests | `tools/`, `KursbulKit/Generated`, `Kursbul/Features/Search`, `Kursbul/App` |
| 2026-12-13 | **Guest mode, sign-in look, first simulator run.** Signed out the app opens on the sign-in screen as before, with one addition (owner decision 2026-12-13): a **"Kurslara göz at"** link that opens Ara in a sheet with Kapat, like the guide in the owner's Wingmark app (list, map, course and kurum pages; no tab bar, the tabs come after sign-in). Save, apply and message close the sheet and leave the person on sign-in. Checked on the simulator. Sign-in screen: the web wordmark (`Design/Wordmark.swift`) and the web order and look of the social buttons (Google, then Apple, both white). Fix: search no longer sends `sort=RELEVANCE` without text or `DISTANCE` without a place (400 `SORT_NEEDS_QUERY` / `SORT_NEEDS_LOCATION`, doc 18). **First run on the iPhone 17 simulator (iOS 27, Turkish):** guest Ara loads the 5 courses from https://api.kursbul.app; sign-in screen checked. Not checked yet: signing in, the other pages. Google "G" drawn in `Design/GoogleLogo.swift` from the same official path and colours as the Android `ic_google_g.xml`, checked on the simulator | `Kursbul/App`, `Kursbul/Features/Auth`, `Kursbul/Features/Search`, `Kursbul/Design` |
| 2026-12-13 | **Unbuilt gaps (part 2).** Profil: home location (il, ilçe, mahalle; city and district together, doc 17) and email language (sent only when changed); a button opens the iOS Settings page for the app language. Kurum paneli: edit service areas (whole list, at most 50, owner and staff, doc 15); report an incoming message in the panel thread (doc 21). Error texts for `HOME_LOCATION_INCOMPLETE`, `UNKNOWN_CITY`/`UNKNOWN_DISTRICT`, `ALREADY_REPORTED`, `MESSAGE_NOT_FOUND`. 22 new tr + en strings. Kit tests 94 pass (1 new). Guest mode not built: waits for the owner (API doc 01 forbids guests, web and Android allow it). Not run on a simulator or device | `Kursbul/Features/Account`, `Kursbul/Features/Panel`, `KursbulKit/Models/AccountSettings.swift` |
| 2026-12-13 | **All missing pages, plain styling.** Generated API layer (`KursbulKit/Sources/KursbulKit/Generated/`, generator `tools/generate-api.py`, multipart upload and file download in `APIClient`, `FullReadEndpoints` for edit forms). Auth: sign-up, forgot password, verify-email and legal-update gates in `AppModel`. Bildirimler inbox (Kurum tab with badge, user bell on Ara and Kurslarım). User: Ara (list, filters, map pins, course page, kurum page, kurum search), save heart, Kaydettiklerim, Kampanyalar, apply form, Başvurularım list and detail, Kurslarım, join with a code, Kurs alanı, Mesajlar (list, thread, start, block, report). Kurum: course create and edit, photos, Üyeler (join code, join requests), Kurs alanı staff, Yoklama, Aidat (course, record, bulk, correct, cancel, reminder, kurum page), Öğrenciler, Malzeme (all screens, import, export), exports with the KVKK step, kurum edit and logo, locations form with stops and photos, team actions, leave, delete kurum, create kurum, accept invitation, Geçmiş. Tabs per the 2026-12-13 decision. 487 new tr + en strings. Kit tests 93 pass (6 new: generated decoding, query lists, multipart, download names). Not run on a simulator or device | `Kursbul/Features/*`, `KursbulKit/` |
| 2026-12-13 | [roadmap.md](roadmap.md): screen inventory (exists / missing), phases 0 to 9, open questions; new tab bars written into the iOS, web and Android docs | `docs/` |
| 2026-12-12 | First Mac build (iOS 1 part): fixed the `FakeTransport` lock for async; added `LegalAPI`, `ReferenceAPI.cities`, `SignInViewModel` and the real sign-in screen (iOS 2 part); unit tests and opt-in integration tests (`IntegrationTests`, real local API: legal versions, cities, wrong password, register → login → account) | `KursbulKit/`, `Kursbul/Features/Auth` |
| 2026-12-07 | iOS 0 skeleton: `project.yml`; `KursbulKit` (APIClient, AuthSession with one shared refresh and rotation, APIError, JSON coding, `LocalDate`, auth and account models, form validation, XCTest tests); app target (KursbulApp, AppModel, RootView, KeychainTokenStore, design values, both tab bars with placeholder screens, string catalog tr + en, asset catalog, privacy manifest). Not compiled. Sign-in plan: Apple and Google buttons on the sign-in screen (iOS 2) | (this change) |

## 2b. What iOS must match (written 2026-12-26)

The web and Android went on while this app waited since 2026-12-13. The order now is: Android phone test, then iOS (step by step, then push, then buying). Read [handover.md](handover.md) first, then these:

- **Design:** the web and Android have the new design "Design 3.0" (navy, blue and five course type colours). Guide: kursbul-android `docs/design-3.0.md`; pages: kursbul-vue-ui `docs/DESIGN-3.0-PAGES.md`. The plain screens here still need it.
- **Android is the model for the phone:** its `docs/STATUS.md` says page by page what was built and which owner decisions came with it.
- **Push:** the server sends pushes; every text in Turkish and English is in kursbul-api `docs/35-api-push.md` section 2.
- **Excel:** five files with a new look and the day of the download in the name (kursbul-api `docs/24-api-exports.md` section 4a); buttons on Başvurular, İstatistikler, Öğrenciler, Aidat, Malzeme and the course tabs Yoklama and Aidat.
- **Membership:** Android sells it with Play Billing; iOS will use StoreKit 2 (kursbul-api `docs/27-api-membership.md`).

## 2a. Remaining (written 2026-12-13, when this work was pushed)

**Not checked yet**
- Nothing signed-in has been run: sign-in itself, the user tabs, the Kurum paneli and every write. Only guest Ara (list, map, course page, kurum page, popups) and the sign-in screen were run, on the iPhone 17 simulator (iOS 27, Turkish). No device run.
- On the simulator the first tap after a sheet or alert closed sometimes did nothing; check on a device whether this is real.

**Partial screens** (also in [roadmap.md](roadmap.md) section 2)
- Search: no "near me", branch picker, time filters or filter chips; the map shows pins only (clusters are wrapped, not drawn); the course page has no venue map.
- Konumlar: no MapKit pin picker. Kurum bilgileri: no working-hours editor.
- Aidat: no screen for several periods at once (`/multi-period` is wrapped).
- User Mesajlar: no polling and no unblock. Application detail: no timeline. Verify email: no resend countdown. Legal texts open as links, no in-app viewer.
- Kurum bilgileri Edit shows for owners only; API doc 15 lets staff edit too (except `monthlySummaryEmail`).

**Later phases**
- Visual pass (owner: "later"): Grafit + Figtree from the web `DESIGN.md`, bundle the font, app icon, high-contrast colours.
- Membership with StoreKit 2 (phase 7), push (phase 8, needs the API device-token endpoint), App Store (phase 9).

**Other repos**
- API: the cover removal (migration V37) has not run its database tests (no Docker on this Mac); run `./mvnw test` with Docker before merging. API doc 01 still says guests can't search; bring it in line with the public routes.
- Android: the code does not follow the 2026-12-13 decisions yet (tab bars, guest "Kurslara göz at", guest dialogs, sign-in buttons, prices); see Android `docs/STATUS.md` section 3.
- Web: a mobile view of the site, later (web `docs/STATUS.md` section 4).

## 3. Steps

| Step | What | Needs | State |
|---|---|---|---|
| iOS 0 | **Skeleton (on Windows):** `project.yml`, `KursbulKit` package (APIClient, AuthSession, error mapping, models for auth and accounts, validation, tests), app target with entry point, `AppModel`, `RootView`, design values (colours, font helper), empty tab screens for both sides, string catalog with the first keys, `PrivacyInfo.xcprivacy` | these docs | ✅ Written, **not compiled** (checked on the first Mac build, iOS 1) |
| iOS 1 | **First Mac build:** `xcodegen generate`, fix compile errors, run `swift test` in `KursbulKit/` and the app tests, run on the simulator and the owner's iPhone, signing and capabilities. Check: the Info.plist preprocessing (Debug-only local-network ATS key), font fallback, Dark mode | a Mac | ⏳ Open |
| iOS 2 | **Sign-in:** one sign-in screen with email + password, **Sign in with Apple** and **Google** buttons (architecture section 4); sign-up with consents, social sign-up completion, verify email, forgot password, legal accept screen | iOS 1; Google: package decision below | 🟡 Built 2026-12-13, compiled; not run (guest mode not built) |
| iOS 3 | **User side:** Kurs ara (filters, list, map, course page), Kaydedilenler, Başvurularım with the apply flow, Kurslarım and Kurs alanı, Mesajlar, Profilim, Kampanyalar | iOS 2 | 🟡 Built 2026-12-13, compiled, plain styling; not run |
| iOS 4 | **Kurum paneli:** same order as web UI 3–10 | iOS 2, web spec | 🟡 Built 2026-12-13, compiled, plain styling; not run; OWNER / STAFF gating still only by the API |
| iOS 5 | **Membership:** StoreKit 2 products, buy, upgrade, restore, attach to the API | iOS 4, App Store Connect products | ⏳ Open |
| iOS 6 | **Push** | API device-token step | ⏳ Open |
| iOS 7 | **App Store:** privacy answers, review notes, demo accounts for both sides, screenshots, TestFlight | all above | ⏳ Open |

## 4. Open decisions

- **Choices made while building the pages (2026-12-13), for the owner to confirm:**
  - Guest mode: a "Kurslara göz at" link on the sign-in screen opens Ara in a sheet; no tab bar for guests (owner decision 2026-12-13, like the owner's Wingmark app; unlike Android, which shows the tabs with sign-in prompts): API doc 01 says guests can't search, but the API allows the public routes; the API doc should be brought in line.
  - Verify email and new legal texts are full-screen steps after sign-in, before either side (doc 13 gate, doc 26). Admin accounts skip them.
  - Notification rows show the type, course name and status from the payload (doc 20 sends ids only) and open the matching page. On the Kurum side, course notices open the panel course page.
  - The unread badge is polled every 60 s while a side is shown, until push exists.
  - Exports that carry personal data ask once for the KVKK confirmation, then send `acknowledgeKvkk=true` (doc 24). The file exists in the temporary folder only while the share sheet is open. Stats and summary exports carry no personal data and skip the step.
  - Join requests: accept as a new student or as one of the `suggestedMatches` marked `matchable` (doc 31).
  - Aidat bulk record uses today as the paid date and the period picked on the page (doc 33).
  - The equipment template is xlsx in the app language (doc 34 section 4). The rows marked `ERROR` are left out when confirming.
  - The kurum cover photo is not built (owner decision 2026-12-13). It was removed from the API (migration V37) and the web in their working copies on 2026-12-13, not committed yet. The kit is regenerated from that API copy (158 endpoints, no cover).
  - Turkish is the main language and English the second (`CFBundleLocalizations` tr, en; owner 2026-12-13).

- Tab bars decided by the owner (2026-12-13, replaces the earlier lists): user **Ara, Kurslarım, Başvurularım, Mesajlar, Profil**; Kurum **Kurs ara, Kurum paneli, Bildirimler, Profil** ([roadmap.md](roadmap.md) section 1). Built in the code on 2026-12-13. Built: Kurum Paneli overview (`PanelOverviewModel`, `OverviewLines` ported from web `overview.ts`: Bekleyenler, Kurslar, Kurum groups, each source loads alone; 404 `NO_PROVIDER` state); unit tests pass (68). Still placeholders: Kurs ara (search), Bildirimler, and every panel sub-page (links go to placeholders). Not done: OWNER/STAFF gating, not run against a real Kurum account.
- (2026-12-12, superseded 2026-12-13: the writes, detail screens and the delete kurum screen are now built, see the log) Kurum panel pages built read-only (each loads its own endpoints, same ones the web uses): Kurslar (`/courses/counts`, `/courses`), Başvurular (`/applications`, status + new-only filter), Mesajlar (`/conversations`), Kurum bilgileri (`/providers/{id}`, `/service-areas`), Konumlar (`/locations`), Ekip (`/members`, `/invitations`, owner only), Üyelik (`/membership`), Ayarlar (provider, owner counts; delete stays on web), İstatistikler (`/stats/funnel|applications|who-applies|demand`, last 30 days). Unit tests pass (71). Not built: any write (create, edit, publish, accept, reject, send message, invite), the detail screens (course, application, thread), plan-gate wording beyond 403 handling. Not run against a real Kurum account.
- Google Sign-In on iOS: decided `ASWebAuthenticationSession` + PKCE (no package). Built: `GoogleSignIn.swift`, `SocialSignupViewModel`, `GoogleWebAuth`, sign-in button and social sign-up screen; unit tests pass (57). Not run: the real Google browser flow. The iOS client id (`KURSBUL_GOOGLE_CLIENT_ID` in `project.yml`) must be in the API's `GOOGLE_CLIENT_IDS`. Sign in with Apple built (`AppleSignIn.swift`, `Platform/AppleAuth.swift`, system `SignInWithAppleButton`, nonce = SHA-256 hex, `POST /auth/apple`, shares the social sign-up screen); unit tests pass (61). Not run: the real Apple sheet (needs a simulator or device signed in to an Apple ID, and Sign in with Apple enabled on the App ID `com.kursbul.app`).
- API error body: the task brief said `{status, code, message, fieldErrors?}`; the API's `ApiError` record sends only `{code, message}` (doc 13). `APIError` reads `code` and takes `status` from HTTP; `fieldErrors` are decoded if the API ever adds them.
- Debug API address is `http://localhost:8080` (simulator). For a real iPhone change `KURSBUL_API_BASE_URL` in `project.yml` locally to the PC's LAN address and do not commit it; a git-ignored xcconfig could replace this later.
- Increase Contrast: the asset catalog has light and dark colours only; high-contrast variants are not chosen yet (needs design values).
- Fonts: Alegreya Sans .ttf files and `OFL.txt` are not in the repo yet (`Kursbul/Resources/Fonts/README.md`).
- App icon: the asset catalog has an empty `AppIcon` slot.
- GitHub repo `bilgesucakir/kursbul-ios`: create it (public, like the others) when the owner says so.
- iPad: not planned (iPhone only) unless the owner decides otherwise.
- (Superseded in part 2026-12-13: all the "not built" items below are now built.) Kurum panel detail screens built: course detail (accepting toggle, publish, unpublish, archive, duplicate, delete, applications of the course), application detail (review, tryout invitation, accept, reject, remove, start or open message), chat thread (messages, load older, send, mark read, block, unblock, 8 s polling). Lists link to them and reload on return. Endpoint inventory: `docs/kurum-panel-endpoints.md`. Kit tests 79 pass, app tests pass. Not built: course create/edit form, students, attendance, dues, equipment, course space, joins. Not checked on a device; the 403 plan-gate path is untested against the real API.
- (Superseded in part 2026-12-13: the email-verification gate, Kaydettiklerim and Kampanyalar are now built; language switch and home location are still open.) Account area built (Hesap tab, both roles): profile edit (name, phone), notification email switches, interests and blocked kurums (USER only), security (password change then sign out, email change with code steps, sessions list with end and end-all), sign-in methods (list, unlink, link Google and Apple), data export (shared JSON file) and account deletion (password or email code). Endpoints are the `/api/v1/accounts/{a}/...` ones from API docs 13, 17 and 07; GET account, notification-preferences, sessions, identities and blocks were checked against prod with a Kurum account (200; branch-interests 403 as designed). Kit tests 87 pass, app tests pass. Not built: email-verification gate, language switch, home location edit, Kaydettiklerim (saved courses), Kampanyalar. Not checked: device run, linking Google or Apple, deletion and email change against the real API.
