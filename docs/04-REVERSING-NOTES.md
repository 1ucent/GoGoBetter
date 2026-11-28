# 04 — Reversing notes (how this pack was produced)

## 1. Input files

```
GOGO-Connect_1.1.5_apkcube/
├─ base.apk                      54,645,383 B  ← all code + most resources
├─ split_config.arm64_v8a.apk     8,000,450 B  ← native libs only (no Java code)
├─ split_config.xhdpi.apk            74,909 B  ← density-specific resources
├─ split_config.<lang>.apk       29–86 KB each ← translated strings
└─ APKCube.txt                    "Source: https://apkcube.com"
```

`base.apk` alone contains everything needed: `classes.dex` (9.0 MB), `classes2.dex` (9.9 MB),
`classes3.dex` (2.9 MB), `classes4.dex` (2 KB), `resources.arsc` (751 KB), `assets/`, `res/`.
No obfuscation — package and class names are the originals.

Manifest highlights: package `com.dt.smart.gogo`, `BLUETOOTH_SCAN` with `neverForLocation`,
`BLUETOOTH_CONNECT/ADVERTISE`, `ACCESS_FINE_LOCATION`, `CAMERA`, `POST_NOTIFICATIONS`,
`android:networkSecurityConfig`, `android:name="com.dt.smart.gogo.App"`, ~25 activities
(`ui.login.LoginAct`, `ui.home.HomeActivity`, `ui.device.setting.DeviceSettingAct`, …).

## 2. Tooling used

| Tool | Version | Purpose |
|---|---|---|
| Temurin JDK | 17.0.21 | runtime for jadx/apktool (portable zip in `_work/jdk-17.0.21.1+2`) |
| jadx | 1.5.1 | DEX → Java (`_work/jadx_out/sources/…`) |
| apktool | 2.11.1 | DEX → smali + `resources.arsc` decode (`_work/apktool_out/…`) |
| bsdtar (`tar.exe`) | Windows 11 | APK unzip (`_work/apk_raw/…`) |

Reproduce:

```powershell
tar -xf _work\dl\jdk17.zip -C _work
tar -xf _work\dl\jadx.zip  -C _work
$env:JAVA_HOME = "$PWD\_work\jdk-17.0.21.1+2"

& "$PWD\_work\bin\jadx.bat" -d _work\jadx_out --threads-count 8 GOGO-Connect_1.1.5_apkcube\base.apk
& "$env:JAVA_HOME\bin\java.exe" -jar _work\dl\apktool.jar d -f -o _work\apktool_out GOGO-Connect_1.1.5_apkcube\base.apk
tar -xf GOGO-Connect_1.1.5_apkcube\base.apk -C _work\apk_raw
```

jadx provides the readable Java quoted throughout these docs; apktool was only needed for the few
methods jadx refused to decompile (the `ConnectStep` coroutine lives in
`_work/apktool_out/smali_classes2/com/dt/smart/gogo/ui/device/DeviceVM$connectInterval$1$invokeSuspend$$inlined$map$2$2.smali`).

## 3. Where things live in the decompiled tree

```
com/dt/smart/gogo/
├─ App.java                     Application, BleCore.init, MMKV init
├─ BuildConfig.java             BASE_URL, H5_HOST, VERSION_*
├─ ble/                         ★ protocol implementation
│  ├─ CommonCMD.java            command byte constants
│  ├─ CommonMeterConnector.java glue (listeners + sender + packer)
│  ├─ MeterParams.java / PARAMS.java
│  ├─ ControlItem.java, DeviceType.java, FirmwareVersion.java, SelfCheckResult.java, HistoryTrip.java
│  ├─ core/BleCore.java         FastBle wrapper
│  ├─ packet/CommonPacker.java  framing (v0 + v1)
│  ├─ process/CommonMeterProcessor.java   parsing of every reply
│  └─ sender/CommonMeterSender.java       building of every request
├─ net/api/AppApi.java          ★ every REST endpoint (Retrofit annotations)
├─ net/entity/*                 DTOs (CarDevice, User, LoginRequest, …)
├─ net/interceptor/HeadInterceptor.java   Bearer token
├─ encrypt/AppEncipher.java     RSA helper (unused by the DTOs)
├─ const/Global.java            token/user/vehicle state (MMKV)
├─ persistence/room/*           local cache: car_device, history_trip, model_conf …
└─ ui/
   ├─ login, register, login.verify, login.pwd   account flows
   ├─ device (DeviceFragment + DeviceVM ★ BLE state machine), device.setting,
   │  device.near (proximity unlock), device.upgrade (DFU)
   ├─ record, me, me.medal, me.feedback, bind, pdf, web …
   └─ ConfFunction.java        server-driven feature flags
com/digitech/lib_common/        shared library
├─ ble/BleConnector.java, ble/connect/{BaseConnector,BleConfig,BleNotify}
├─ net/* (RetrofitDsl, MotorConverterFactory, NetworkResponse, ApiException)
└─ widget/, gpx/, storage/ …
```

## 4. Quick pointers per question

| Question | Answer | Detail |
|---|---|---|
| Which UUIDs does the scooter use? | `FFF0` service, `FFF1` notify, `FFF2` write | doc 01 §1 |
| How do frames look? | `0x55 cmd len data ~xor`, or MAC-keyed v1 with session-keyed checksum | doc 01 §2 |
| How does authentication work? | 3 random indices into a 256-byte table from `res/raw/authentication` | doc 01 §3.1 |
| How do I read speed / battery / odometer? | `0x37` group 1, reply `0x38` | doc 01 §5 |
| How do I lock / unlock? | `0x32 [6,0,0]` unlock, `0x32 [6,0,1]` lock | doc 01 §6 |
| How do I learn the scooter MAC? | `GET bike/user/list` → `bluetooth`, or scan for a device exposing FFF0 | doc 02 §3.2 |
| Sign in / create account? | `POST user/login`, `POST user/send-register-email`, `POST user/mobile/register` | doc 02 §3.1 & §4 |
| Where is the token stored? | MMKV `KEY_TOKEN`, sent as `Authorization: Bearer …` | doc 02 §2 |
| Any request signing? | No — `encrypt()` methods are no-ops, TLS is trust-all | doc 02 §1 |
| Cloud trip history | `GET bike/track/not?date=…` | doc 02 §3.3 |
| Scooter images / colours | `assets/`, palette in doc 03 §6 | doc 03 |

## 5. Notable quirks found

* `CommonPacker` silently drops malformed frames and only pops a single byte on a mismatch, so a
  noisy stream resynchronises slowly — a client should use a proper ring buffer.
* `sendTimingSync()` timezone maths (`((offset/60)/60)/1000`) is broken for negative offsets; it
  compensates by parsing `"F"+abs` as hex. The scooter only needs a roughly correct clock.
* `DeviceVM.onMeterParams` throttles UI updates to `COMMUNICATE_INTERVAL` (500 ms) but stores every
  received value first.
* `Global.getToken()` returns `""` (not null) when logged out; `isLogin()` is derived from the token
  `LiveData`, so an empty token means "logged out" even if `KEY_USER` still holds a user object.
* The app keeps a Room copy of each scooter (`car_device`) and marks the active vehicle by the
  largest `selectTime` — that is the scooter the BLE stack connects to.
* Two OEM brands appear in one build (`LEQISMART` artwork, `AVENTON` placeholder): this is a
  white-label dashboard built on `com.digitech.lib_common`.

## 6. Cleaning up

`_work/` (~1.5 GB with the JDK and decompiled sources) is not needed to read the docs or use the
scripts:

```powershell
Remove-Item -LiteralPath 'C:\Users\mx5ve\Documents\GOGO-CONNECT\_work' -Recurse -Force -WhatIf
# drop -WhatIf to actually delete
```

