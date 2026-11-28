# GOGO Connect 1.1.5 — Reverse Engineering Pack

Static analysis of the **GOGO Connect** Android app (`com.dt.smart.gogo`, versionName `1.1.5`,
versionCode `20261008`, flavor `prod`) and everything needed to talk to the scooter over BLE,
to the `app.phantomgogo.com` backend, plus all extracted artwork.

> Source APK: `GOGO-Connect_1.1.5_apkcube/base.apk` (54 MB, 4 dex files, arm64 split APK separate).
> Decompiled with **jadx 1.5.1** (Java sources) and **apktool 2.11.1** (smali + decoded resources).

---

## TL;DR — the important findings

| Topic | Result |
|---|---|
| BLE service / characteristics | service `0000fff0-…`, notify `0000fff1-…`, write `0000fff2-…` (overridable by server) |
| BLE frame | `0x55 | CMD | LEN | DATA… | ~XOR` (protocol v0) or MAC-keyed + random-obfuscated frame (protocol v1+) |
| BLE security | 3-step challenge/response with a 256-byte lookup table baked into `res/raw/authentication.txt` — **the table is in this repo**, so the handshake is fully reproducible |
| Live data | `CMD 0x37` "read params group" → `CMD 0x38` reply with speed / battery / odometer / lock state (1.1.5 polls group **1** and **2** every 500 ms) |
| Control | `CMD 0x32` with 3-byte payload `item, value_hi, value_lo` (lock, headlamp, gear, cruise, ambient light, unit, speed limit, energy recovery, factory reset…) |
| REST base URL | `https://app.phantomgogo.com` |
| Auth | `POST user/login` → `{token}`; every API call uses `Authorization: Bearer <token>` |
| Registration | `POST user/send-register-email` (email + password) or `POST user/mobile/register` (phone + SMS code) |
| TLS hardening | **none** — the app installs a trust-all `SSLSocketFactory` + hostname verifier, no certificate pinning |
| Extra hosts | H5 pages `http://g5.aotos.asia` |

---

## Folder layout

```
GOGO-CONNECT/
├─ README.md                     ← you are here
├─ GOGO-CONNECT-FULL-REFERENCE.md ← everything in one file (BLE + API + assets + colours)
├─ docs/
│  ├─ 01-BLE-PROTOCOL.md          BLE GATT map, framing, auth, every command, telemetry decode
│  ├─ 02-ACCOUNT-API.md           login / register / SMS / captcha / data endpoints + curl examples
│  ├─ 03-ASSETS-AND-THEME.md      extracted images, fonts, sounds, media + full colour palette
│  └─ 04-REVERSING-NOTES.md       tooling, app structure, class map, how to reproduce the extraction
├─ assets/
│  ├─ scooter/                    scooter & vehicle renderings (PNG, xxxhdpi)
│  ├─ branding/                   app logo, login logo, launch screen, backgrounds
│  ├─ ui-icons/                   dashboard / bluetooth / settings icons
│  ├─ level-badges/               ride-level badges lv1…lv6 (+ grey variants) and medals
│  ├─ fonts/BEBAS.TTF             display font used by the app
│  └─ media/                      login background video, UI sounds, official PDF manuals
├─ extracted/
│  ├─ raw/authentication.txt      the 256-byte BLE challenge/response table (hex)
│  ├─ res-values/                 colors.xml, strings.xml, public.xml (decoded from resources.arsc)
│  ├─ manifest/AndroidManifest.xml decoded manifest (permissions, activities)
│  └─ ASSET-INVENTORY.csv         every image resource in the APK (798 rows: path, name, bytes, density)
├─ design/
│  ├─ tokens.json                 single source of truth for colours, radii, spacing, type, sizes
│  └─ gen-tokens.ps1              generates Tokens.swift + web/tokens.css from it
├─ ios/                           SwiftUI app (see ios/README.md)
│  ├─ project.yml                 XcodeGen spec
│  ├─ GogoKit/                    protocol core + unit tests (framing, auth, telemetry, controls)
│  └─ GogoConnect/                app: App/, DesignSystem/, Features/, Services/, Resources/
├─ web/                           localhost preview that mirrors the SwiftUI (see web/README.md)
│  ├─ index.html, styles.css, app.js, tokens.css
│  └─ serve.ps1                   http://localhost:5173
└─ tools/
   ├─ gogo_ble.py                 reference BLE client (framing, auth, decrypt, control, telemetry)
   ├─ gogo_api.py                 reference REST client (login, register, list scooters, trip data)
   └─ README.md                   how to run the two scripts
```

`_work/` holds the raw decompilation output (jadx Java sources, apktool smali, the portable JDK,
and a portable Python used for validation). It is not needed to read the docs or to run the scripts
in `tools/` — delete it whenever you like.

---

## Quick start

### iOS app + live preview

```powershell
# preview the exact UI in a browser (localhost:5173)
powershell -ExecutionPolicy Bypass -File web\serve.ps1

# build the app (on a Mac, Xcode 26+)
brew install xcodegen
cd ios; xcodegen generate; open GogoConnect.xcodeproj
```

The preview and the app share `design/tokens.json`, so the dashboard you see in the browser is the
dashboard SwiftUI renders. See `ios/README.md` and `web/README.md`.

### Protocol tools

```bash
# 1) install deps
pip install bleak requests

# 2) read your scooter (MAC on the frame sticker / in the app)
python tools/gogo_ble.py --mac AA:BB:CC:DD:EE:FF dump

# 3) unlock it
python tools/gogo_ble.py --mac AA:BB:CC:DD:EE:FF control 6 0

# 4) backend: sign in and dump the account
python tools/gogo_api.py login --email you@example.com --password 'secret' --save token.json
python tools/gogo_api.py bikes  --token token.json
python tools/gogo_api.py realtime --token token.json --bike <id>
```

See `tools/README.md` for all sub-commands.

---

## Legal / safety note

This pack was produced by static analysis of an APK for **interoperability and repair** purposes
(talking to a scooter you own, integrating it with your own dashboards). Nothing here bypasses a
paid service: the backend calls need a normal account, and the BLE handshake is the same one the
official app performs. Keep in mind:

* `CMD 0x32` item `12` performs a **factory reset**, item `10`/`13` rewrite controller settings,
  and item `3` rewrites the speed limits. Wrong values can leave the scooter in a state only the
  vendor can recover. Test with read-only commands first.
* Never run these tools while riding. The scooter must be stationary.
* Do not distribute an app built on the extracted `com.dt.smart.gogo` code; that code is the
  vendor's copyright. Only the protocol knowledge and the assets you own are yours to use.
