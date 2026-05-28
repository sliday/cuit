# cuit

> Close Unused Idle Tasks. A tiny native macOS menu-bar app that quietly quits inactive apps so your Mac stays calm.

![cuit icon](Resources/icon-out/icon_256.png)

cuit watches your running apps. Apps that go untouched for too long get quit (or hidden). Apps you want gone on a schedule get a countdown. Apps you never want touched go on the whitelist. It lives in the menu bar, takes a few MB of RAM, and stays out of your way.

Free for personal use. MIT licensed.

## Features

- **Idle Management** — auto-quit (or hide) any app idle for N minutes
- **Countdown** — start a timer per app, walk away, it quits when the timer hits zero
- **Whitelist** — exempt apps you never want touched (Finder is whitelisted by default)
- **Close-to-Quit** — quit apps when their last window closes (optional)
- **Daily Reset** — schedule a clean-start each day
- **Update Check** — pings GitHub Releases on launch; never installs anything silently
- **Native & Tiny** — pure SwiftUI + AppKit, no Electron, no dependencies

## Install

### From source

```sh
git clone https://github.com/sliday/cuit
cd cuit
./scripts/build_app.sh
open dist/cuit.app
```

Requires macOS 13+ and a Swift 5.9+ toolchain (Command Line Tools is enough).

### From release

Download the latest build from [Releases](https://github.com/sliday/cuit/releases/latest).

```sh
curl -L -o cuit.zip https://github.com/sliday/cuit/releases/latest/download/cuit.zip
unzip cuit.zip
xattr -dr com.apple.quarantine cuit.app   # strip Gatekeeper quarantine (ad-hoc signed)
mv cuit.app /Applications/
open /Applications/cuit.app
```

The build is ad-hoc signed (no Developer ID yet), so macOS shows a Gatekeeper warning on first launch. Either:
- Right-click the app → **Open** → **Open** in the dialog, or
- Run `xattr -dr com.apple.quarantine /Applications/cuit.app` once.

Signed + notarized builds are planned for v0.2.

## How it works

cuit listens to `NSWorkspace.didActivateApplicationNotification` to track per-app focus time. An app that hasn't been frontmost for `idleMinutes` becomes a quit candidate. The foreground app and anything on your whitelist are never touched. A pure-function `QuitterEngine` decides what to do; an `AppQuitter` carries it out by calling `NSRunningApplication.terminate()`.

```
NSWorkspace ──► IdleDetector ──┐
                                ├──► QuitterEngine ──► AppQuitter
Settings ──────────────────────┘
```

The decision logic is pure and unit-tested. UI is a thin layer on top.

## Develop

```sh
swift run cuit-test     # 24 unit tests, no Xcode required
swift build             # debug build
./scripts/build_app.sh  # release .app bundle in dist/
```

Project layout:

```
Sources/
  CuitCore/   pure logic (no AppKit) — testable
  Cuit/       SwiftUI menu-bar app
Tests/
  CuitTests/  runnable executable test suite
Resources/    Info.plist + master icon set
landing/      marketing site (private mirror at sliday/cuit-app)
scripts/      build + icon generation
```

## Privacy

cuit doesn't phone home. The only outbound request is the optional GitHub Releases check (`api.github.com/repos/sliday/cuit/releases/latest`), which sends nothing about you. No telemetry, no analytics, no accounts.

## License

MIT. See [LICENSE](LICENSE). Free for personal use; commercial use is also welcome under the same MIT terms.
