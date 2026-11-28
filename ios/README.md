# ios/ — GOGO Connect (SwiftUI, lock-first redesign)

Native SwiftUI app targeting iOS 18+ (built with the **iOS 26 SDK** so the Liquid Glass API is
available; the UI falls back to a material approximation below iOS 26).

```
ios/
├─ project.yml                    XcodeGen spec (no .pbxproj in the repo)
├─ GogoKit/                       protocol core, no CoreBluetooth, unit-tested
│  ├─ Package.swift
│  ├─ Sources/GogoKit/
│  │  ├─ Core.swift               Gear, units, regen, snapshot, errors
│  │  ├─ FrameCodec.swift         v0 + v1 framing, stream decoder
│  │  ├─ AuthChallenge.swift      the 256-byte challenge table + payload builder
│  │  ├─ Telemetry.swift          command bytes, event decoder, group parsing
│  │  └─ ControlCommand.swift     CMD 0x32 builders (speed limit guarded)
│  └─ Tests/GogoKitTests/         golden vectors from tools/gogo_ble.py
└─ GogoConnect/
   ├─ App/                        entry point, RootView, Liquid Glass tab bar
   ├─ DesignSystem/               generated tokens, glass surfaces, components
   ├─ Features/{Home,Settings,Profile,Auth}
   ├─ Services/                   ScooterLink (demo), ScooterStore, AuthService
   └─ Resources/                  Info.plist, asset catalog, scooter-hero.png
```

## Build

```bash
# once
brew install xcodegen

cd ios
xcodegen generate          # writes GogoConnect.xcodeproj from project.yml
open GogoConnect.xcodeproj
# select your team in Signing & Capabilities, pick an iPhone, Cmd+R
```

Protocol tests (no device needed):

```bash
cd ios/GogoKit
swift test                 # macOS 13+, Swift 5.9+
```

CI (GitHub Actions macOS runner) — add secrets `BUILD_CERTIFICATE_BASE64`,
`P12_PASSWORD`, `PROVISION_PROFILE_BASE64`, then:

```yaml
- uses: actions/checkout@v4
- run: brew install xcodegen && cd ios && xcodegen generate
- run: |
    cd ios/GogoKit && swift test
    cd .. && xcodebuild -project GogoConnect.xcodeproj -scheme GogoConnect \
           -destination 'generic/platform=iOS' -archivePath build/GOGO.xcarchive archive
```

## What is wired to what

| Layer | State |
|---|---|
| `GogoKit` framing, auth table, telemetry, control payloads | **real**, mirrored byte-for-byte from the Android app and cross-checked against `tools/gogo_ble.py` |
| Dashboard / settings / profile UI, liquid glass, tab bar | **real** |
| `ScooterStore` (state, optimistic updates, rollback, unit conversion) | **real** |
| Commands: lock, gear, headlight, zero start, units, regenerative mode | **real payloads**, currently delivered through `DemoScooterLink` |
| Speed limiting | UI present but disabled + notice; `ControlCommand.build` throws `notImplemented` |
| CoreBluetooth transport (`CBCentralManager`, FFF0/FFF1/FFF2, handshake state machine) | **next milestone** |
| GOGO account network layer (`POST user/login` …) | **next milestone**; `LocalPreviewAuthService` keeps the flow demoable |

## Design source of truth

`../design/tokens.json` → `../design/gen-tokens.ps1` regenerates:

* `GogoConnect/DesignSystem/Generated/Tokens.swift`
* `../web/tokens.css`

Never edit those two files by hand; change the JSON and re-run the generator.

## Icons

Icons are Google's **Material Icons** (classic set), bundled rather than drawn by hand:

* `Resources/MaterialIcons-Regular.ttf` (356 KB) is registered through `UIAppFonts` in `Info.plist`.
* `DesignSystem/MaterialIcon.swift` renders a glyph by ligature:
  `MaterialIcon(name: "lock", size: 68, color: .white)`.
* If the font is ever missing, it falls back to the nearest SF Symbol automatically, so nothing
  renders as a tofu box.
* Current mapping: `notifications`, `bluetooth`, `lock` / `lock_open`, `schedule`, `speed`,
  `lightbulb` / `lightbulb_outline`, `settings`, `home`, `person`, `label`, `image`,
  `photo_camera`, `bolt`, `autorenew`, `straighten`, `chevron_right`, `check_circle`,
  `email`, `visibility` / `visibility_off`.

The lock card shows **only** the lock glyph (no text), and the gear tile is **letter only**
(L / M / H) — by design, not a missing icon.

## Transport layer

| Piece | File | Role |
|---|---|---|
| `ScooterSession` | `GogoKit/Sources/GogoKit/Session.swift` | protocol-only driver: version check → auth → time sync → firmware, request/response correlation with timeouts, 500 ms group 1/2 polling. Transport is injected as a `([UInt8]) async throws -> Void` writer, so it is testable without Bluetooth. |
| `BluetoothScooterLink` | `Services/BluetoothScooterLink.swift` | CoreBluetooth adapter: scan, connect, discover FFF0/FFF1/FFF2, enable notifications, chunk writes to `maximumWriteValueLength(for: .withoutResponse)`, feed `ScooterSession`. |
| `DemoScooterLink` | `Services/ScooterLink.swift` | in-memory scooter used by previews/simulator; emits the same `ScooterEvent`s. |
| `PairScooterView` | `Features/Settings/PairScooterView.swift` | scan list (name, iOS identifier, RSSI) + "use demo scooter". |

**iOS vs. the MAC problem:** iOS never exposes a peripheral's Bluetooth address, but the v1 frame
header is `~XOR(MAC)` and the checksum is session-keyed. So:

* scooters that answer the version check with `0` (v0 framing) work from a plain scan;
* v1 scooters need the MAC from the GOGO account (`CarDevice.bluetooth`). `ScooterSession` throws
  `ScooterError.missingMAC` with a readable message instead of sending garbage frames, and
  `ScooterStore.setPairedMAC(_:)` stores it once the account layer is in.

Pairing is persisted by `CBPeripheral.identifier` (`gogo.pairedPeripheral`), transport choice by
`gogo.linkMode`, so the app reconnects to the same scooter on launch without scanning.

## Notes

* `Resources/scooter-hero.png` is the vendor's render, extracted from the APK. Fine for a private
  build; replace it with your own artwork before shipping to the App Store.
* `Info.plist` already contains `NSBluetoothAlwaysUsageDescription`, the photo-library string and
  the font registration list.
* The lock control is the visual anchor: a **circle** (134 pt) that floats just right of the
  scooter's stem, blue + glow when locked, grey when unlocked, haptic on change, and a slow pulse
  while locked. Position is `0.62 × width, 0.50 × height` of the hero, matching the preview's
  `left: 62%; top: 50%`.
