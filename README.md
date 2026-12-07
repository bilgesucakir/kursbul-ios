# Kursbul iOS

The iPhone app of [Kursbul](https://kursbul.app): find courses (sports, arts, music, crafts, education), apply, and follow them; kurum accounts (managers and staff) run their kurum from the same app.

Native Swift and SwiftUI, Apple frameworks only.

**State:** skeleton written (step iOS 0), not compiled yet. See [docs/STATUS.md](docs/STATUS.md).

| Doc | What |
|---|---|
| [CLAUDE.md](CLAUDE.md) | rules for working on this repo |
| [docs/architecture.md](docs/architecture.md) | folders, layers, networking, sign-in, platform pieces |
| [docs/platform-notes.md](docs/platform-notes.md) | where iOS differs from the web spec |
| [docs/STATUS.md](docs/STATUS.md) | steps and log |

Related repos: `kursbul-api` (the API and its docs) and `kursbul-vue-ui` (web app, screen spec in `docs/sides` and `docs/tabs`, `DESIGN.md`).

## Build (on a Mac)

Needs Xcode (iOS 17 SDK or newer) and XcodeGen.

```
brew install xcodegen
xcodegen generate
open Kursbul.xcodeproj
```

The shared logic in `KursbulKit/` also builds with the Swift toolchain on Windows or Linux: `cd KursbulKit && swift test`.
