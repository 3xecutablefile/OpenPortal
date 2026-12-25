# OpenPortal

**Fling a photo from your iPhone. It lands on your Mac through a tiny native Portal.**

OpenPortal is a clean-room, MIT-licensed, ultra-lightweight Swift app for macOS plus an iOS companion. It is inspired by the iPhone-to-Mac edge-transfer idea and a minimal Mac Dynamic Island, written from scratch with no Electron, no Chromium, and no third-party runtime.

[Download the latest release](https://github.com/3xecutablefile/OpenPortal/releases/latest)

![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Platform](https://img.shields.io/badge/macOS-14%2B-black.svg)
![iOS](https://img.shields.io/badge/iOS-17%2B-black.svg)
![Language](https://img.shields.io/badge/Swift-native-orange.svg)

## Measured footprint

Measured on macOS 26.2, Apple silicon, release build:

| Artifact | Result |
| --- | --- |
| `dist/OpenPortal.app` | **2.27 MB** (2320 KB) |
| Idle RSS after launch | **67.7 MB** (`ps -o rss=` → 69360 KB) |
| Idle CPU | **0.0%** |

The compiled app stays well under 10 MB because every Portal effect is drawn with Core Animation, `CAShapeLayer`, `CAGradientLayer`, `CAEmitterLayer`, and Core Graphics. There are no video files and no bundled photo assets.

## What it does

### Portal

Send a photo or file from iPhone to Mac over local Wi-Fi / peer-to-peer. The Mac opens a procedural Portal on the left or right screen edge, then drops a thumbnail into a floating stack you can drag into Finder, Messages, Slack, Keynote, Figma, or any other Mac app.

Four effects, selectable in Settings:

1. **Rainbow** — A wave of light
2. **Space** — Through the cosmos, with a procedurally drawn rocket
3. **Retro Portal** — Into the retro
4. **Volcano** — Feel the heat

No iPhone handy? Use **Settings → Portal → Test Portal Transfer**, or:

```bash
OpenPortalCLI demo
OpenPortalCLI send /path/to/photo.jpg
```

### Dynamic Island

A compact notch overlay, or a top-center pill on notchless displays. Styles: Liquid Glass, Dark, Light.

Event-driven modules, each independently toggleable:

- Now Playing for Apple Music and Spotify (`DistributedNotificationCenter`, no polling)
- Battery and charging (`IOPSNotificationCreateRunLoopSource`)
- Bluetooth audio connect pill
- Optional trackpad haptics
- Optional rounded bottom corners

Disabled modules allocate nothing.

## Architecture

```
OpenPortalCore          Shared SwiftPM library
  protocol              Framed binary transfer, SHA-256, 4-digit PIN pairing
  geometry              Edge layout, stack slots, notch/pill math
  stack                 FIFO cap, 256px thumbnails, disk-backed files
  settings              Codable JSON in Application Support

OpenPortal              macOS 14+ menu bar app (SwiftUI + AppKit)
OpenPortalCLI           Local demo / file trigger over a Unix socket
iOS/OpenPortalCompanion SwiftUI + PhotosUI companion
```

Transfer is chunked at 64 KB. Large files never load entirely into RAM. Thumbnails are created with `CGImageSourceCreateThumbnailAtIndex` at max 256px. The Portal overlay `NSPanel` is created when a transfer arrives and torn down when the animation ends.

Discovery uses Bonjour `_openportal._tcp`. First connect shows a 4-digit PIN on the Mac; later connects use a stored trust token. No cloud and no account.

## Download and run on Mac

1. Download `OpenPortal.dmg` or `OpenPortal.app.zip` from [Releases](https://github.com/3xecutablefile/OpenPortal/releases/latest).
2. Open the app. If Gatekeeper blocks an ad-hoc build, right-click → Open.
3. Allow local network access when macOS asks.
4. Click the menu bar icon → **Settings…**

Build from source:

```bash
git clone https://github.com/3xecutablefile/OpenPortal.git
cd OpenPortal
swift build -Xswiftc -warnings-as-errors
swift test -Xswiftc -warnings-as-errors
bash scripts/bundle-app.sh
open dist/OpenPortal.app
```

Optional disk image:

```bash
MAKE_DMG=1 bash scripts/bundle-app.sh
```

The CLI lives inside the app bundle:

```bash
dist/OpenPortal.app/Contents/MacOS/OpenPortalCLI demo
```

## iOS companion

The companion discovers nearby Macs advertising `_openportal._tcp`. Press and drag a photo to the left or right edge of the iPhone — the side your Mac sits on — to fling it through the Portal. Tap-to-send and the Files picker also work.

### Xcode

```bash
brew install xcodegen
cd iOS/OpenPortalCompanion
xcodegen generate
open OpenPortalCompanion.xcodeproj
```

Select your team, run on a physical iPhone, and allow Local Network and Photos.

A generated `OpenPortalCompanion.xcodeproj` is included so you can open the project without XcodeGen.

### Sideload an unsigned IPA

```bash
cd iOS/OpenPortalCompanion
xcodegen generate
xcodebuild -project OpenPortalCompanion.xcodeproj \
  -scheme OpenPortalCompanion \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/OpenPortalCompanion.xcarchive \
  archive CODE_SIGNING_ALLOWED=NO
mkdir -p build/Payload
cp -R build/OpenPortalCompanion.xcarchive/Products/Applications/OpenPortalCompanion.app build/Payload/
cd build && zip -r OpenPortalCompanion.ipa Payload
```

Install the IPA with [Sideloadly](https://sideloadly.io/). On the iPhone, trust the developer certificate in **Settings → General → VPN & Device Management**.

The Mac and iPhone must be on the same local network, or close enough for peer-to-peer. On first send, enter the 4-digit PIN shown on the Mac, or approve the pairing alert on the Mac.

## Settings

The Settings window uses a System Settings-style sidebar:

- **General** — launch at login, Mac name
- **Portal** — master toggle, left/right edge, 2×2 effect tiles, test button, stack cap
- **Island** — style and notch/pill alignment
- **Modules** — feature toggles and live RAM readout via `mach_task_basic_info`
- **Devices** — Bonjour status, paired iPhones, pairing PIN

## Tests and CI

```bash
swift test -Xswiftc -warnings-as-errors
```

Core coverage includes Portal geometry, stack FIFO, thumbnail downsampling, frame codec, SHA-256 streaming, pairing, settings persistence, the transfer state machine, and a localhost paired file transfer.

GitHub Actions:

- `.github/workflows/ci.yml` runs `swift test` and builds `OpenPortal.app`
- `.github/workflows/release.yml` runs on `v*` tags and `workflow_dispatch`, then publishes `OpenPortal.dmg`, `OpenPortal.app.zip`, and `SHA256SUMS.txt`

## Contributing

1. Fork and branch from `main`.
2. Keep the app native and dependency-free.
3. Add or update unit tests for protocol, geometry, stack, and settings changes.
4. Run `swift test -Xswiftc -warnings-as-errors` and `bash scripts/bundle-app.sh`.
5. Open a pull request with a short description of the change and the measured `.app` size if packaging changed.

Please keep visual effects procedural. Do not add Electron, web views, or large media assets.

## License

MIT. See [LICENSE](LICENSE).

OpenPortal is an independent clean-room project. It is not affiliated with Canopy or any other Dynamic Island or Portal app.
