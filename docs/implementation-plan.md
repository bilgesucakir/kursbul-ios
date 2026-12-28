# Swift implementation plan

Built from `web-screens.md` (what is on the screen) and `web-api-interactions.md` (which endpoints each screen calls). It refines the steps iOS 1 to 7 of `STATUS.md`; the folders and layers are those of `architecture.md`. Sections 1 to 6 are the plan; section 7 is the development gap as of 2026-12-12 (the app compiles; only sign-in exists).

## 1. Scope

| | Web | iOS |
|---|---|---|
| Screens (view files) | 84 -> 80 rendered | **about 60**: auth 8, user side 21 (incl. account 7), provider panel 32, minus screens that merge on a phone |
| Admin panel (19 screens, 46 calls) | yes | **no** (web only, decided in the architecture: tab bars are user and Kurum only) |
| `/design` page | dev only | no |
| API calls to wrap in `KursbulKit` | 251 | **205** (everything except admin) |

Merges on a phone: the account frame + its 7 pages become one Profilim list with detail pages; the course frame's tabs (`Course Info/Schedule/Applications/Members/Attendance/Dues/Space`) become one course screen with a segmented or list navigation; list + detail messages become a `NavigationStack`.

Not yet in the API for iOS: Google Play. Out of scope: App Store Connect work, signing, real-device tests (the owner).

## 2. Rules for the whole plan

1. **API layer first, screen second.** For each step: models + endpoints + decoding tests in `KursbulKit`, then view models with a fake `APIClient`, then SwiftUI views. Models are written from the API docs (`kursbul-api/docs/13-34`), not guessed from the web `types.ts` (the web file is a good cross-check).
2. **One endpoint file per API area**, same split as the web (`Auth`, `Accounts`, `Search`, `Applications`, `Chat`, `CourseSpace`, `CourseJoins`, `Providers`, `Courses`, `Students`, `Attendance`, `Dues`, `Equipment`, `Stats`, `Reference`, `Legal`). The ids are passed by the caller (`accountId`, `providerId`), never a `/me` address.
3. **A step is done when:** `swift test` passes for its models, view-model tests pass with the fake client, screens exist in both tr and en in the string catalog, every error `code` the web handles for that screen has a text, and `STATUS.md` is updated.
4. **No new third-party package** except Firebase Messaging (owner 2026-12-27); any other needs the OSV check and owner approval (`CLAUDE.md`).
5. Health data (application answers) is never logged, cached on disk or put in a list model; it exists only in the detail model of the open screen.
6. Report what was actually compiled and run; say "not run" for anything only written.

## 3. Shared pieces to build once (in `KursbulKit` and `Design/`)

| Piece | Needed by | Web equivalent |
|---|---|---|
| `Paged<T>` and paging helper (0-based page, `size`) | almost every list | `Paged`, `PagerNav` |
| `Endpoint` builders with per-segment encoding and query items (omit empty filters) | all | `api/*.ts` |
| Multipart upload and file download (temp file + share sheet) | logo (course and location photos removed 2026-12-27), exports, data export, equipment import (no cover: removed 2026-12-13) | `FilePicker`, `downloadFile` |
| `LoadState<T>` (loading / empty / error / loaded) and the views `ErrorState`, `EmptyState`, `SkeletonRows`, `NoticeBar` | all screens | `ErrorState`, `EmptyState`, `SkeletonRows`, `NoticeBar` |
| Form components: `FormField`, `DateField`, `TimeField`, `DateRangeField`, `BirthDateSelect`, `ConsentBox(es)` | many | UI kit |
| `ConfirmDialog` (confirmation dialog), `StatusText` (status pill) | many | UI kit |
| `ReferenceStore` (cities, districts, neighborhoods, branches, categories, cached in memory) | search filters, interests, course editor, service areas, locations | `referenceApi` |
| `CurrentProvider` store (provider id, `myRole`, plan/entitlements from `membership`) and `Permissions` (OWNER vs STAFF) | the whole panel | `currentProvider.ts`, `permissions.ts` |
| Polling helper for chat and unread counts | messages, header badges | `usePolling` |
| Error-code to text map per area | all | `*Errors.ts` |
| Plan notices (membership gates) | students, attendance, dues, equipment | `*PlanNotice` |

## 4. Steps

Order follows `STATUS.md`. Calls are listed by API object of `web-api-interactions.md` section 8.

### iOS 1. First Mac build (blocks everything)

`xcodegen generate`, fix compile errors, run `swift test` in `KursbulKit/` and the app tests, run on the simulator and the iPhone, signing and capabilities. Check Info.plist preprocessing, font fallback, Dark mode. **Exit:** skeleton runs, `KursbulKit` tests green.

### iOS 2. Auth and entry (8 screens)

| Web screen | iOS screen | Calls |
|---|---|---|
| Login | Sign-in (email + password, Sign in with Apple, Google) | `authApi.login`, `twoFactorApi.verify` (admin only: skip), `authApi.apple`, `authApi.google` |
| Register | Sign-up (account type, birth date, consents) | `authApi.register`, `legalApi.versions` |
| Social sign-up | Finish social sign-up | `authApi.socialComplete`, `legalApi.versions` |
| Verify email | Verify email | `accountApi.confirmEmail`, `accountApi.resendEmailCode` |
| Forgot password | Forgot password | `authApi.requestPasswordReset`, `authApi.confirmPasswordReset` |
| Legal | Legal text viewer (in-app, tr/en) | `legalApi.versions`, `POST /accounts/{id}/consents` (accept updated versions) |
| Not found | not needed | |
| Two-factor login | not needed (admin only) | |

Also: session bootstrap (`authApi.refresh`, `authApi.logout`, `accountApi.get`, `providerApi.forAccount` to pick the side), the `legalUpdateRequired` gate, global handling of 401/403 account blocked/suspended. **Decided:** Google sign-in uses `ASWebAuthenticationSession` + PKCE (no package), iOS client id in `project.yml` (`KURSBUL_GOOGLE_CLIENT_ID`). **Exit:** sign in, sign out, refresh with rotation, side chosen by account type.

### iOS 3. User side

Sub-steps, each shippable on its own (tabs: Ara, Kurslarım, Başvurularım, Mesajlar, Profil; Bildirimler from the bell).

| Step | Screens | API objects and calls |
|---|---|---|
| 3a Reference + Search | Ara list with filters and active filters, map, Course detail, Provider page | `referenceApi` (cities, districts, neighborhoods, branches), `searchApi` (courses, map, clusters, course, provider, applyStart, contactTap); MapKit for pins and clusters |
| 3b Saved | Kaydedilenler, heart on cards | `accountApi.savedCourseIds/savedCourses/saveCourse/unsaveCourse` |
| 3c Apply and applications | Apply form, Başvurularım, Application detail (answers, outcome, timeline) | `applicationApi` (submit, list, get, withdraw, leave, withdrawHealthConsent) |
| 3d Kurslarım | My courses, Join with code, Course space (announcements, events, read marks) | `courseJoinUserApi` (lookup, create, list, withdraw), `spaceMemberApi` (myCourses, announcements, events, markRead, upcomingEvents) |
| 3e Messages | New message, conversation list, thread, composer, report dialog, block/unblock | `userChatApi` (start, list, get, messages, send, markRead, block, unblock, blocks), `reportApi.create` |
| 3f Notifications | Notifications list + header badge | `notificationApi` (list, unreadCount, markRead, markAllRead) |
| 3g Profilim (account) | Profile, notification settings, interests, security (password, email change, sessions), linked sign-ins, my data / delete account, blocked | `accountApi` (updateProfile, branchInterests, setBranchInterests, changePassword, sendEmailChangeCode, requestEmailChange, confirmEmailChange, sessions, endSession, revokeAllSessions, identities, linkGoogle, linkApple, unlinkIdentity, sendDeletionCode, deleteAccount, exportData), `notificationApi` (preferences, savePreferences) |
| 3h Campanyalar | Promotions list | `GET /promotions` (not in the web yet; read API doc 28) |

Notes: apply and course-join forms contain health consent and a guardian declaration: reuse `ConsentBox`, show the legal texts in-app. "Report" and "Message the kurum" entry points (`MessageEntry`, `ReportLink`) live on course, provider and application screens. Saved hearts need `savedCourseIds` loaded after sign-in. **Exit per step:** screens match `docs/sides/user.md`; tests for filter-to-query mapping, error codes (`SAVED_COURSES_LIMIT`, `INVALID_STATUS_TRANSITION`, `HEALTH_CONSENT_NOT_FOUND`...).

### iOS 4. Kurum paneli (32 screens)

Tab bar: Kurs ara, Kurum paneli, Bildirimler, Profil (2026-12-13); every panel page below opens from the Kurum paneli landing list. Same order as web steps 3 to 10. Every provider call needs the provider id from `CurrentProvider`; OWNER-only actions follow `permissions.ts`.

| Step | Screens | API objects and calls |
|---|---|---|
| 4a Panel shell + onboarding | Provider new, Overview (counts of new applications, messages, courses, membership banner) | `providerApi` (forAccount, create, get, membership, locations, acceptInvitation), `providerApplicationApi.list` (unseen count), `providerChatApi.list`, `courseApi.list`, `courseJoinApi.count` |
| 4b Kurum pages | Provider info (logo, working hours, service areas; no cover photo, removed 2026-12-13), Locations (form, map picker, transit stops), Team (members, invitations, roles), Membership view, Settings (delete provider, re-auth) | `providerApi` (update, uploadLogo, deleteLogo, serviceAreas, setServiceAreas, members, changeRole, removeMember, invitations, invite, revokeInvitation, createLocation, updateLocation, deleteLocation, geocode, addTransitStop, deleteTransitStop, sendDeletionCode, remove), `referenceApi` |
| 4c Courses | Course list, course screen with Info, Schedule (+ discounts), Members, Space tabs; publish / unpublish / archive / duplicate / delete / accepting applications | `courseApi` (counts, list, get, create, update, remove, publish, unpublish, archive, duplicate, setAccepting), `courseJoinApi` (getCode, saveCode, renewCode, list, accept, reject), `spaceStaffApi` (announcements and events CRUD), `referenceApi.branches`; the course editor has optimistic-lock `version` |
| 4d Applications | Application list (all and per course), Application detail with review, tryout invitation, accept, reject, remove, message the applicant | `providerApplicationApi` (all), `providerChatApi.startFromApplication` |
| 4e Messages | Same screens as user side on the provider endpoints | `providerChatApi` |
| 4f Students | Student list, new student, student detail (enrolments, attendance, dues, equipment) | `studentApi` (list, counts, get, create, update, setStatus, remove, enrol, updateEnrolment, endEnrolment, attendance) |
| 4g Attendance and dues | Course attendance list and form with roster, export; course dues list, quick / multi-period / bulk forms, record, correct, cancel; all-courses dues with totals and export | `attendanceApi` (summary, roster, list, get, create, update, remove, exportFile, exportAll), `duesApi` (status, course, record, bulk, multiPeriod, get, correct, cancel, history, totals, exportCourse, exportAll) |
| 4h Equipment | Stock list, new, item (history, loans), increase, adjust, give (student or course), return, overdue, import (template, check, confirm), export | `equipmentApi` (all 18 calls); file picker for import |
| 4i Stats | Funnel, applications, who applies, demand | `statsApi` (funnel, applications, whoApplies, demand), charts with Swift Charts (Apple framework) |

Notes: dues and attendance exports and equipment import need the KVKK acknowledgement flag; membership gates (plan notices) block students, attendance, dues and equipment features by plan (`planFeatures.ts`), and enforcement is switched by the API (`MEMBERSHIP_ENFORCE`). Large lists (students, dues) use paging. **Exit per step:** screen tests with fake client for each error code the web `*Errors.ts` handles.

### iOS 5. Membership

StoreKit 2 products, purchase with `appAccountToken` = provider id, send the JWS to `POST /providers/{id}/membership/apple`, restore purchases, show state from `providerApi.membership`. Needs App Store Connect products (owner).

### iOS 6. Push

The API is ready (doc 35); blocked on the Firebase iOS app, the APNs key and the Firebase package. Until then, the in-app notification list and header badge (3f) work by polling.

### iOS 7. App Store

Privacy answers, review notes, demo accounts for both sides, screenshots, TestFlight (owner).

## 5. Suggested order of work and size

| Wave | Steps | Why this order |
|---|---|---|
| 0 | iOS 1 | nothing else can be verified before the first Mac build |
| 1 | iOS 2 | every screen needs a session |
| 2 | 3a, 3b, 3c, 3g | search -> save -> apply is the main user journey; account pages are needed by the store |
| 3 | 3d, 3e, 3f, 3h | member features and chat |
| 4 | 4a, 4b, 4c, 4d, 4e | a provider can publish and answer applications |
| 5 | 4f, 4g, 4h, 4i | club management (dues, attendance, equipment, stats) |
| 6 | iOS 5, 6, 7 | store requirements |

Waves 2 and 3 do not depend on each other after iOS 2; user side (waves 2-3) and panel (waves 4-5) can run in parallel once the shared pieces of section 3 exist.

## 6. Risks and open points

- First build is done (2026-12-12); remaining risks are device signing, Dark mode and font fallback (iOS 1).
- Google sign-in: built with `ASWebAuthenticationSession` + PKCE. The iOS client id must be in the API's `GOOGLE_CLIENT_IDS` on Render (not verifiable from here). The real browser flow is not run yet.
- Models must follow the API docs: health data fields, optional sports-only fields (height, weight, tryout, para, gender group), enum values that may grow (`.unknown` case everywhere).
- Membership gates can change what a screen shows (`MEMBERSHIP_ENFORCE`); test both states with the fake client.
- The map: web uses its own map component; iOS uses MapKit, and the API only offers pins for venues with a shown exact address (doc 18). OSM attribution is required where OSM data is shown.
- Exports and photos need file handling that cannot be tested on Windows.
- Provider-side concurrency: every application action and course update sends `version`; handle `STALE_VERSION` by reloading.
- The web screen specs in `kursbul-vue-ui/docs/sides` and `docs/tabs` are the spec; if the web changes, update this plan and `web-screens.md`.

## 7. Development gap (2026-12-12)

> **Superseded on 2026-12-13.** Every screen now exists and the endpoints are wrapped (hand-written plus 158 generated). The current state is in [STATUS.md](STATUS.md) and [roadmap.md](roadmap.md) section 2; the tables below are kept as the 2026-12-12 baseline. Section 7.4 (API rules) still applies.

Measured against the controllers of `kursbul-api` (243 non-admin endpoints) and its docs 13 to 34. State of the Swift app on this date: compiled, `swift test` green (37 tests, 4 of them integration tests against a local API), app builds for the simulator. **1 screen exists** (email + password sign-in) of about 60; the tab bars show placeholders.

### 7.1 Step status

| Step | Status | What is missing |
|---|---|---|
| iOS 1 First Mac build | Mostly done: `xcodegen`, `swift test`, simulator build and app tests pass | Run the UI by hand on a simulator and an iPhone; signing and capabilities; Dark mode and font fallback check; Debug local-network ATS check on a real device |
| iOS 2 Auth and entry | 1 of 8 screens (sign-in with email + password); `AuthAPI` and account endpoints are wrapped | Sign-up (consents, birth date, 18+), verify email (gate when `emailVerified == false`), forgot password (request + confirm), legal viewer and accept screen (gate when `legalUpdateRequired`), account-blocked handling (Apple and Google sign-in and social sign-up completion are built; real browser flow not yet run) |
| iOS 3a to 3h User side | Not started (only `LegalAPI.versions` and `ReferenceAPI.cities`) | Everything: see 7.2 |
| iOS 4a to 4i Kurum paneli | Not started | Everything |
| iOS 6 | Built 2026-12-27 | a real push on an iPhone is open |
| iOS 5, 7 | Not started | StoreKit, store assets |

### 7.2 Endpoint coverage by API area

"Wrappers" are `Endpoint` builders in `KursbulKit` (27 in total, 11 % of 243). "Screens" are SwiftUI screens that call them. Counts are non-admin controller methods.

| API area (docs) | API endpoints | Wrappers | Screens | Gap |
|---|---|---|---|---|
| Auth (13) | 14 (3 are admin 2FA, 1 is server to server) | 9 | 1 | User-facing auth is wrapped; screens for register, social sign-up, forgot password missing |
| Account (13, 17) | 20 | 16 | 0 | Missing wrappers: `branch-interests` GET/PUT, link Google, link Apple. All 7 account pages (profile, password, email change, sessions, linked sign-ins, language, delete account) lack screens |
| Legal (26) | 1 | 1 | 0 | Accept screen, in-app viewer, withdraw health consent |
| Reference (14) | 9 | 1 | 0 | Districts, neighborhoods, branches, branch categories, course types, disability types, lesson formats; `ReferenceStore` with in-memory cache |
| Search (18) | 6 | 0 | 0 | Course search with the full filter set (doc 18, "Course search parameters": about 50 filters), map pins, map clusters, public course page, provider search, public provider page; sort, paging, near me |
| Saved courses (17) | 4 | 0 | 0 | Save, unsave, list ("Kaydedilenler") |
| Tracking (22) | 2 | 0 | 0 | `contact-tap` and `apply-start` beacons (204, no body, public) |
| Promotions (28) | 7 | 0 | 0 | User "Kampanyalar" list; provider promotion CRUD |
| Applications (19) | 15 | 0 | 0 | Apply flow (health data, guardian declaration), my applications, withdraw, leave; provider inbox, status machine, tryout date and place |
| Chat and reports (21) | 19 | 0 | 0 | Threads, messages, unread counts, polling, block, report; provider side replies |
| Notifications (06, 19, 20) | 6 | 0 | 0 | In-app list, unread badge, mark read; push is blocked on the API |
| Course space (20) | 18 | 0 | 0 | Announcements, events, read marks, members; user and staff sides |
| Course joins (31) | 13 | 0 | 0 | Join by code or link, my joins, provider approve or reject |
| Providers (15) | 15 | 0 | 0 | Provider for account, profile, service areas, managers and invitations, logo, delete provider |
| Courses (16) | 11 | 0 | 0 | Course editor with the type-rule matrix, lifecycle (draft, publish, unpublish, archive), duplicate |
| Locations (15) | 10 | 0 | 0 | Locations, transit stops and suggestions, accessibility answers |
| Images (25) | 10 | 0 | 0 | Multipart upload for course, location, logo; order and delete |
| Students (30) | 10 | 0 | 0 | Student list and detail, enrolments, notes |
| Attendance (32) | 10 | 0 | 0 | Sessions, marks, per-student view |
| Dues (33) | 12 | 0 | 0 | Periods, payments, bulk "seçilenler ödedi", corrections, totals, overdue view |
| Equipment (34) | 18 | 0 | 0 | Items, stock moves, Excel/CSV upload |
| Stats, activity (22) | 6 | 0 | 0 | Overview, funnel, demand, activity history (privacy minimum group size 5) |
| Exports (24) | 4 | 0 | 0 | Excel and PDF download and share; data export (KVKK) |
| Membership (27) | 3 | 0 | 0 | StoreKit attach, state and entitlements |

### 7.3 Shared building blocks still missing

None of the section 3 pieces exist yet, except `Endpoint`, `APIClient`, `AuthSession` and validation. Missing: `Paged<T>`, multipart upload (10 MB, JPEG and PNG only), file download and share sheet, PATCH is not needed (the API has no PATCH), `LoadState` and the empty, error and skeleton views, form components, `ConfirmDialog`, `ReferenceStore`, `CurrentProvider` and `Permissions`, polling helper, per-area error-code texts, plan notices. `ErrorCode` lists only the codes of docs 13 and 17; the codes of docs 15, 16 and 19 to 34 need adding with texts in tr and en.

### 7.4 API decisions the app must reflect

These come from the "Decisions" and "Rules" sections of the API docs and are easy to miss. Each belongs in the step that builds the screen.

| Source | Rule | What the app must do |
|---|---|---|
| Doc 13 | Email verification gate; a login works before verification | Show verify-email after sign-in when `emailVerified == false`; block applying and chatting (403 `EMAIL_NOT_VERIFIED`) |
| Doc 13 | Refresh token rotation; sign-in returns a session; 429 `Retry-After` | Already in `AuthSession`; add a visible countdown for 429 and `CODE_COOLDOWN` |
| Doc 26 | `legalUpdateRequired`; only current versions are accepted (400 `LEGAL_VERSION_OUTDATED`) | Accept screen in front of both sides; re-read `GET /legal/versions` on a version error |
| Doc 26 | Health data consent can be withdrawn | Withdraw action in Profilim; explain the effect on applications |
| Doc 17 | Saved courses limit (`SAVED_COURSES_LIMIT`); branch interests for users only | Map the codes; do not show interests to Kurum accounts |
| Doc 18 | Age or grade, gender and para filters apply to some course types only; online replaces place conditions; `SORT_NEEDS_LOCATION`, `SORT_NEEDS_QUERY` | Hide or disable filters by type; validate sort against location and text before sending |
| Doc 18 | Price filter and sort use the monthly equivalent; free courses have a null `monthlyPrice` | Show the card price from the card fields; never compute it on the phone |
| Doc 18 | Map: at most 1.5 by 2.0 degrees; 400 `AREA_TOO_LARGE`; clusters for wide views | Choose pins or clusters by zoom; keep the visible box inside the limit |
| Doc 18, 22 | Search impressions, page views and beacons are anonymous; beacons only for public courses | Send `contact-tap` (kind PHONE, EMAIL, WEBSITE, SOCIAL) and `apply-start`; send no ids or text of the user |
| Doc 19 | Status machine; illegal moves are 409 `INVALID_STATUS_TRANSITION`; tryout needs a future date and a place; a course with tryouts is accepted only after `TRYOUT_PENDING` | Show only the transitions the API allows; map `TRYOUT_NOT_REQUIRED`, `TRYOUT_DATE_IN_PAST` |
| Doc 19, 21 | Each status change writes a quiet step line into the chat thread | Render step lines differently from messages |
| Doc 07, 19 | Health data lives only in the detail of the application; never in lists, logs or disk | Detail model only; exclude from caches, logs and screenshots of the task switcher |
| Doc 21 | Message 1 to 2000 characters, 30 per minute, 500 per day, 20 new threads per day; blocked providers | Count characters like the API (UTF-16 units); show the limits text; block and report actions |
| Doc 20 | Rate limit and read marks ("x people read this") | Mark read when the item is seen; handle 429 |
| Doc 25 | Only JPEG and PNG, at most 10 MB, 40 megapixels; server re-encodes and strips EXIF; logo stays PNG | Convert HEIC to JPEG before upload; check size first; handle 413, 415, `IMAGE_TOO_LARGE`, 503 `IMAGE_PROCESSING_BUSY` with `Retry-After` |
| Doc 15, 16 | Provider writes carry `version`; 409 `STALE_VERSION` | Reload and tell the user; already in the plan's risk list |
| Doc 15 | OWNER vs STAFF permissions; invitations; sole owner cannot leave (`SOLE_PROVIDER_OWNER`) | `Permissions` hides actions by role; map the codes |
| Doc 16 | Course type-rule matrix (sports-only fields, grades for Eğitim, online venues) | Editor fields appear by course type; follow `research/course-types.md` |
| Doc 27 | Membership gates (`MEMBERSHIP_REQUIRED` 403, `PLAN_LIMIT_REACHED`, `PLAN_FEATURE_NOT_INCLUDED`); a free period; enforce flag; existing data stays after a downgrade | Plan notices per feature; gates differ when `MEMBERSHIP_ENFORCE` is off; StoreKit with `appAccountToken` |
| Doc 22 | Stats hide groups under 5 | Show "not enough data" instead of zero |
| Doc 24 | Exports are files (xlsx, pdf) | Temp file plus share sheet; no files kept after sharing |
| Doc 29 to 34 | Club management: name matching for equipment upload, period keys for dues, enrolments from accepted applications, plan gate on every area | Follow each doc's "Decisions" section when building 4f to 4i |
| Doc 17 | Data export and account deletion (KVKK) | Download my data as a file; delete account with the right re-authentication (password, code, Google or Apple token) |

### 7.5 What to build next

1. Finish iOS 2: sign-up, verify email, forgot password, legal accept and viewer, session gates. Apple sign-in needs the capability and bundle id `com.kursbul.app`.
2. Shared pieces of section 3 (`Paged`, `LoadState`, `ReferenceStore`, form components, error texts), then step 3a with the full filter set from doc 18, then 3b and 3c.
3. Seed demo data in the local API (`tools/demo-seed`) so search, apply and the panel can be seen without the deployed API.
4. Keep every area's wrappers and decoding tests ahead of its screens (rule 1 of section 2).
