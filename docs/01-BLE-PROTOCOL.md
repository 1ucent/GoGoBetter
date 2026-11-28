# 01 — GOGO Connect BLE protocol

Everything below was recovered from `com.dt.smart.gogo.ble.*`,
`com.digitech.lib_common.ble.*` in `classes2.dex` (see `_work/jadx_out/sources/...`).

Classes involved:

| Class | Role |
|---|---|
| `com.dt.smart.gogo.ble.core.BleCore` | FastBle singleton, scan/connect, per-MAC connector cache |
| `CommonMeterConnector` | binds `BleConfig` (MAC + UUIDs) to `CommonPacker` + `CommonMeterSender` |
| `CommonPacker` | framing/unframing (protocol v0 and v1+) |
| `CommonMeterSender` | builds every outgoing command |
| `CommonMeterProcessor` | parses every incoming command |
| `MeterParams` / `PARAMS` | decoded live state (speed, battery, lock…) |
| `ControlItem` | `(item, type, value)` replies to `CMD 0x32` |

---

## 1. GATT map

The app builds `BleConfig(mac, autoNotify=true, txUuids, rxUuids)`
(`DeviceVM.createMeterConnector`, defaults used when the server sends no `uuidJson`):

| Direction | Service | Characteristic | Notes |
|---|---|---|---|
| **Write to scooter** | `0000fff0-0000-1000-8000-00805f9b34fb` | `0000fff2-0000-1000-8000-00805f9b34fb` | `BleConfig.rxUuids`, write **without** response |
| **Notify from scooter** | `0000fff0-0000-1000-8000-00805f9b34fb` | `0000fff1-0000-1000-8000-00805f9b34fb` | `BleConfig.txUuids`, notifications enabled right after connect |
| CCCD | – | `00002902-0000-1000-8000-00805f9b34fb` | handled by FastBle |

The four UUID strings are also delivered by the backend in
`CarDevice.uuidJson` → `BleUUID { serverFTxUUID, serverTxUUID, serverFRxUUID, serverRxUUID }`.
If a field is empty the app falls back to the table above, so **FFF0/FFF1/FFF2 is the default for
every model**; only re-map when the scooter advertises something else.

### Transport behaviour

* Library: `com.clj.fastble` (FastBle). `BleManager.write(device, svc, chr, data, false, cb)`
  → **write no response**, split into MTU-sized chunks.
* No explicit `setMtu()` call in this build; `BleManager.setSplitWriteNum(mtu)` is only called if a
  future MTU change succeeds. All frames used by the app are ≤ 20 bytes, so 23-byte default MTU is
  enough. When you write longer frames (upgrade chunks) negotiate MTU 247 and chunk accordingly.
* Reconnect policy: `ConnectStep` state machine is polled every **200 ms**; a step that gets no
  reply retries 3× and then falls back to `Init` (full reconnect). Parameter polling after a
  successful handshake happens every **500 ms** (`COMMUNICATE_INTERVAL = 0x1F4`).

---

## 2. Frame format

Two framing generations exist. The app calls them *protocol version 0* and *version > 0*; the
version is learned from `CMD 0x0C` (protocol-version request) at the very beginning of a session.
Version 0 is used while the app has not yet received an answer to `0x0C`.

### 2.1 Version 0 (plain framing)

```
offset  size  field
0       1     0x55                 HEAD
1       1     CMD
2       1     LEN                  = number of DATA bytes (0..128)
3       LEN   DATA…
3+LEN   1     CHECK                = ~(XOR of all preceding bytes) & 0xFF
```

Total frame length = `LEN + 4`. Receiver rejects a frame when `frame[0] != 0x55` or
`frame[2] != frame.length - 4`.

### 2.2 Version 1+ ("MAC-keyed / random" framing)

```
offset  size  field
0       1     HEAD_MAC             = ~(XOR of the 6 MAC bytes) & 0xFF
1       1     (CMD - R) & 0xFF
2       1     (LEN + 1) & 0xFF     LEN = DATA length
3       LEN   DATA…
3+LEN   1     R                    random 0..254, the same value used in byte 1
4+LEN   1     CHECK                = ~(K2 ^ ((XOR(all bytes 0..3+LEN) ^ K0) ^ K1)) & 0xFF
```

* `R` is re-drawn per frame (`kotlin.random.Random(255).nextInt(0, 255)`, so 0…254).
* `K0,K1,K2` = `CHECK_RANDOM`, default `0A 0B 0C`. After a *versioned* authentication
  (`auth reply sort >= 3`) the app replaces it with the 3 random bytes the scooter returned,
  which makes the checksum **session-keyed**. Reset to `0A 0B 0C` on every new connection.
* Total length = `LEN + 5`; the receiver validates `frame[0] == HEAD_MAC` and
  `frame[2] == frame.length - 4`.
* Command decode: `cmd = (frame[1] + frame[LEN+3]) & 0xFF` (re-add the random byte).
* The processor sees `len = frame[2] - 1` and `dataPos = 3` (i.e. the random byte is *inside* the
  length field but not part of the payload).

`HEAD_MAC` example — MAC `A4:C1:38:12:34:56`:

```
raw:  A4 C1 38 12 34 56
xor :  A4^C1=65, 65^38=5D, 5D^12=4F, 4F^34=7B, 7B^56=2D
HEAD_MAC = (~0x2D)&0xFF = 0xD2
```

### 2.3 Encoder/decoder reference

```python
def mac_head(mac: str) -> int:
    b = bytes.fromhex(mac.replace(":", ""))
    x = 0
    for v in b: x ^= v
    return (~x) & 0xFF

def xor_all(buf: bytes) -> int:
    x = 0
    for v in buf:
        x ^= v
    return x

def pack_v0(cmd: int, data: bytes = b"") -> bytes:
    f = bytes([0x55, cmd, len(data)]) + data
    return f + bytes([(~xor_all(f)) & 0xFF])

def pack_v1(mac, cmd, data=b"", key=b"\x0a\x0b\x0c"):
    r = random.randrange(0, 255)
    f = bytes([mac_head(mac), (cmd - r) & 0xFF, (len(data) + 1) & 0xFF]) + data + bytes([r])
    x = 0
    for v in f: x ^= v
    return f + bytes([(~(key[2] ^ ((x ^ key[0]) ^ key[1]))) & 0xFF])

def unpack(frame: bytes, head: int, key=b"\x0a\x0b\x0c", v1=True):
    if v1:
        assert frame[0] == head and frame[2] == len(frame) - 4
        cmd = (frame[1] + frame[-2]) & 0xFF
        ln  = frame[2] - 1
    else:
        assert frame[0] == 0x55 and frame[2] == len(frame) - 4
        cmd = frame[1]
        ln  = frame[2]
    return cmd, frame[3:3 + ln]
```

---

## 3. Session handshake (what the app does after connecting)

`DeviceVM` runs a state machine (`ConnectStep`) ticked every 200 ms. Order:

```
Init ──► Connect ──► Version(0x0C) ──► Authentication(0x02 ×1..3) ──► Timing(0x06)
     ──► FIRMWARE_VERSION(0x04) ──► Communicating(0x37 group 1 / group 2 loop)
```

| Step | Action | Success condition | Retries |
|---|---|---|---|
| `Init` | `BleManager.disconnectAllDevice()`, read `CarDevice.bluetooth` + `uuidJson`, build connector, `connect()` | connect callback | – |
| `Connect` | reset check-random to `0A 0B 0C`, move to `Version` when `isConnect()` | – | – |
| `Version` | send `0x0C` | `0x0D` reply → `version = hi<<8 \| lo`, then `sendAuth(sort=1)` | 3 × 200 ms |
| `Authentication` | send `0x02` with 3 table lookups | `0x03` reply `ok=1`; `sort == -1` (1-byte reply, protocol v0) → done; `sort >= 3` → store 3 random bytes as new `CHECK_RANDOM` → done; else `sort++` and repeat | 3 |
| `Timing` | send `0x06` local time | `0x07` reply `0x00` | 3 |
| `FIRMWARE_VERSION` | send `0x04` | `0x05` reply (also triggers `GET bike/ctrl/{code}` REST call) | 3 |
| `Communicating` | `0x37` group 1, then group 2, then 1, … | any `0x38` reply sets `hasCmdResponse` | reconnect after 5 empty rounds |

After the handshake, group 1 and group 2 are requested alternately every 500 ms; that is the entire
"live dashboard" feed. (`0x37` group 3 = gear speed limits and group 4 = battery details are only
read by the settings screen.)

### 3.1 The authentication challenge (`CMD 0x02` → `0x03`)

The scooter asks the phone to prove it knows a secret 256-entry lookup table. The table ships in the
APK as a plain text file — `res/raw/authentication.txt`
(copied to `extracted/raw/authentication.txt`, first bytes shown):

```
f5 8e d1 99 36 25 c5 46 48 de 34 7f f8 5b 22 d2 13 57 81 d6 2d 63 86 a9 1f e2 e4 ad 69 07 d7 b2
8d 17 13 7c fa e2 0c 51 b8 21 ea 54 72 63 cf 86 d9 4e b4 a4 8f 38 3f 7f 00 8f 6f 24 a6 0c da ce
08 79 99 b8 e7 b0 9b c1 8e 75 47 63 1d 1e d4 86 30 39 a7 a4 be f9 68 1e 7f cc 2d c3 75 6c 4c 47
...
02 38 8f 31
```

(256 bytes, whitespace separated hex, parsed with `Integer.parseInt(token, 16)`.)

**Protocol v0 request payload (6 bytes)**

```
[i0, T[i0], i1, T[i1], i2, T[i2]]      # each index random in [0, 255)
```

**Protocol v1+ request payload (7 bytes)**

```
[authSort, i0, T[i0], i1, T[i1], i2, T[i2]]
```

`authSort` starts at 1 and is echoed by the scooter; the app only accepts the session once the
scooter replies with `sort >= 3`.

**Reply `CMD 0x03`**

```
DATA[0]     1 = success, 0 = failure
DATA[1]     sort echo                 (absent for protocol v0 → the app treats it as "final ok")
DATA[2..4]  3 random bytes            → become the new CHECK_RANDOM for v1 framing
```

Because that table is identical in every install, any client can answer the challenge — it is
obfuscation, not security. But remember the scooter keys the *frame checksum* with the 3 bytes it
returns, so you must capture that reply before you can send v1-framed commands.

---

## 4. Command reference

`CMD_*` constants live in `com.dt.smart.gogo.ble.CommonCMD`; sender methods in
`CommonMeterSender`, parser in `CommonMeterProcessor`.

### 4.1 Session / housekeeping

| CMD | Sender method | Payload (phone → scooter) | Reply | Meaning |
|---|---|---|---|---|
| `0x02` | `sendAuth` | 6 or 7 bytes (§3.1) | `0x03` | authenticate |
| `0x04` | `sendFirmwareVersion` | – | `0x05` | read meter/controller versions |
| `0x06` | `sendTimingSync` | `[tzHours, year-2000, month, day, hour, min, sec]` | `0x07` `[0=ok]` | set clock |
| `0x08` | *scooter → phone* | – | – | fault report (one code byte) |
| `0x09` | `sendErrorReportReceive` | – | – | ack fault report |
| `0x0A` | *scooter → phone* | `[1=charging, 0=idle]` | – | charge-state report |
| `0x0B` | `sendChargeReportReceive` | – | – | ack charge report |
| `0x0C` | `sendCheckVersion` | – | `0x0D` `[hi, lo]` | protocol version |
| `0x32` | `sendControl` | `[item, valHi, valLo]` | `0x33` `[item, …]` | write a setting (§6) |
| `0x34` | `sendSelfCheck` | – | `0x35` `[bitmask]` | self-test |
| `0x37` | `sendParamsGroup` | `[group]` = 1, 2, 3 or 4 | `0x38` `[group, …]` | read telemetry (§5) |
| `0x70` | `sendNearUnlockRssi` | `[type=0, distance]` | `0x71` `[0=ok]` | proximity-unlock radius (stored default 50) |
| `0x72` | `sendBlePairPin` | PIN bytes | `0x73` | BLE pairing PIN (no UI in 1.1.5) |

`0x08` payload: the parser formats `DATA[1]` as `%02X`; the app also reports it to the backend as
`"E"+code` (`POST bike/exception`, `GET bike/exception?code=E..&modelId=..`).

### 4.2 Ride history sync

| CMD | Direction | Payload | Meaning |
|---|---|---|---|
| `0x62` | scooter → phone | – | "history available" |
| `0x63` | phone → scooter | – | request history |
| `0x64` | scooter → phone | `[date u32 BE]` + N × 7-byte records | history trips |
| `0x65` | phone → scooter | – | ack |

Record layout (7 bytes from the record start `p`):

```
p+0..1  ridingTime   u16 BE   (seconds)
p+2..3  maxSpeed     u16 BE
p+4     timePeriod   u8       (index of the day-part bucket)
p+5..6  mileage      u16
```

`N = (LEN - 4) / 7` in the app's math. The trips are stamped with the `CarDevice.id` / `User.id` of
the logged-in account and POSTed to `bike/track/not` as a list of lists of `HistoryRecord`.

### 4.3 Firmware upgrade (meter / controller / battery)

| CMD | Payload | Reply | Meaning |
|---|---|---|---|
| `0x20` | – | `0x21` | reset into bootloader |
| `0x22` | `[devType, crc(1B, or 2B for battery), size u32 BE]` | `0x23` `[devType, 0=allow]` | begin upgrade |
| `0x24` | `[devType, index u32 BE, chunk…]` | `0x25` `[devType, 0=ok]` | data packet |
| `0x26` | `[devType]` | `0x27` `[devType, 0=ok]` | finish |

`DeviceType`: `0 = METER`, `1 = CONTROLLER`, `2 = BATTERY`.

---

## 5. Reading scooter data (`0x37` / `0x38`)

`DATA[0]` of a `0x38` reply is the group number; the rest is the block. Offsets are relative to the
start of `DATA`, i.e. `DATA[1]` is the first value byte.

### Group 1 — odometer / trip / speed (`DATA[0] == 1`)

| Offset | Type | Field (`PARAMS`) | Scaling |
|---|---|---|---|
| 1..4 | u32 BE | `TOTAL_RIDE_DISTANCE` | km (miles when unit = 1) |
| 5..8 | u32 BE | `TOTAL_RIDE_TIME` | seconds |
| 9..12 | u32 BE | `TRIP_MILEAGE` | same unit as distance |
| 13..16 | u32 BE | `TRIP_TIME` | seconds |
| 17..18 | u16 BE | `TRIP_AVG_SPEED` | km/h |
| 19..20 | u16 BE | `AVG_SPEED` | km/h |
| 21 | u8 | `BATTERY_PERCENT` | % |
| 22..23 | u16 BE | `REMAIN_DISTANCE` | estimated range |
| 24..25 | u16 BE | `REAL_POWER` | W |
| 26..27 | u16 BE | `RATED_POWER` | W |
| 28..29 | u16 BE | `VOLTAGE_VALUE` | 0.1 V |
| 30..31 | u16 BE | `ELECTRICITY_VALUE` | current ×10 |
| 32..33 | u16 BE | `REALTIME_SPEED` | km/h (`> 0` ⇒ riding) |

### Group 2 — switches / modes (`DATA[0] == 2`)

| Offset | Field | Values |
|---|---|---|
| 1 | `HEAD_LAMP` | 1 = on |
| 2 | `AUTO_POWER_OFF_TIME` | index of the auto-power-off step |
| 3 | `UNIT` | 0 = km, 1 = mile (`isKm()` ⇔ `== 0`) |
| 4 | `GEAR` | 0..3 |
| 5 | `LOCK` | **1 = locked** |
| 6 | `BACKGROUND_LIGHT` | brightness index |
| 7 | `BOOT_MODE` | 0 = zero-start allowed |
| 8 | `CRUISE_MODE` | 1 = on |
| 9 | `ENERGY_RECOVERY` | level |
| 10 | `MOOD_LIGHT` | 1 = on |
| 11 | `AUTO_LOCK_OF_POWER_OFF` | level (optional, only when LEN > 11) |

### Group 3 — gear speed limits (`DATA[0] == 3`)

| Offset | Field |
|---|---|
| 1 | `LIMIT_SPEED_1` |
| 2 | `LIMIT_SPEED_2` |
| 3 | `LIMIT_SPEED_3` |

Settings UI defaults when unknown: 3 / 9 / 14.

### Group 4 — battery detail (`DATA[0] == 4`)

| Offset | Type | Field | Notes |
|---|---|---|---|
| 1..2 | u16 BE | `BATTERY_REMAIN_CAPACITY` | |
| 3 | u8 | `BATTERY_DISCHARGE_RATE` | |
| 4..5 | u16 BE | produced year | formatted `%d/%02d/%02d` |
| 6 | u8 | produced month | |
| 7 | u8 | produced day | |
| 8..9 | u16 BE | `BATTERY_DISCHARGE_CAPACITY` | |
| 10..13 | u32 BE | `BATTERY_DISCHARGE_ENERGY` | |
| 14..15 | u16 BE | `BATTERY_CYCLE_INDEX` | |
| 16..19 | u32 BE | `BATTERY_EXTREME_CHARGE_TIME` | |
| 20..23 | u32 BE | `BATTERY_EXTREME_STORAGE_TIME` | |
| 24..25 | u16 BE | `BATTERY_OVER_DISCHARGE_COUNT` | |
| 26 | u8 | `BATTERY_TEMPERATURE` | **value − 50 = °C** |

### Firmware version (`0x05` reply)

```
DATA[0..2]     3 ASCII chars        meterModeCode              e.g. "GOG"
"V" + 4..6     "V%d.%d.%d"         meterVersion
DATA[7..8]     u16 BE              meterVersionCode           (compared with GET sys/version)
DATA[9..11]    "V%d.%d.%d"         controllerSoftVersion      (only when LEN > 9)
DATA[12..14]   "V%d.%d.%d"         controllerHWVersion
DATA[15..17]   3 ASCII chars       controlModeCode            (only when LEN > 15)
DATA[18..19]   u16 BE              controlModeVersionCode
```

### Self check (`0x35`)

One bitmask byte exposed as `SelfCheckResult.bit0 … bit7` (brake, throttle, motor, controller,
battery, display … depending on model).

---

## 6. Writing settings — `CMD 0x32`

Payload is always `[item, valueHi, valueLo]`. Items observed in the UI (`DeviceFragment`,
`DeviceSettingAct`, `DeviceSettingVM`):

| item | Meaning | Values | Where used |
|---|---|---|---|
| `1` | head lamp | 0/1 | dashboard lamp button |
| `2` | auto-lock after power-off | level | model-config driven UI |
| `3` | speed limit | `[3, 0x01, speed]` per gear | settings → speed limit, `setLimitV2` |
| `4` | unit | 0 = km, 1 = mile | settings → unit, auto "switch to miles" |
| `5` | gear | 1 = low, 2 = medium, 3 = high | dashboard gear buttons |
| `6` | lock | **1 = lock, 0 = unlock** | dashboard lock button |
| `7` | instruction / manual | – | |
| `8` | zero-start (boot) mode | 0/1 | settings → zero launch |
| `9` | cruise control | 0/1 | dashboard cruise toggle (confirmation dialog) |
| `10` | energy recovery level | index | settings → energy recovery |
| `11` | ambient / mood light | 0/1 | dashboard mood-light button |
| `12` | **factory reset** | 1 | settings → factory reset *and* unbind sequence |
| `13` | auto power-off time | index | settings → auto shutdown |
| `15` | joystick demo | `[15, direction, strength]` | hidden demo mode (`controlJoystick`) |

A `0x33` reply echoes the item: `DATA[0] = item`, `DATA[1..2] = value`. The app treats
`item == 3` as "speed limit accepted" and `item == 4` as "unit accepted" (then calls
`POST /unit/update` with `{"mac": "<MAC>"}`).

`ConfFunction` (`ui/ConfFunction.java`) is the *server-driven feature registry* that decides which
controls a model shows. Its codes are close to but **not identical** with the control items — use the
table above for actual writes:

```
NICK -2, PHOTO -1, HEAD_LAMP 1, POWER_OFF_AUTO_LOCK 2, SPEED_LIMIT 3, UNIT 4, GEAR 5, LOCK 6,
INSTRUCTION 7, LAUNCH_MODE 8, CRUISE 9, FACTORY_RESET 10, CHECK_ERROR 11, BATTERY_INFO 12,
NEAR_UNLOCK 13, DEVICE_REGISTER_TIME 14, LIGHT_MODE 15, DIRECTION_CONTROL 16,
AMBIENT_LIGHT_MODE 17, HEAD_TAIL_LIGHT 18, ENERGY_RECOVERY 19, LIGHT_LINK 20, BLE_FIND_CAR 21,
TCS 22, AUTO_LIGHT 23, FIRMWARE_UPGRADE -3
```

---

## 7. Worked session (protocol v0, byte-accurate)

```
phone → 55 0C 00 A6                    sendCheckVersion()  (checksum = ~(0x55^0x0C^0x00) = 0xA6)
scoot → 55 0D 02 00 00 A5             version reply, version = 0x0000 → stay on v0 framing
phone → 55 02 06 i0 T[i0] i1 T[i1] i2 T[i2] CK      sendAuth(1)  (CK depends on the random picks)
scoot → 55 03 01 01 A9                auth OK, LEN = 1 → "final ok", session unlocked
phone → 55 06 07 00 1A 0B 1B 0E 1E 00 B1            sendTimingSync(2026-11-27 14:30:00, tz 0)
scoot → 55 07 01 00 AC                timing OK
phone → 55 04 00 AE                   sendFirmwareVersion()
scoot → 55 05 0F …                    firmware blob
phone → 55 37 01 01 9D                sendParamsGroup(1)  (0x55^0x37^0x01^0x01 = 0x62 → ~ = 0x9D)
scoot → 55 38 22 01 00 00 12 34 …     group 1, 34 bytes of telemetry
```

Checksums above were produced with `tools/gogo_ble.py` (`pack_v0`), so they can be re-verified
mechanically instead of by hand.


For protocol v1 everything is identical except the byte layout of §2.2, `0x02` carries 7 payload
bytes, and you must keep the 3 random bytes from the `0x03` reply as the new `CHECK_RANDOM`.

### Pitfalls

1. **Answer the auth challenge first.** Without it the scooter ignores `0x32`, `0x37`, etc.
2. Send `0x0C` immediately after connecting, before anything else.
3. The v1 checksum is session-keyed: after a reconnect reset `CHECK_RANDOM` to `0A 0B 0C` and redo the
   handshake.
4. Replies may be unsolicited (e.g. group 2 after a `0x32` write, `0x0A` while charging) — always
   parse by command byte rather than by expectation.
5. v0 drops frames with `DATA length > 128`; keep writes ≤ 20 bytes or negotiate MTU.
6. All multi-byte values are **big endian**, except the 7-byte history `mileage` field where the
   decompiled code is ambiguous — verify on your own scooter.
7. `PARAMS.LOCK == 1` means *locked*; a dashboard click while the toggle shows "locked" sends `0`
   (unlock), i.e. `item 6, value 0`.





`tools/gogo_ble.py` contains the complete, tested implementation; the framing helpers
(`pack_v0`/`pack_v1`/`unpack_v0`/`unpack_v1`) import nothing BLE-specific, so they can be
unit-tested standalone (see the self-test note in `tools/README.md`).

## Discovery, pairing & the GATT profile (from the vendor app)

Source of truth: `BleSearchVM` (scan/bind), `BleCore` (FastBle wrapper), `BleConnector` +
`BaseConnector` (connect/notify/write), `DeviceVM` (connect loop), `BleConfig` / `BleUUID`.

### How the official app finds a scooter
- Scans with **no service filter** and only `setScanTimeOut(10000)` (10 s per cycle, then restarts).
- Accepts a device only if its **advertised name** contains one of `LQ-`, `Hi-`, `megawheels-`
  (`BleSearchVM.findDevice`). Everything else is ignored.
- Parses the model from the name: split on `-`, take segment `[1]`; `[0:2]` = model code,
  `[2]` = version letter. `Hi-` is special-cased to model code `A5`.
- Then connects **by MAC address** (`BleManager.connect(mac)`), which comes from the account
  (`CarDevice.bluetooth`). iOS never exposes a peripheral MAC, so iOS must match by name/UUID instead.

### Connect & data path
- `BleConfig(mac, autoNotify, txUuids, rxUuids)`: `txUuids` = notify (scooter → phone),
  `rxUuids` = write (phone → scooter). Defaults `FFF0/FFF1` and `FFF0/FFF2`. Per-model overrides come
  from `BleUUID` (`serverFTxUUID`, `serverTxUUID`, `serverFRxUUID`, `serverRxUUID`) via
  `DeviceVM.createMeterConnector`.
- On connect, `onConnectSuccess` enables notify for every `txUuids` entry; the app then runs the
  handshake (`sendCheckVersion` → `sendAuth` → `sendTimingSync` → `sendFirmwareVersion`).
- Writes: `BleManager.write(device, serviceUuid, uuid, data, split = false)` — the whole frame goes to
  FastBle, which splits it to the negotiated MTU (`setSplitWriteNum(mtu)`).
- Reconnect: `DeviceVM.connectInterval()` retries every `DEFAULT_TIMEOUT` (5 s) until connected.

### What this means for iOS
- Match the scooter by **advertised name** (see the prefix list above); there is no MAC to filter on.
- Discover **all** services and use whatever notify/write pair the scooter exposes (do not assume `FFF0`).
- The MAC is still required for **v1 frame encryption**, so it must be supplied (account or manually).

## v1-only scooters (LQ-AC* / A10) & the auth success byte

Validated against a real **`LQ-AC200F5`** (JH2/YT2 controller, meter `V0.1.7`, controller `V1.0.9`):

- The scooter **ignores v0 frames entirely**. The version check (`0x0C`) must be sent with **v1
  framing** (`head = ~xor(mac)`, default key); it then replies `0x0D` with version `08 01` (= 2049).
  `ScooterSession.handshake()` retries the version check with v1 framing when the v0 attempt times out
  (this needs the MAC — iOS can't read it, so it comes from the account or the Advanced field).
- **Auth success is `payload[0] == 0`**, not `1`
  (`CommonMeterProcessor.process`: `success = (frame[dataPos] & 0xFF) == 0`). Each reply is
  `[0x00, sort, key0, key1, key2]`; the final round (sort 3) returns the 3-byte key that re-keys the
  v1 checksum.
- Replies arrive on **FFF1**; write to **FFF2** (`write-without-response`). `FFF3` is a second notify
  channel this model does not use.
- The scooter advertises its **MAC in manufacturer-specific data** (company `0xFFFF`, then the six
  address bytes). `BluetoothScooterLink` reads it from `CBAdvertisementDataManufacturerDataKey`, so the
  v1 framer gets the MAC automatically and the user does not have to type it.
- Verified read-only sequence: version (v1) → auth (3 rounds) → time sync → firmware → params groups
  1/2/3. `tools/gogo_ble.py dump` prints the decoded telemetry.

