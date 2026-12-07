# iOS platform notes

The screens and words come from the web spec (`kursbul-vue-ui/docs/sides/` and `docs/tabs/`). This file lists **only where iOS differs**. Add a row when a difference is decided; don't copy the web spec here.

| Area | Web | iOS | Why |
|---|---|---|---|
| Navigation | header + left panel menu | tab bar per side, `NavigationStack` per tab | HIG |
| Map | MapLibre with our OSM basemap on R2 | MapKit | decided 2026-12-06 (API doc 08) |
| Sign in with Apple | JS flow | AuthenticationServices button on the sign-in screen | required by App Review when Google is offered |
| Sign in with Google | Google Identity Services | native button on the same sign-in screen; token method open (package or `ASWebAuthenticationSession`) | owner decision 2026-12-07, see STATUS |
| Membership (Üyelik) | shows the plan, says it is bought in the apps | buy, upgrade, restore with StoreKit 2 | doc 27; never mention buying outside the App Store |
| Refresh token | `sessionStorage` | Keychain, this device only | survives app restarts, never synced |
| Language | `kursbul.lang` in localStorage | system language (tr / en), changeable in iOS Settings | iOS per-app language |
| Exports | file download | share sheet | |
| Confirmations | `ConfirmDialog` | `confirmationDialog` / alert with a destructive role | HIG |
| Pull to refresh | none | on every list | HIG |
| Push notifications | none | later, after the API adds device tokens | doc 20 |
