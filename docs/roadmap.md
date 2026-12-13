# Kursbul iOS roadmap

Written 2026-12-13 after pulling `kursbul-api` (main `5d59d13`), `kursbul-vue-ui` (main `d71e0d3`), `kursbul-android` (main `facb7e2`) and reading their docs. This page says **which screens the Swift app has, which it still needs, and in which order to build them**. The details of each step (endpoints, rules, error codes) stay in [implementation-plan.md](implementation-plan.md); the screen spec stays in the web repo (`kursbul-vue-ui/docs/sides`, `docs/tabs`).

> **State on 2026-12-13 (end of day):** all screens in section 2 are built locally and **not committed**. Kit tests pass (93), the app builds for the simulator; nothing has been run on a simulator or device. Step 0.1 below (land the work on a branch + PR) is still open.

## 1. Tab bars (owner decision, 2026-12-13)

| Account type | Tabs, in order |
|---|---|
| `USER` | **Ara** · **Kurslarım** · **Başvurularım** · **Mesajlar** · **Profil** |
| `PROVIDER_MANAGER` | **Kurs ara** · **Kurum paneli** · **Bildirimler** · **Profil** |

What follows from it:

- **User side has no Bildirimler tab.** The inbox opens from a bell (with the unread count) in the navigation bar of Ara and Kurslarım; email switches stay under Profil › Bildirimler.
- **Kurum side has no Mesajlar tab.** Mesajlar stays a page inside Kurum paneli (as now) and the Kurum paneli tab carries a badge = new applications + unread threads. New-message notices in Bildirimler deep-link into the panel thread.
- **Kurum paneli is a landing list:** Özet (what is waiting) on top, then the pages Kurslar, Öğrenciler, Aidat, Malzeme, Başvurular, Mesajlar, İstatistikler, and a **Kurum** section (Bilgiler, Konumlar, Ekip, Üyelik, Ayarlar).
- **Changes to the current code (done 2026-12-13):** user tab `tab.discover` "Keşfet" → "Ara" (`tab.search`); kurum tabs reorder from (Kurs ara, Kurum paneli, Hesap, Bildirimler) to (Kurs ara, Kurum paneli, Bildirimler, Profil) and rename "Hesap" → "Profil"; `PanelPageID` gains `students`, `dues`, `equipment`.
- **Docs updated with it (2026-12-13):** this repo's `STATUS.md`, `architecture.md`, `implementation-plan.md`; web `DESIGN.md`, `docs/sides/provider.md` §7, `docs/sides/user.md` §3, `docs/tabs/course-search.md`; Android `docs/architecture.md`, `docs/platform-notes.md`, `docs/STATUS.md` §3. The Android code still has 3 Kurum tabs and Keşfet. English names to confirm: Search · My courses · Applications · Messages · Profile / Find courses · Provider panel · Notifications · Profile.

## 2. Screen inventory

Legend: ✅ exists (built, local) · 🟡 exists but read-only or partial · ⬜ missing · ➖ not on iOS.

### 2.1 Entry and auth

| Screen | State | Notes |
|---|---|---|
| Launch, Offline, Unsupported account (admin) | ✅ | `RootView` |
| Sign-in (email + password, Apple, Google) | ✅ | Apple sheet and Google browser flow not run for real |
| Social sign-up completion | ✅ | shared by Apple and Google |
| Sign-up (account type, birth date 18+, consents) | ✅ built 2026-12-13, not run | `authApi.register`, `legalApi.versions` |
| Verify email (gate when `emailVerified == false`) | ✅ built 2026-12-13, not run (no resend cooldown timer yet) | code + resend with cooldown |
| Forgot password (request code, set new password) | ✅ built 2026-12-13, not run | |
| Legal update gate (`legalUpdateRequired`) + in-app legal text viewer | ✅ built 2026-12-13, not run (texts open as links, no in-app viewer) | 5 texts × tr/en |
| Guest mode (signed-out Ara, "sign in to see…" on other tabs) | ✅ built 2026-12-13, checked on the simulator: a "Kurslara göz at" link on the sign-in screen opens Ara in a sheet, no tab bar (owner decision 2026-12-13, like Wingmark); save, apply and message return to sign-in; reporting is hidden |
| Two-factor login | ➖ | admin only |

### 2.2 User side

| Tab | Screen | State |
|---|---|---|
| **Ara** | Search list (text, il/ilçe, near me, sort, paging) | ✅ built 2026-12-13, not run (no "near me" yet) |
| | Filter sheet (full doc 18 set: type, branch, age/grade, format, days/times, price, İndirimli, sports-only, accessibility) + active filter chips | 🟡 built without branch picker, times and chips |
| | Map (MapKit pins; **clusters** for wide views, `GET /courses/map/clusters`, new 2026-12-11) | 🟡 pins built; clusters wrapped, not drawn yet |
| | Course detail (price/discount, schedule, venue map, save heart, contact buttons with beacons, Mesaj gönder, Bildir) | ✅ built 2026-12-13, not run (no venue map) |
| | Provider page | ✅ built 2026-12-13, not run |
| | Apply form (Kendim / Çocuğum / Başka biri, guardian, health answers + consent, legal consents) | ✅ built 2026-12-13, not run |
| | Notifications inbox (from the bell) | ✅ built 2026-12-13, not run |
| **Kurslarım** | My courses list | ✅ built 2026-12-13, not run |
| | Join with a code | ✅ built 2026-12-13, not run |
| | Kurs alanı (announcements, events, read marks, upcoming events) | ✅ built 2026-12-13, not run |
| **Başvurularım** | Applications list (status filter) | ✅ built 2026-12-13, not run |
| | Application detail (answers, outcome, timeline, withdraw, leave, withdraw health consent, Mesaj gönder) | ✅ built 2026-12-13, not run (no timeline) |
| **Mesajlar** | Conversation list, thread (step lines), new message, report, block/unblock | ✅ built 2026-12-13, not run (own `UserThreadView`; no unblock and no polling yet) |
| **Profil** | Hub, profile edit, notification switches, interests, blocked kurums, security (password, email change, sessions), sign-in methods, my data + delete account, sign out | ✅ |
| | Kaydettiklerim (saved courses) | ✅ built 2026-12-13, not run |
| | Kampanyalar (sponsor promotions, `GET /promotions`) | ✅ built 2026-12-13, not run |
| | Language, home location | ✅ built 2026-12-13, not run (email language `TR`/`EN` and home il/ilçe/mahalle in Profil; the app language opens iOS Settings) |

### 2.3 Kurum side

| Tab | Screen | State |
|---|---|---|
| **Kurs ara** | Same screens as user Ara, without save / apply / message | ✅ built 2026-12-13, not run (shared code, `PublicActions`) |
| **Kurum paneli** | Özet (waiting items, course and kurum hints, `NO_PROVIDER` state) | ✅ |
| | First time: Kurum oluştur / Davet kodum var | ✅ built 2026-12-13, not run |
| | Kurslar list (counts by status) | ✅ |
| | Course detail (publish, unpublish, archive, duplicate, delete, accepting toggle) | ✅ |
| | Course create / edit form (Bilgiler + Program ve ücret + İndirim, type rules, branch picker, `version`) | ✅ built 2026-12-13, not run (no sub-branch picker) |
| | Course › Başvurular | ✅ |
| | Course › Üyeler (students, join code, pending joins) | ✅ built 2026-12-13, not run |
| | Course › Kurs alanı (announcements and events CRUD) | ✅ built 2026-12-13, not run |
| | Course › Yoklama (list, take/edit with roster, Excel export) | ✅ built 2026-12-13, not run |
| | Course › Aidat (period picker, record, bulk, several periods, correct, cancel, **payment reminder**, new 2026-12-12) | 🟡 built: period, single and bulk record, correct, cancel, reminder; "several periods" wrapped, no screen |
| | Başvurular list + detail (review, tryout, accept, reject, remove, message) | ✅ |
| | Mesajlar list + thread (send, older, read, block, polling) | ✅ |
| | Öğrenciler: list, new, detail (enrolments, attendance, dues, equipment) | ✅ built 2026-12-13, not run |
| | Aidat menu page (totals, paid-until / overdue, export) | ✅ built 2026-12-13, not run |
| | Malzeme: list, new, item, increase, adjust, give, return, overdue, import, export | ✅ built 2026-12-13, not run |
| | İstatistikler (funnel, applications, who applies, demand) | ✅ (Swift Charts still to check) |
| | Kurum › Bilgiler | 🟡 edit and logo built 2026-12-13 (no cover photo: owner decision 2026-12-13); service-area edit built 2026-12-13; no working-hours picker yet |
| | Kurum › Konumlar | 🟡 form, geocode, transit stops, photos, accessibility built 2026-12-13; no MapKit pin picker yet |
| | Kurum › Ekip | ✅ built 2026-12-13, not run (invite, role, remove, revoke, leave) |
| | Kurum › Üyelik | 🟡 read-only (StoreKit buy/restore in phase 6) |
| | Kurum › Ayarlar | ✅ built 2026-12-13, not run (delete kurum with password or email code) |
| **Bildirimler** | Inbox (same screen as user side), mark read / all read, tab badge | ✅ built 2026-12-13, not run (badge polled every 60 s) |
| **Profil** | Same hub as user side without interests, blocked, saved, promotions | ✅ |

### 2.4 State after the page build (2026-12-13)

Every screen above now exists, with plain system styling; the visual pass comes later (owner, 2026-12-13). Built on the generated API layer (`tools/generate-api.py`, see architecture section 1). **Compiled, kit tests pass; not run on a simulator or device and not tried against the real API with a signed-in account.** Gaps still open are named in the rows (🟡). Not on the list before and added: Geçmiş (activity log, doc 22), kurum-wide join requests, stats Excel / PDF downloads.

### 2.5 Counts (before the page build)

| | Exists | Missing |
|---|---|---|
| Auth / entry | 5 | 5 (+ guest mode) |
| User side | 8 (Profil) | ~20 |
| Kurum side | 13 (5 of them read-only) | ~30 |
| **Total** | **~26** | **~55** |

## 3. Cross-cutting work found while reading

1. **Design drift.** The web moved to **Grafit + Figtree** on 2026-12-09 (`kursbul-vue-ui/DESIGN.md`); this repo's `CLAUDE.md`, `KursbulFont.swift` and the asset catalog still use cobalt + Alegreya Sans, and the font files are not bundled. Android already uses Figtree. Switch iOS before building more screens.
2. **Shared pieces** (implementation-plan §3) are partly done inside `Panel/` (`ResourceSection`, `PagedRows`, `ValueRow`): move them to `Design/` and add `LoadState` views, form fields (date, time, birth date), `ConfirmDialog`, `ReferenceStore`, `CurrentProvider` + `Permissions` (OWNER vs STAFF, still not gated), plan notices, polling helper, multipart upload, file download + share sheet.
3. **Navigation and deep links:** one router per tab so notifications, the Özet lines and later push can open a thread, an application or a course.
4. **Badges:** unread notifications (Bildirimler tab / bell), panel badge (new applications + unread threads), user Mesajlar badge. Polling until push exists.
5. **New API features since the iOS plan was written:** map clusters, dues payment reminders and paid-until/overdue status, per-student attendance, student counts, create student with several courses, course counts by type, `providerId` on application responses, application steps as quiet lines in the thread (doc 19/21). Apple sign-in handoff is Android only.
6. **API gaps for iOS:** no push device-token endpoint yet (doc 06, STATUS "Later"); the Apple membership endpoint and App Store notifications are built (doc 27) and need `APPLE_BUNDLE_ID` on the server.

## 4. Phases

Each phase ends with: kit tests and view-model tests green, tr + en strings, error codes mapped, `STATUS.md` updated, checked on the simulator.

| Phase | What | Screens | Depends on |
|---|---|---|---|
| **0. Foundation** | 0.1 Land the uncommitted work on a branch + PR, re-run `swift test` and the app tests. 0.2 New tab bars (§1), panel page list with the new pages. 0.3 Grafit + Figtree, bundle the font. 0.4 Shared pieces (§3.2), router + badges skeleton. | 0 new | — |
| **1. Finish auth** | Sign-up, verify-email gate, forgot password, legal gate + viewer, account-blocked handling, guest mode | 5 | 0 |
| **2. Ara (both sides)** | `ReferenceStore`, search list, filter sheet, map with pins and clusters, course detail, provider page, beacons; heart + Kaydettiklerim (user) | 7 | 1 |
| **3. Apply and Başvurularım** | Apply form with health consent and guardian, applications list and detail, withdraw / leave / withdraw health consent | 3 | 2 |
| **4. Talk and follow** | Bildirimler inbox (bell on user side, tab on kurum side), user Mesajlar (list, thread, new, report, block), Kurslarım, join with code, Kurs alanı, Kampanyalar | 8 | 1 (Mesajlar entry points need 2–3) |
| **5. Kurum writes** | First-time create / invite code, course editor (type rules, schedule, İndirim, `version`), Kurum Bilgiler edit with images and working hours, Konumlar with MapKit picker and transit stops, Ekip actions, Ayarlar delete, OWNER/STAFF gating | 7 | 0, `ReferenceStore` from 2 |
| **6. Club management** | Course Üyeler (join codes, pending joins), Kurs alanı staff CRUD, Öğrenciler (list, new, detail), Yoklama, Aidat (course tab, reminder, menu page, records), Malzeme (10 screens), plan notices, Excel exports via share sheet, equipment import via file picker | ~22 | 5 |
| **7. Membership** | StoreKit 2 products, buy / upgrade / restore with `appAccountToken` = provider id, `POST /providers/{id}/membership/apple` | 0 new (Üyelik becomes active) | 5; App Store Connect products (owner) |
| **8. Push** | APNs registration, permission asked on first use, deep links into the routers | 0 new | API device-token endpoint |
| **9. App Store** | Privacy answers, `PrivacyInfo.xcprivacy` check, demo accounts for both sides, screenshots, TestFlight | — | all (owner) |

**Parallel tracks after phase 1:** user side (2 → 3 → 4) and Kurum side (5 → 6) touch different folders and can run side by side; Bildirimler (phase 4) is shared, so build it once. Phase 2's `ReferenceStore` is needed by the course editor and Konumlar in phase 5.

**Suggested first release (TestFlight):** phases 0–5. A parent can find, save, apply, follow and message; a kurum can publish courses and answer applications on the phone. Club management (phase 6) can follow, since the web is the main channel for kurums (API doc 01).

## 5. Open questions for the owner

1. ~~**Guests**~~ Decided 2026-12-13: a "Kurslara göz at" link on the sign-in screen opens Ara in a sheet, without the tab bar. API doc 01 still says guests can't search; the API itself allows the public search routes.
2. **Tab badges:** is a combined badge on Kurum paneli (new applications + unread threads) wanted, or only on Bildirimler?
3. **English tab names** (§1) and the Turkish "Ara" vs "Kurs ara" difference between the two sides: intended?
4. **Club management on the phone:** all of phase 6 in the first release, or later?
5. **Push:** when will the API get the device-token endpoint, and APNs directly or FCM (doc 08 leaves both open)?
