# tools/

Two standalone reference clients, no dependencies on the decompiled code.

| File | Needs | What it does |
|---|---|---|
| `gogo_ble.py` | `pip install bleak` | BLE session: handshake (auth + time sync), read telemetry, control items, history, self-test |
| `gogo_api.py` | `pip install requests` | REST: captcha, login (email or SMS), register, password reset, account + scooter + trip data |

Both read `../extracted/raw/authentication.txt` (the BLE lookup table) — keep the folder layout
intact or pass the path explicitly.

## gogo_ble.py

```bash
python gogo_ble.py scan                         # list nearby BLE devices, find the scooter MAC
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF dump      # handshake + groups 1..4 + firmware (JSON)
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF monitor   # poll group 1/2 every 500 ms
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF selfcheck
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF history
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF near 50       # proximity-unlock radius
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF control 6 0   # unlock
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF control 6 1   # lock
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF control 1 1   # head lamp on
python gogo_ble.py --mac AA:BB:CC:DD:EE:FF raw 553701018A --no-handshake
```

Add `-v` to print every frame in both directions (hex) — that is also the fastest way to verify the
framing against your own firmware.

Control items (full table in `docs/01-BLE-PROTOCOL.md` §6):

```
1 head lamp      3 speed limit     4 unit (0=km,1=mile)   5 gear (1..3)
6 lock (1=lock)  8 zero-start      9 cruise              10 energy recovery
11 mood light    12 FACTORY RESET  13 auto power-off     15 joystick demo
```

> `control 12 1` factory-resets the controller. Don't.

## gogo_api.py

```bash
python gogo_api.py captcha
python gogo_api.py sms --phone +15551234567 --captcha ab12 --uuid <uuid-from-captcha>
python gogo_api.py login --phone +15551234567 --code 123456 --save token.json
python gogo_api.py login --email you@example.com --password 'secret' --save token.json

python gogo_api.py user      --token token.json
python gogo_api.py bikes     --token token.json
python gogo_api.py realtime  --token token.json --bike <bikeId>
python gogo_api.py trips     --token token.json --date 2026-11-01
python gogo_api.py medals    --token token.json
python gogo_api.py rank      --token token.json
python gogo_api.py messages  --token token.json
python gogo_api.py register-email --email new@example.com --password 'S3cret!'
python gogo_api.py logout    --token token.json --email you@example.com
```

Token handling: `--save token.json` writes `{"token": "...", "email": "...", "base": "..."}`, and
`--token token.json` (or `GOGO_TOKEN=...`) reads it back. Without arguments the module can be
imported and used directly:

```python
from gogo_api import GogoApi
api = GogoApi()
api.login(email="you@example.com", password="secret")
for bike in api.bikes():
    print(bike["carName"], bike["bluetooth"], bike["modelId"])
    print(api.bike_realtime(bike["id"]))
```

## Notes

* Both tools are read-first: `dump`, `monitor`, `history`, `selfcheck` and every API `GET` are safe.
* None of the scripts implement captcha solving, rate-limit circumvention or TLS interception — use
  them on accounts and hardware you own.
* `gogo_ble.py` keeps everything in one file on purpose so the framing code can be copy-pasted into a
  test harness; the framing helpers (`pack_v0`, `pack_v1`, `unpack_v0`, `unpack_v1`) have no BLE
  dependency at all and can be unit-tested with plain Python.
