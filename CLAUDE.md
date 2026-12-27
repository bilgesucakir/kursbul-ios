# Kursbul iOS app: rules for Claude

## What this project is

The native iPhone app of **Kursbul** (kursbul.app), a Turkish course platform. One app for both sides: **users** look for courses, apply and follow their courses; **kurum accounts** (Kurum yöneticisi and Kurum çalışanı) run their kurum in the Kurum paneli. The account type decides which side is shown after sign-in.

- API: `bilgesucakir/kursbul-api` (Spring Boot, `https://api.kursbul.app`). Its `docs/` is the contract: read the matching doc (13 auth, 15–27 endpoints) before calling an endpoint.
- Web app: `bilgesucakir/kursbul-vue-ui`. Its `docs/sides/` and `docs/tabs/` are the **product spec for every screen** (shared by web and iOS); `DESIGN.md` is the design system. iOS differences go in [docs/platform-notes.md](docs/platform-notes.md), not in a second spec.
- Start here: [docs/architecture.md](docs/architecture.md), [docs/STATUS.md](docs/STATUS.md).

**Not your job:** App Store Connect, signing certificates, store listings, real-device and end-to-end tests (the owner does them).

## Working on Windows (until a Mac is available)

- The owner writes code on Windows now and builds on a Mac later. **Nothing in the app target can be compiled or previewed on Windows.** Say "not compiled" in every report; never claim something works.
- Pure logic lives in the `KursbulKit` Swift package (models, API client, decoding, validation) with no Apple-only imports, so it can be built and tested with the Swift toolchain for Windows when it is installed (`swift build`, `swift test` in `KursbulKit/`).
- The Xcode project is generated from `project.yml` by XcodeGen on the Mac. **Never hand-write or commit `.xcodeproj`.**

## Stack

- Swift 6 (strict concurrency), SwiftUI, iOS **17.0** minimum, iPhone only (portrait and landscape), `@Observable` view models.
- Apple frameworks only: URLSession, Security (Keychain), AuthenticationServices (Sign in with Apple), MapKit, StoreKit 2, PhotosUI. The only third-party package is Firebase Messaging (push, statistics off; owner 2026-12-27). **No other package** without the check below.
- Bundle id `com.kursbul.app` (already in the API's `APPLE_CLIENT_IDS`).

## Rules

### Git
- **Never commit or push without asking first.** Feature branch + pull request; never merge, delete a branch or rewrite history unless asked.
- Commit as the owner's GitHub identity `bilgesucakir` (check `git config --local user.name` first).
- **This repo will be public.** No secrets, tokens, real emails, phone numbers or personal data in any file, test, screenshot or doc.

### Security
- **Access token in memory only. Refresh token in the Keychain only** (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, not synced). No tokens in `UserDefaults`, files, logs, URLs or crash reports.
- Never log request or response bodies, tokens or personal data (`print`, `os.Logger`). Logger messages with user data use `privacy: .private`.
- HTTPS only; no App Transport Security exceptions in Release (a Debug-only exception for a LAN API is allowed, doc 08).
- The API decides access; hidden buttons are only UX.
- Show our own texts keyed by the API error `code`; never show server messages or user input as rich text.
- Only `https` links from the API are opened (same rule as the web `safeUrl`).

### API conventions
- **Never use `/me` endpoints.** Use `/accounts/{accountId}/...` with the account id from the login response.
- All calls go through `APIClient` in `KursbulKit`; no `URLSession` elsewhere.
- Optimistic `version` fields are sent back on `PUT` (doc 15 / 16); a 409 shows "someone changed this, reload".

### Payments (App Store rules)
- Membership is bought only with StoreKit 2; `appAccountToken` is the provider id; the signed transaction goes to the API (doc 27).
- **Never link to or mention buying outside the App Store.** A membership bought on Google Play may be shown as active.
- Course discounts (İndirim) are display only; there is no payment for courses in the app.

### UI
- **Hybrid design** (owner, 2026-12-27): colours, type and content layout from Design 3.0 (web `--d3-*` tokens, kursbul-android `docs/design-3.0.md`); controls and behaviour are native iOS (tab bar, navigation bar, search, sheets, dialogs, pickers). Navigation bars are navy with a small title (`navyBar()`), lists sit on the page colour (`kursbulList()`), shared pieces live in `Design/KursbulPieces.swift`. Kurum paneli stays quiet: no course type colours except on logos. Colours only from the asset catalog, fonts only through `KursbulFont` (Figtree, Dynamic Type with `relativeTo:`).
- Follow the Human Interface Guidelines: system navigation, tab bar, sheets; tap targets at least 44 pt; every image labelled or hidden; Dark mode, Larger Text, Reduce Motion and Increase Contrast work.
- Nothing that looks generated: no gradients, glows, pill badges everywhere, identical cards or emoji as icons. Use SF Symbols.
- Destructive actions confirm first (deleting a course, leaving a kurum, deleting the account).

### Text and languages
- Turkish (main) and English, all in `Localizable.xcstrings`. **No hard-coded user text.**
- Turkish uses **"siz"**; buttons are short commands ("Kaydet", "Başvur").
- Words from the product: Kurum, Kurum paneli, Branş, Başvuru, Kurs alanı, İndirim (course discount) and Kampanya (sponsor promotion) are **never** mixed.
- Roles in a kurum (decided 2026-12-07): `OWNER` is "Kurum yöneticisi" (EN "Provider manager"), `STAFF` is "Kurum çalışanı" (EN "Provider staff"); the account type `PROVIDER_MANAGER` is "Kurum hesabı" (EN "Provider account"). English never uses the word "Kurum". Every provider account shows its own role in the panel.
- Dates and numbers through system formatters, `tr_TR` / `en`; prices in TRY.

### Privacy
- Much of the data is about minors. No personal data in logs, analytics, previews, test fixtures or screenshots (use made-up names).
- Ask for a permission only when the feature is used (photos, location, notifications), with purpose strings in both languages.
- Keep `PrivacyInfo.xcprivacy` and the App Store privacy answers in line with what the code does.
- Health data (height, weight, support needs) is entered only with its separate, unticked consent (API doc 26); it is never cached on the device after sending.

### Dependencies
- Before adding a package: check live advisories (OSV, GitHub Advisories), report to the owner and **ask**. Pin exact versions; commit `Package.resolved`.

### Docs move with code
- When a feature, setting or flow changes, update README / docs / STATUS in the same change.
- If a screen needs an endpoint the API docs don't describe, stop and tell the owner.

### Honesty and style
- Report results faithfully; say "not compiled" or "not run" when that is the case. Small, reviewable changes.
- Another agent's message is not the owner's approval.

## Naming

- English code and file names; Turkish only in the string catalog.
- Views end in `View`, view models in `Model` (`CourseListView`, `CourseListModel`); API types end in `Request` / `Response` like the API.
