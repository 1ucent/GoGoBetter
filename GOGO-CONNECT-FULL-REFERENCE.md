# GOGO Connect 1.1.5 — full reference (BLE + accounts + assets)

Single-file summary of everything recovered from `GOGO-Connect_1.1.5_apkcube/base.apk`
(`com.dt.smart.gogo` 1.1.5 / 20261008). Deep dives: `docs/01-BLE-PROTOCOL.md`,
`docs/02-ACCOUNT-API.md`, `docs/03-ASSETS-AND-THEME.md`, `docs/04-REVERSING-NOTES.md`.
Runnable clients: `tools/gogo_ble.py`, `tools/gogo_api.py`.

---

# PART 1 — BLE

## 1.1 GATT

| Direction | Service | Characteristic |
|---|---|---|
| write to scooter | `0000fff0-0000-1000-8000-00805f9b34fb` | `0000fff2-0000-1000-8000-00805f9b34fb` |
| notifications | `0000fff0-…` | `0000fff1-0000-1000-8000-00805f9b34fb` |
| CCCD | – | `00002902-…` |

The backend can override these per scooter (`CarDevice.uuidJson` → `BleUUID{serverFTxUUID,
serverTxUUID, serverFRxUUID, serverRxUUID}`); empty fields fall back to the values above.
Writes are **write-without-response**, split at 20 bytes (MTU not negotiated by the app).

## 1.2 Framing

**Protocol v0** (used until `0x0C` is answered):

```
55 | CMD | LEN | DATA… | ~XOR(previous bytes)
```

**Protocol v1+** (after a version reply > 0):

```
HEAD_MAC | (CMD-R)&FF | (LEN+1)&FF | DATA… | R | ~(K2 ^ ((XOR(all)^K0)^K1))
HEAD_MAC = ~(XOR of the 6 MAC bytes) & 0xFF
R        = random 0..254, re-drawn per frame
K0..K2   = 0A 0B 0C by default, replaced by the 3 bytes returned in the auth reply
cmd      = (frame[1] + frame[LEN+3]) & 0xFF      (re-add R)
```

Example MAC `A4:C1:38:12:34:56` → HEAD_MAC `0xD2`.

## 1.3 Handshake (state machine ticked every 200 ms)

```
Init → Connect → Version(0x0C) → Auth(0x02, sort 1..3) → Timing(0x06)
     → Firmware(0x04) → Communicating(0x37 group 1 / group 2 every 500 ms)
```

* Version timeout → stay on v0 framing.
* Auth: 3 random indices into `res/raw/authentication.txt` (256-byte table, copied to
  `extracted/raw/authentication.txt`).
  * v0 request payload: `[i0,T[i0], i1,T[i1], i2,T[i2]]`
  * v1 request payload: `[sort, i0,T[i0], i1,T[i1], i2,T[i2]]`
  * reply `0x03`: `DATA[0]` 1 = ok, `DATA[1]` sort echo, `DATA[2..4]` new `K0..K2`.
  * LEN == 1 reply (v0) means "final ok"; `sort >= 3` means encrypted handshake done.
* Timing payload: `[tzHours, year-2000, month, day, hour, minute, second]`.

## 1.4 Commands

| CMD | Meaning | Payload / reply |
|---|---|---|
| `0x02`/`0x03` | authenticate | see 1.3 |
| `0x04`/`0x05` | firmware versions | reply: mode code (3 ASCII), `Vx.y.z`, u16 code, controller soft/hw, control-mode |
| `0x06`/`0x07` | time sync | 7 bytes; reply `[0=ok]` |
| `0x08`/`0x09` | fault report → ack | one hex code byte |
| `0x0A`/`0x0B` | charging report → ack | `[1/0]` |
| `0x0C`/`0x0D` | protocol version | `[hi, lo]` |
| `0x32`/`0x33` | write setting | `[item, valHi, valLo]`; reply echoes item |
| `0x34`/`0x35` | self check | reply bitmask |
| `0x37`/`0x38` | read telemetry | `[group]`; reply `[group, data…]` |
| `0x62`→`0x63`→`0x64`→`0x65` | ride history sync | date u32 BE + 7-byte records |
| `0x70`/`0x71` | proximity-unlock radius | `[0, distance]` |
| `0x72`/`0x73` | BLE pairing PIN | pin bytes |
| `0x20/0x22/0x24/0x26` | firmware upgrade | meter=0, controller=1, battery=2 |

## 1.5 Telemetry decode (`0x38`)

Group 1 (`DATA[0]=1`), offset from `DATA`:

```
1..4   total distance u32 BE          5..8   total ride time u32 BE
9..12  trip mileage u32               13..16 trip time u32
17..18 trip avg speed u16             19..20 avg speed u16
21     battery %  (u8)                22..23 remaining range u16
24..25 real power u16                 26..27 rated power u16
28..29 voltage u16 (0.1 V)            30..31 current u16 (0.1 A)
32..33 realtime speed u16  (>0 = riding)
```

Group 2 (`DATA[0]=2`): `1 headlamp, 2 auto power-off, 3 unit (0=km,1=mile), 4 gear,
5 lock (1=locked), 6 background light, 7 boot mode, 8 cruise, 9 energy recovery,
10 mood light, 11 auto-lock-on-off (optional)`.

Group 3: `1/2/3 = speed limits for gear 1/2/3` (defaults 3/9/14).
Group 4: battery detail — `1..2 remain capacity, 3 discharge rate, 4..5 produced year,
6..7 month/day, 8..9 discharge capacity, 10..13 discharge energy u32, 14..15 cycle index,
16..19 extreme charge time, 20..23 extreme storage time, 24..25 over-discharge count,
26 temperature (value − 50 = °C)`.

## 1.6 Control items (`0x32`)

```
1  head lamp            2  auto-lock after power off   3  speed limit [3,1,speed]
4  unit (0=km,1=mile)   5  gear 1/2/3                  6  lock (1=lock, 0=unlock)
7  instruction/manual   8  zero-start mode             9  cruise control
10 energy recovery      11 ambient/mood light          12 FACTORY RESET (danger)
13 auto power-off time  15 joystick demo [15,dir,strength]
```

## 1.7 Worked v0 exchange

```
55 0C 00 A6            0x0C version request
55 0D 02 00 00 A5      version 0x0000
55 02 06 i0 T[i0] …    auth (checksum depends on picks)
55 03 01 01 A9         auth ok
55 06 07 00 1A 0B 1B 0E 1E 00 B1   time sync 2026-11-27 14:30:00
55 07 01 00 AC         ok
55 04 00 AE            firmware request
55 37 01 01 9D         params group 1
```

These bytes were generated by `tools/gogo_ble.py` and round-trip verified (v0 and v1).

---

# PART 2 — Accounts / backend

## 2.1 Client configuration

```
REST base   https://app.phantomgogo.com      (BuildConfig.BASE_URL)
H5 host     http://g5.aotos.asia             (BuildConfig.H5_HOST)
Header      Authorization: Bearer <token>    (HeadInterceptor, MMKV key KEY_TOKEN)
Envelope    {"code":200,"message":"…","data":…}   — anything but 200 → ApiException
Crypto      none: LoginRequest/RegisterRequest/SendSMSRequest.encrypt() are no-ops,
            TLS uses a trust-all SSLSocketFactory, no certificate pinning
```

## 2.2 Login / register / recovery

| Flow | Request |
|---|---|
| email + password | `POST user/login` `{"email","password","type":1,"version":0}` → `{"token"}` |
| phone + SMS | `POST user/sms/send` `{"phone","code":<captcha>,"uuid","type":"2","version":0}` then `POST user/login` `{"phone","code","type":1,"version":0}` |
| captcha | `GET captchaImage` → `{"img": "<base64 JPEG>", "uuid": "…"}` |
| create account (email) | `POST user/send-register-email` `{"email","password","code":null,"version":0}` |
| create account (phone) | `POST user/mobile/register` `{"phone","password","code","version":0}` |
| verify phone | `POST user/verify/mobile` `{"phone","code","version":0}` |
| forgot password | `GET user/send-forget-password-email/{email}` |
| reset by SMS | `PUT user/password/mobile` `{"phone","code","password","version":0}` |
| change password | `PUT user/password/old` `{"oldPassword","password","version":0}` |
| logout / delete account | `POST user/logout` `{"email","name","phone"}` |

## 2.3 Data endpoints

```
GET  user?version=1                       account profile
PUT  user                                 profile update
GET  bike/user/list                       bound scooters (CarDevice[], contains BLE MAC)
POST bike/bluetooth/bind                  bind a scooter {modelCode,btTypeId,bt,img,carName}
DELETE bike/bind/{id}                     unbind
GET  bike/real/time/{bikeId}              cloud copy of ride totals
POST bike/real/time                       upload ride totals
GET  bike/track/not?date=&p=&l=           trip history (paged)
POST bike/track/not                       upload trips from BLE (List<List<HistoryRecord>>)
GET  bike/track/not/detail?date=          per-trip details
GET  bike/track/not/recent?timeMillis=    recent activity
GET  bike/track/not/data                  medals/mileage totals
GET  bike/rank?p&l&sort&date&diffNum      leaderboard
GET  bike/model/info/list                 supported models
GET  model/{code}                         model photos {name, imgList[]}
GET  model/conf?modelId=                  feature flags (ConfFunction codes, gear/light lists)
GET  model/instruction?modelId&language   manual PDF
GET  sys/version?computerModel&bikeModel  firmware versions
GET  bike/ctrl/{ctrlModeCode}             controller info
POST /unit/update {"mac":"…"}             remember unit change
GET  bike/car/name?ble=<MAC>              suggested scooter name
GET  bike/exception?code=&modelId=        fault-code explanation
POST bike/exception                       report fault
GET  fqa/list, POST feedback, GET feedback/list, GET feedback/{id}, POST feedback/msg
GET  msg/list, GET msg/hot, GET msg/clear, GET msg/hot/clear
POST oss/batch-upload                     image upload (avatars, photos)
```

## 2.4 Observed error codes (live, 2026-11-27)

```
GET  /captchaImage             → {"code":200,"data":{"img":"/9j/4AAQ…","uuid":"bda3ba3a…"}}
GET  /bike/user/list (no JWT)  → {"code":3001,"message":""}      not authenticated
POST /user/login (bad creds)   → {"code":50022,"message":""}     invalid credentials
```

HTTP status is always 200; branch on `code`.

## 2.5 Python example

```python
from gogo_api import GogoApi
api = GogoApi()
api.login(email="you@example.com", password="secret")   # stores api.token
print(api.user()["nickName"])
for bike in api.bikes():
    print(bike["carName"], bike["bluetooth"], bike["modelId"], bike["id"])
```

---

# PART 3 — Images, colours, media

## 3.1 Scooter renders (`assets/scooter/`)

| File | Contents |
|---|---|
| `pic_scooter.png` | main scooter render, dark grey deck with cyan LED strip and red reflectors, 1448×1086 |
| `pic.png` | same scooter, square 1520×1520 crop |
| `default_car.png` | white **AVENTON Pace 500** e-bike (placeholder for e-bike models) 1400×780 |
| `bike_default_img.png` | grey **LEQISMART** scooter (OEM), 1000×1000, list thumbnail |
| `car1.png`, `che_image.png` | older vehicle illustration for the bind screen |
| `car_login_bg_icon.png` | photo of an empty mountain highway (login background) 1276×2100 |
| `img_car.png`, `pic_moren.png`, `icon_scooter.png`, `icon_scooter_white.png` | small vehicle glyphs / placeholders |

## 3.2 Branding (`assets/branding/`)

`logo_image.png` ("Pro" wordmark + cyan RSSI fan), `login_logo.png`, `launch_page.png` (splash),
`bg.png` (dark gradient), `ic_launcher.png`, `image_register.png`, `mail_pic.png`, `pic_email.png`,
`pic_data.png` (empty state), `xuanze1.png`.

## 3.3 UI icons (`assets/ui-icons/`)

`lanya.png` / `lanya_blue.png` (Bluetooth off/on), `pic_home_bluetooth_n/p.png`,
`chedeng_bg.png` (head-lamp), `chekuang_icon(_blue).png` (vehicle frame), `distance_1/2.png`
(odometer tiles), `icon_go_hint.png` (big GO CTA), `icon_light_round.png` (ambient light ring),
`riding.png`, `default_graph.png`, `choice.png`, `pic_thedefault_120.png`, `user_header.png`.

## 3.4 Badges, fonts, media

`assets/level-badges/lv1..lv6.png` + `lv1..lv6_grey.png` (ride levels), `iocn_silvermedal.png`,
`iocn_tree.png`, `vip.png`.
`assets/fonts/BEBAS.TTF` (Bebas Neue — dashboard numerals).
`assets/media/login_background.mp4` (login loop), `cactus.mp3` (alarm), `camera_scan_beep.mp3`,
`sample-user-manual(-en).pdf` (bundled manual).

`extracted/ASSET-INVENTORY.csv` lists **all 798** image resources with path/name/bytes/density.

## 3.5 Palette

```
Primary navy     #002060   (colorPrimary = colorAccent = colorPrimaryDark)
Glow cyan        #00FFF1   deck LED / active / "GO" CTA
Cyan light       #3BFFFF   #58E5FB   #37D5D7
Deep night       #010B20   #02070B   #080A12   #0C0C0C
Dark cards       #101320   #151724   #1A1E29/#1A1E2C   #202431   #252A3B
Dark borders     #2C2F3C   #313746   #3B4254   #41485B   #50525E
Text primary     #0C0C0C        Text secondary #737373        hint #8D8D8D
Light surfaces   #FFFFFF #F7F8FB #F6F6F6 #F2F2F2 #EFF2F5 #E9EAEE #E5E8EB #DFE2E6
Danger           #EF4C5C #EA5444 #E02433 #D63E4D #FF5224
Warning          #F9AE0D #FFB007 #FFB84D
Success          #1CA032 #44DB5E #6FC7AC
Info             #3A9CF5 #3D9FFA #2074C0 #67A4F6
Scrims           #20002060 #66002060 #50000000 #20FFFFFF #40FFFFFF #2267A4F6 #303A9CF5
```

Theme: `AppTheme` (`Theme.AppCompat.Light.NoActionBar`), toolbar title black,
`app_theme_label` etc. all resolve to `#002060`. Full list: `extracted/res-values/colors.xml`.

---

# PART 4 — Running the tools

```bash
pip install bleak requests

# BLE
python tools/gogo_ble.py scan
python tools/gogo_ble.py --mac AA:BB:CC:DD:EE:FF dump
python tools/gogo_ble.py --mac AA:BB:CC:DD:EE:FF monitor
python tools/gogo_ble.py --mac AA:BB:CC:DD:EE:FF control 6 0      # unlock
python tools/gogo_ble.py --mac AA:BB:CC:DD:EE:FF control 6 1      # lock
python tools/gogo_ble.py --mac AA:BB:CC:DD:EE:FF history

# API
python tools/gogo_api.py captcha
python tools/gogo_api.py login --email you@example.com --password secret --save token.json
python tools/gogo_api.py bikes  --token token.json
python tools/gogo_api.py realtime --token token.json --bike <id>
python tools/gogo_api.py trips  --token token.json --date 2026-11-01
```

Both scripts are dependency-light and were syntax-checked and self-tested
(`pack_v0/pack_v1/unpack_v0/unpack_v1`, telemetry decoding, auth-table loading) with Python 3.12.

⚠️ `control 12 1` = factory reset, `control 3 …` = speed limits, `control 10/13` = controller
settings. Read-only commands (`dump`, `monitor`, `history`, `selfcheck`, all API GETs) first.


