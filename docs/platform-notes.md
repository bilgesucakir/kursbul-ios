# iOS platform notes

The screens and words come from the web spec (`kursbul-vue-ui/docs/sides/` and `docs/tabs/`). This file lists **only where iOS differs**. Add a row when a difference is decided; don't copy the web spec here.

| Area | Web | iOS | Why |
|---|---|---|---|
| Navigation | header + left panel menu | tab bar per side, `NavigationStack` per tab | HIG |
| Look | Design 3.0 | **hybrid**: Design 3.0 colours, type and content layout; native iOS controls (tab bar, navigation bar, buttons, sheets, dialogs, pickers) tinted with our colours ([roadmap.md](roadmap.md) section 1) | owner 2026-12-27 |
| Map | MapLibre with our OSM basemap on R2 | MapKit | decided 2026-12-06 (API doc 08) |
| Sign in with Apple | JS flow | AuthenticationServices button on the sign-in screen | required by App Review when Google is offered |
| Sign in with Google | Google Identity Services | native button on the same sign-in screen; token method open (package or `ASWebAuthenticationSession`) | owner decision 2026-12-07, see STATUS |
| Membership (Üyelik) | shows the plan, says it is bought in the apps | buy, upgrade, restore with StoreKit 2 | doc 27; never mention buying outside the App Store |
| Refresh token | `sessionStorage` | Keychain, this device only | survives app restarts, never synced |
| Language | `kursbul.lang` in localStorage | Dil in Profilim › Görünüm: Cihaz, Türkçe, English; every text, date and number changes at once (`AppLanguage.swift`). Kept in the app's `AppleLanguages`, so iOS Settings show the same choice; the system's own texts follow at the next start. The email language (`account.language`, doc 13/17) is a picker in Profil and is sent only when changed | owner 2026-12-27 (was: iOS Settings) |
| Theme | Görünüm in the header menu | Görünüm in Profilim: Cihaz, Koyu, Açık, kept in `UserDefaults` | |
| Başvur | page with steps | a sheet with the same steps; Geri at the left, Kapat at the right; swiping down does not close it once something may be typed | nothing typed is lost |
| Venue map | MapLibre | a small map; a tap opens it large, where it can be moved. "Yol tarifi" opens Apple Maps; the pin does nothing, as on the website and Android since 2026-12-29 | HIG |
| Konum › Durak öner | stops from the map tiles | the same tiles (OpenFreeMap, OpenStreetMap data), read only when the button is pressed; nothing about the person is sent, only the tile of the kurum's address (`Maps/NearbyStops.swift`) | owner 2026-12-28 |
| Sharing a course or kurum | "Bağlantıyı kopyala" | the share sheet of the phone | HIG |
| Destek | a page | opens that page in the browser | one text to keep |
| Payment details | a panel with a cross | a page with the back button | HIG |
| New e-mail address, sending the code again | button | only for accounts with a password: the API asks for it again | doc 13 |
| Exports | file download | share sheet; the file is written to the temporary folder only while the sheet is open, the KVKK confirmation first (doc 24) | no files kept on the phone |
| Confirmations | `ConfirmDialog` | `confirmationDialog` / alert with a destructive role | HIG |
| Pull to refresh | none | on every list | HIG |
| Legal texts | footer of every page | Aydınlatma Metni and Kullanım Koşulları in Profilim, both sides; they open in the browser (addresses from `GET /legal/versions`) | the App Store asks for the privacy notice inside the app |
| Push notifications | none | Firebase Messaging, without statistics. The phone is registered after sign-in and removed at sign-out; nothing is shown while the app is open; a tap opens the page in a sheet and marks the notification read. The weekly digest opens Bildirimler | API doc 35 |
| Bildirimler | header bell | Kurum side: a tab with a badge; user side: a bell at the top right of every tab; badge polled every 60 s | tab bars, owner 2026-12-13 |
| Photo upload | file input | **only the logo of a kurum**; course and location photos are shown but not added or removed here (owner 2026-12-27). PhotosPicker; every picture is sent as JPEG (HEIC converted) | doc 25 accepts JPEG and PNG |
| Equipment import | file input | Files picker (xlsx, csv) | doc 34 |
| Reporting a message | report link on the message | long-press menu (and a VoiceOver action) on the other side's messages | HIG |
| Signed out | Ara, course and kurum pages public | the sign-in screen with a "Kurslara göz at" link that opens Ara in a sheet with Kapat; **no tab bar** for guests (Android shows its tabs with sign-in prompts); save, apply and message close the sheet back to sign-in | owner 2026-12-13, like the owner's Wingmark app |
| Social sign-in buttons | Google's own button, then Apple, white with a grey border | the same order and look: a white Google button with the "G" logo (Google light theme), then the system Apple button (`.white` / `.whiteOutline`), same height and corners | web look, owner 2026-12-13 |
| Wordmark | `.brand`: "kurs" ink, "bul" primary, heavy, tight | `Design/Wordmark.swift`, same | |
| Course card price | "₺600,00 · Ders başına" | whole amounts without kuruş; with a slash: "₺600/ders", "₺1.800/ay", "₺9.000/dönem", "₺15.000/yıl" (EN /lesson, /month, /term, /year); one-time stays "₺500 · tek sefer" | owner 2026-12-13 |
| Guest actions | Save, apply and message send a signed-out person to sign-in | a popup: "Bu kursu kaydetmek için giriş yapmanız gerekiyor." (and the apply and message forms) with Giriş yap and Vazgeç; Giriş yap closes the sheet back to sign-in; course and kurum pages stay open to guests; Şikayet et is hidden | owner 2026-12-13 |
| Kurum cover photo | upload on Bilgiler | not built | owner decision 2026-12-13: not shown anywhere, so not collected |
| Course › Takvim | a month | one week in rows; of the dues period only the first and last day | small screen, as on Android |
| İstatistikler | a filter panel | period and course menus at the top left; charts with Swift Charts | the same place as the other filters |
| Course › Aidat, paid by term | Başlangıç ayı and Bitiş ayı as two selects above a table with a column per term | the same two months as native menus; below them one term at a time | small screen |
| Course › Aidat, entering payments | a table with fields in each row | tick students, then a sheet with a card per student (Tutar, Ödeme tarihi, Not) and one Kaydet | small screen |
| Konum › pin | the pin is dragged on the map | the pin stands in the middle, the map moves under it | easier with one finger |
