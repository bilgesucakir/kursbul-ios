# Kursbul iOS roadmap

Rewritten 2026-12-27 (replaces the 2026-12-13 version, which is in git history). Read against `kursbul-ios` `e2ba091`, `kursbul-api` `c1b496d`, `kursbul-android` `53e6fd9` and `kursbul-vue-ui` `316323c`.

This page says **what is left and in which order**. Owner decisions: [handover.md](handover.md). Endpoints and error codes: [implementation-plan.md](implementation-plan.md). Screen spec: the web repo. Phone model: the Android app.

**In short:** nearly every screen exists, but the code stopped on 2026-12-13. What is left is (1) a few places that can save wrong data, (2) the look, (3) what web and Android gained since, (4) push, (5) buying, (6) release.

**Checked on 2026-12-27**

| Check | Result |
|---|---|
| Kit tests | 95 run, 4 skipped (integration tests), 0 failures |
| Simulator build | passes |
| API client regenerated from today's API, in a scratch copy | tests and build pass, no code change needed |
| Run on the simulator (iPhone 17, iOS 27, dark) | opens signed in as the demo kurum; Genel bakış, Kurs ara and Üyelik load live data |
| Not run | the user side signed in, every save / send / delete, light mode, a real iPhone |

## 1. Fixed decisions

**Tabs** (owner 2026-12-13)

| Account | Tabs |
|---|---|
| `USER` | Ara · Kurslarım · Başvurularım · Mesajlar · Profil (Bildirimler from the bell) |
| `PROVIDER_MANAGER` | Kurs ara · Kurum paneli · Bildirimler · Profil |

**Order** (owner 2026-12-26): the app step by step, then push, then buying, then final checks on all platforms.

**Design is a hybrid** (owner 2026-12-27): the app fits web and Android and the colours match, but it is a native iOS app. **Colour, type and content layout come from Design 3.0; controls and behaviour come from iOS.** Where they conflict, the control stays native and takes our colour.

| Native iOS, tinted | Design 3.0, same as web and Android |
|---|---|
| Tab bar, navigation bar, back swipe | Palette, light and dark: band `#002A5E`, action `#0067E6`, page, surface, ink |
| Buttons (system styles; 44 pt or more) | Meaning of button colours: blue save, green go / contact / Excel, soft red delete |
| Sheets, alerts, confirmation dialogs, menus | Five course type colours, always with the type's name |
| Switches, segmented control, date and time pickers | Status label colours and words |
| Search field, pull to refresh, swipe actions, share sheet | Course row, course and kurum page order, fixed section colours |
| MapKit, SF Symbols, haptics | Figtree in content, wordmark, course type icons |

So we do **not** port Android's own bottom bar, pill switch, dialogs or buttons. User pages and sign-in get the full look, Kurum paneli the quiet one.

## Now: the order of work (owner 2026-12-27)

User side first, then the kurum side with the same steps. The web is the reference for functions and wording; the phone may lay them out differently. **Every search, filter and sort the web has must also be in the iOS app** (owner), search under the title, filter and Sırala at the top left. The names are in [filter-names.md](filter-names.md).

| Step | Part | State |
|---|---|---|
| 1. Fix existing user pages | Bell at the top right of every tab, filter and Sırala at the top left, "Davet kodu ile katıl", heart at the top right of a course, no separate kurum search, theme colours, green send button, Google and Apple buttons alike | Written, on the simulator; waits for the owner |
| 2. Add missing functions (user) | All web filters and Sırala in Ara; Program, Yoklama, Aidat in the course space; location and notification questions | Written, on the simulator; waits for the owner |
| 3. New page (user) | Course finder, "Ne arayacağınızı bilmiyor musunuz?" | Written, on the simulator; waits for the owner |
| 4. Rest of the user side | Başvur in steps with empty defaults, status history, messages that refresh by themselves, unblock in the thread, map clusters, venue maps, contact links, notification days, resend countdown, Görünüm | Written, tried on the simulator (light and dark) with a local account; waits for the owner |
| 5. Kurum side | Compare each page with the web, then: fix, add missing functions, new pages (phases 1, 5 and 6); bulk aidat with a payment date per student, as on the web. Order (owner): C new pages, B missing functions, A wrong-data fixes | In progress: C done (Takvim, İstatistikler); B done (search, filters and sorts, aidat by month range, aidat with each student's own period, amount, date and note, working hours, pin picker); A: Malzeme done, the rest of Phase 1 open |
| 6. Push, buying, release | Phases 7, 8, 9 | Push built, a real push on an iPhone is open; buying and release not started |

Who does what next, with the owner's test list and the push setup: [yapilacaklar.md](yapilacaklar.md).

The phases below keep the details; where a phase and this table differ, the table is right.

## 2. Where each area stands

The new look (Design 3.0 colours, Figtree) is on every page; the app icon is still open.

| Area | Works today | Missing or wrong |
|---|---|---|
| Sign-in and gates | Email, Apple, Google, sign-up, verify, forgot password, legal update, guest "Kurslara göz at" | Apple and Google not tried for real |
| Ara | List, filters, map with clusters, course and kurum page with venue map, stops and links, save, report, course finder | – |
| Başvur, Başvurularım | Form in steps, list, detail with Süreç, withdraw, leave | – |
| Kurslarım, Kurs alanı | List, join by code, Program, Yoklama, Aidat, announcements, events | – |
| Mesajlar (user) | List, thread, both refresh by themselves, block, unblock, report | – |
| Bildirimler | List by day, badge, aidat reminder dates, opens pages | – |
| Profil | All account pages, saved courses, Görünüm (theme, language) | – |
| Kurum: Kurslar | List, create, edit, publish, Takvim (no photos, owner 2026-12-27) | Tab counts, warning before losing changes |
| Kurum: Üyeler, Yoklama, Aidat | All tabs, aidat per student, date filters | Web's Yoklama flow |
| Kurum: Öğrenciler, Malzeme | Lists, details, stock, import, export | Editing an enrolment, attendance Excel for all courses |
| Kurum: Bilgiler, Konumlar, Ekip | Forms, geocoding, stops, team | Stop suggestions |
| Kurum: İstatistikler | Tiles and charts per question, period and course menus | – |
| Kurum: Üyelik | State and limits | Plan name, free month, comparison, buying |
| Plan rules (Başlangıç / Profesyonel) | none | Everything is shown to every plan |
| Push | Register, remove, open the page on tap | A real push on an iPhone; weekly digest opens the search |
| Buying | none | Phase 8 |

## 3. Phases

Size compares the phases with each other: S, M, L. Each phase is one or more small pull requests.

**A phase is done when** kit and app tests pass, texts exist in tr and en, every page was looked at in light and dark on the simulator, `STATUS.md` is updated, and the owner has seen it.

### Phase 0. Catch up (S)
- Regenerate the API client (adds devices, member yoklama and aidat, application history, kurum logo in chats, `freeTrial`).
- Replace the removed "free period" state in the hand-written membership code with plan + `freeTrial`.
- Fix old rules in `CLAUDE.md`, `architecture.md` and `KursbulFont` (cobalt, Alegreya Sans, "Working on Windows").
- Add a macOS check on pull requests; this repo has none.

### Phase 1. Stop wrong data and follow the plan (M)
Before the look, because these can save something false. Android had most of them too and fixed them on 2026-12-26.

| Problem found in the code | Fix |
|---|---|
| Bulk aidat sends the page's date for everyone, so a **yearly** course can record the wrong 12 months | **Done 2026-12-27:** each student's own period is sent |
| Aidat can only be recorded in bulk, dated today, with no amount or note | **Done 2026-12-27:** amount, date and note per student, one or several |
| Malzeme starts pre-answered: "returnable", "lost", "good condition" | **Done 2026-12-27:** empty and required |
| Başvur starts with today as birth date and "Kadın" as gender | **Done 2026-12-27:** empty and required |
| Course form hides "Uyarlamalar" and "Refakatçi" for the standard approach but still sends old values | Always show them |
| Accepting a join request cannot keep the discounted price | Add the choice |
| Every kurum sees every page, whatever its plan or role | One `PlanAccess` + role check: hide what the plan lacks, only Üyelik explains Profesyonel |
| Many API errors show a general sentence | Add the texts, at the field where possible |

Rules go into `KursbulKit` with tests, as Android has them in `core`.

### Phase 2. Hybrid design foundation (M)
- Design 3.0 colours in the asset catalog, Figtree bundled with its licence, type icons, app icon slot (final logo is open).
- Shared pieces restyled once in `Design/`: course row, status label, section card, message box, empty and error states, button colours.
- **Try it on two pages first:** Ara (full look) and Kurum paneli (quiet). The owner approves both before any other page changes. Main question there: how the navy band sits with the native navigation bar.

### Phase 3. Sign-in and Ara (L)
Sign-in pages, then list, filters and chips, map with clusters, course page, kurum page, course finder. Near me asks for location only when tapped.

### Phase 4. User tabs (L)
Başvur in steps, Başvurularım with history, Kurslarım, Kurs alanı (Program, Yoklama, Aidat, Duyurular, Etkinlikler), Mesajlar with polling, Bildirimler, Profil with Görünüm.

### Phase 5. Kurum paneli, main pages (L)
Genel bakış, Kurslar and course form, Takvim (one week, as on Android), Başvurular, Mesajlar, Bilgiler with working hours, Konumlar with pin picker and stops, Ekip, Ayarlar.

### Phase 6. Club management (L)
Üyeler, Yoklama, Aidat with several periods, Öğrenciler, Malzeme with late returns, İstatistikler with Swift Charts, Excel buttons everywhere with the server's file name, Üyelik (read only).
Use kursbul-android `docs/comparison-investigation-kurum.md` as the checklist for phases 5 and 6.

### Phase 7. Push (M)
- **App:** register after sign-in, remove at sign-out, ask permission after the first application or message, open the right page on tap.
- **API, small change likely:** the server addresses phones by Firebase installation ID and sends only an Android block. iOS probably needs its own block for sound and grouping. The API doc says no change is needed; test this first.
- **Library:** Firebase Messaging 13.3.0, approved by the owner 2026-12-27, statistics off.
- **Owner:** iOS app in Firebase, APNs key and push capability are done (2026-12-27).
- **Built 2026-12-27**, tried with simulated pushes. Open: a real push on an iPhone, sound and grouping, the weekly digest.

### Phase 8. Buying the membership (M)
- **App:** StoreKit 2 buy, upgrade, downgrade, restore, and hand in unfinished purchases again. A Google Play membership is shown, without buy buttons.
- **API:** endpoint and App Store notifications are built, never tried with a real purchase.
- **Owner, payouts:** the Google Play bank account is verified (2026-12-28); Apple's paid apps agreement, bank account and tax forms are active since 2026-12-06. Open: Apple's answer on the Small Business Program.
- **Owner:** check in App Store Connect that prices are 349,99 and 699,99 TL (they were set up before the 2026-12-25 change) and that both have the free month (on 2026-12-06 they were recorded as 249,99 and 499,99 without one). `APPLE_BUNDLE_ID`, `APPLE_PRODUCTS_*` and the notification address are set since 2026-12-06 (API `docs/STATUS.md`). `Sandbox` must be allowed (`APPLE_ENVIRONMENTS` on Render) for TestFlight **and while Apple reviews the app**.

### Phase 9. Release (M)
Real iPhone test of both sides, Larger Text, VoiceOver, privacy answers, demo accounts for Apple, screenshots, TestFlight, then the final check on all three platforms.

## 4. What depends on what

- 0 → 1 → 2 → the rest. Phases 3–4 (user) and 5–6 (kurum) touch different files and could swap.
- Push and buying need owner setup. It can start any time, so it does not hold up phases 7 and 8.
- **First TestFlight:** after phase 4 the user side is complete; after phase 6 both sides are.

## 5. Questions for the owner

| # | Question | Suggestion | Needed by |
|---|---|---|---|
| 1 | Long lists: numbered pages as on Android, or load while scrolling? | Load while scrolling; it is the iOS habit and already built | Phase 2 |
| 2 | Kampanyalar: iOS has it, Android dropped it, the web has no user page | **Decided 2026-12-27 (owner): removed from the app** | Done |
| 3 | Geçmiş (activity log) is in the iOS panel but not in the Android menu | **Decided 2026-12-28 (owner): removed from the app; only the platform admin sees the log, on the web** | Done |
| 4 | Firebase Messaging as the first third-party package? | **Decided 2026-12-27 (owner): yes, without statistics** | Done |
| 5 | Final logo and app icon | Use the wordmark until then; an icon is needed for TestFlight | Phase 9 |

## 6. Not planned

iPad, admin pages, profile photos, kurum cover photo, course payments, browser push. Not built on any platform yet: course-shape loading indicator, reminder before a deneme dersi, notice when a membership payment fails.
