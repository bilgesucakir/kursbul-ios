# Handover: continuing with iOS on the Mac

Written 2026-12-26, when the Android app was finished and only its phone tests and Play release were left. These are the owner's decisions that were not written down in this repo. What exists and what is missing here is in [STATUS.md](STATUS.md) and [roadmap.md](roadmap.md).

## 1. Order of work

1. iOS app, step by step, like Android
2. iOS push notifications
3. Buying the membership on iOS (StoreKit 2)
4. Final checks on all three platforms

Finish one step before the next. When a step is done, say which one comes next.

**Android is still open:** tests on a real phone, then `versionCode` 2 on Play, then the closed test. The list is in kursbul-android `docs/STATUS.md` and `docs/setup.md` section 5.

## 2. Where to look

| For | Read |
|---|---|
| **What to build next on iOS**, item by item (2026-12-28) | [comparison-todo.md](comparison-todo.md) |
| Every page on a phone, and the decisions behind it | kursbul-android `docs/STATUS.md` |
| Colours, buttons, labels, message fields on a phone | kursbul-android `docs/design-3.0.md` |
| Differences found between web and Android (don't repeat them on iOS) | kursbul-android `docs/comparison-investigation.md` (user) and `docs/comparison-investigation-kurum.md` (kurum) |
| The web's design rules and values | kursbul-vue-ui `DESIGN.md` and `src/styles/tokens.css` |
| First Design 3.0 guide, logo direction, loading indicator | kursbul-vue-ui `design-proposals/DESIGN-3.0.md` |
| Push texts in Turkish and English | kursbul-api `docs/35-api-push.md` |
| Membership and the stores | kursbul-api `docs/27-api-membership.md` |

## 3. Decisions about the app

**Tabs**
- User, 5 tabs: Ara, Kurslarım, Başvurularım, Mesajlar, Profil. Bildirimler opens from a bell at the top.
- Kurum, 4 tabs: Kurs ara, Kurum paneli, Bildirimler, Profil. All other kurum pages are inside Kurum paneli.

**Design**
- **The web is the guide** for colours, buttons and sections. If the web misses something, fix the web too.
- User pages and sign-in: full Design 3.0. Kurum paneli: the same colours but quiet, with few big buttons.
- Nothing that looks AI-made: no gradients, no decoration without a reason.
- A dot only when it says something the words don't. Never a tint and a dot together, and no type-colour dot before a name.
- Download and Excel buttons are green. In a conversation a kurum has a bare blue send icon, a user a green circle.
- Üyelik: Profesyonel is a full blue card with a yellow badge, Başlangıç a plain card.
- Users have initials, no profile photos: a face photo is personal data, and many users are parents. Only kurums have pictures. In this app a kurum uploads only its logo (owner 2026-12-27); course and venue photos are only shown.

**Texts**
- Turkish sentences use the polite "siz". Buttons are short commands ("Kaydet", "Giriş yap").
- "ekle / kayıtlı", not "yaz / yazılı". Cinsiyet is "Kadın / Erkek".
- Every text exists in Turkish and English.

**Plans**
- What the kurum's plan does not include is hidden, not shown locked. Only Üyelik says what Profesyonel adds.
- Buying happens in the apps; the web only shows the plan.

**Aidat**
- Kursbul records payments, it does not take them. Paid means the kurum marked it as paid.
- Monthly aidat has payment days (for example 1 to 5). Reminders go out on the first day, and on the last day if nothing is recorded. The app must show them and receive them as push.

**Excel**
- The files come from the server with the day of the download in the name. Keep the server's file name.

## 4. How we work

- "Push" means the whole way: commit, PR, wait for the checks, merge, delete the branch. Only when the owner says so.
- Update `docs/STATUS.md` with every change, and say in the commit message what was done.
- No `/me` addresses in the API: always the id, checked on the server.
- No secrets in the repo. The owner types their own passwords; nobody signs in for them.
- The demo kurum's data is on the live server. Look, but don't save, send or delete there without asking.
- Check new libraries for known vulnerabilities and ask before adding one.
- The owner reviews on the screen and sends screenshots, so run the app and look at each page, in light and dark, before calling it done.

## 5. Not built on any platform

- Loading indicator made of course shapes (web `design-proposals/DESIGN-3.0.md`)
- Final logo: the plain two-colour wordmark is used for now
- Reminder before a deneme dersi, and a notice when a membership payment fails
