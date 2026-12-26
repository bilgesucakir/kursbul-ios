# Kursbul iOS

The iPhone app of [Kursbul](https://kursbul.app): find courses (sports, arts, music, crafts, education), apply, and follow them; kurum accounts (managers and staff) run their kurum from the same app.

Native Swift and SwiftUI, Apple frameworks only.

**State:** builds and tests pass on a Mac; sign-in screen done (step iOS 2 in progress). See [docs/STATUS.md](docs/STATUS.md).

| Doc | What |
|---|---|
| [CLAUDE.md](CLAUDE.md) | rules for working on this repo |
| [docs/architecture.md](docs/architecture.md) | folders, layers, networking, sign-in, platform pieces |
| [docs/platform-notes.md](docs/platform-notes.md) | where iOS differs from the web spec |
| [docs/STATUS.md](docs/STATUS.md) | steps and log |
| [docs/handover.md](docs/handover.md) | owner decisions and where to look, before continuing with iOS |

Related repos: `kursbul-api` (the API and its docs) and `kursbul-vue-ui` (web app, screen spec in `docs/sides` and `docs/tabs`, `DESIGN.md`).

## Build (on a Mac)

Needs Xcode (iOS 17 SDK or newer) and XcodeGen.

```
brew install xcodegen
xcodegen generate
open Kursbul.xcodeproj
```

The shared logic in `KursbulKit/` also builds with the Swift toolchain on Windows or Linux: `cd KursbulKit && swift test`.

The API calls in `KursbulKit/Sources/KursbulKit/Generated/` are made from the API's Java sources. After an API change, with `kursbul-api` checked out next to this repo, run `python3 tools/generate-api.py` and then `swift test`. Don't edit the generated files by hand.

Integration tests hit a real local API and are skipped by default. Start the API (`SPRING_PROFILES_ACTIVE=local`), then:

```
cd KursbulKit && KURSBUL_INTEGRATION_API=http://localhost:8080 swift test --filter IntegrationTests
```

They register throw-away accounts with made-up data. Never point them at a shared or production API. If the repo sits in an iCloud folder (Desktop), add `--scratch-path /tmp/kk-build` (and `-derivedDataPath /tmp/...` for `xcodebuild`), otherwise code signing fails on Finder metadata.

**Simulator builds must be signed** (ad hoc is enough, no team needed), otherwise the app has no `application-identifier` entitlement and the Keychain refuses to save the refresh token (`-34018`): the sign-in call succeeds but the app shows "Giriş yapılamadı". Do not build with `CODE_SIGNING_ALLOWED=NO`:

```bash
xcodebuild -project Kursbul.xcodeproj -scheme Kursbul -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/kursbul-dd build CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
```

iCloud may leave copies named `… 2.swift` next to the files after a branch switch; XcodeGen would compile them twice. Remove them before `xcodegen generate`.
