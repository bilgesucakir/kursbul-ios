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

## 2. Where each area stands

"Look" is open everywhere: the app still has the old cobalt colours, no bundled font and no app icon.

| Area | Works today | Missing or wrong |
|---|---|---|
| Sign-in and gates | Email, Apple, Google, sign-up, verify, forgot password, legal update, guest "Kurslara göz at" | Resend countdown; Apple and Google not tried for real |
| Ara | List, filters, pins, course and kurum page, save, report | Branch, time and near-me filters, filter chips, clusters, venue map, course finder ("Bana kurs bul"), social links and stops on the kurum page |
| Başvur, Başvurularım | Form, list, detail, withdraw, leave | Wrong defaults (Phase 1), step form, field errors, status history |
| Kurslarım, Kurs alanı | List, join by code, announcements, events | Weekly Program, own Yoklama and Aidat |
| Mesajlar (user) | List, thread, block, report | No polling, no unblock in the thread, kurum logo |
| Bildirimler | List, badge, opens pages | Weekly course digest, aidat reminder dates, day groups |
| Profil | All account pages, saved courses | Görünüm (theme) |
| Kurum: Kurslar | List, create, edit, publish, photos | Takvim tab, tab counts, warning before losing changes |
| Kurum: Üyeler, Yoklama, Aidat | All tabs exist | Wrong data (Phase 1), single and multi-period aidat, date filter |
| Kurum: Öğrenciler, Malzeme | Lists, details, stock, import, export | Editing an enrolment, attendance Excel for all courses, forms start pre-answered |
| Kurum: Bilgiler, Konumlar, Ekip | Forms, geocoding, stops, team | Working-hours editor, pin picker, stop suggestions |
| Kurum: İstatistikler | Numbers | The approved chart design |
| Kurum: Üyelik | State and limits | Plan name, free month, comparison, buying |
| Plan rules (Başlangıç / Profesyonel) | none | Everything is shown to every plan |
| Push, buying | none | Phases 7 and 8 |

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
| Bulk aidat sends the page's date for everyone, so a **yearly** course can record the wrong 12 months | Send each student's own period |
| Aidat can only be recorded in bulk, dated today, with no amount or note | Add the single record form |
| Malzeme starts pre-answered: "returnable", "lost", "good condition" | Start empty and required |
| Başvur starts with today as birth date and "Kadın" as gender | Start empty and required |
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
- **Library:** this needs Firebase Messaging, the app's first third-party package. It needs a vulnerability check and the owner's yes.
- **Owner:** iOS app in Firebase, APNs key, push capability.

### Phase 8. Buying the membership (M)
- **App:** StoreKit 2 buy, upgrade, downgrade, restore, and hand in unfinished purchases again. A Google Play membership is shown, without buy buttons.
- **API:** endpoint and App Store notifications are built, never tried with a real purchase.
- **Owner:** check in App Store Connect that prices are 349,99 and 699,99 TL (they were set up before the 2026-12-25 change) and that both have the free month; set `APPLE_BUNDLE_ID` and `APPLE_PRODUCTS_*` on Render. `Sandbox` must be allowed for TestFlight **and while Apple reviews the app**.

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
| 3 | Geçmiş (activity log) is in the iOS panel but not in the Android menu | Keep it out of the first release | Phase 5 |
| 4 | Firebase Messaging as the first third-party package? | Yes, the server already uses Firebase | Phase 7 |
| 5 | Final logo and app icon | Use the wordmark until then; an icon is needed for TestFlight | Phase 9 |

## 6. Not planned

iPad, admin pages, profile photos, kurum cover photo, course payments, browser push. Not built on any platform yet: course-shape loading indicator, reminder before a deneme dersi, notice when a membership payment fails.
