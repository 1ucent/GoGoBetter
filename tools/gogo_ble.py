#!/usr/bin/env python3
"""
gogo_ble.py — reference client for GOGO Connect / LEQISMART scooters.

Protocol reverse-engineered from com.dt.smart.gogo 1.1.5 (see docs/01-BLE-PROTOCOL.md).

    pip install bleak
    python gogo_ble.py scan
    python gogo_ble.py --mac AA:BB:CC:DD:EE:FF dump
    python gogo_ble.py --mac AA:BB:CC:DD:EE:FF monitor
    python gogo_ble.py --mac AA:BB:CC:DD:EE:FF control 6 0     # unlock
    python gogo_ble.py --mac AA:BB:CC:DD:EE:FF control 6 1     # lock
    python gogo_ble.py --mac AA:BB:CC:DD:EE:FF near 50
    python gogo_ble.py --mac AA:BB:CC:DD:EE:FF history
    python gogo_ble.py --mac AA:BB:CC:DD:EE:FF raw 553701018A

Safety: `control 12 1` factory-resets the controller and `control 3 ...` rewrites speed
limits. Only run read-only commands until you understand your model.
"""

from __future__ import annotations

import argparse
import asyncio
import datetime as dt
import json
import os
import random
import sys
from typing import Optional

try:
    from bleak import BleakClient, BleakScanner
except ImportError:  # keeps --help working without bleak
    BleakClient = BleakScanner = None  # type: ignore

# ---------------------------------------------------------------- constants ---

SVC_UUID = "0000fff0-0000-1000-8000-00805f9b34fb"
NOTIFY_UUID = "0000fff1-0000-1000-8000-00805f9b34fb"
WRITE_UUID = "0000fff2-0000-1000-8000-00805f9b34fb"

CMD_AUTH = 0x02
CMD_AUTH_REPLY = 0x03
CMD_FW = 0x04
CMD_FW_REPLY = 0x05
CMD_TIME = 0x06
CMD_TIME_REPLY = 0x07
CMD_ERROR = 0x08
CMD_ERROR_ACK = 0x09
CMD_CHARGE = 0x0A
CMD_CHARGE_ACK = 0x0B
CMD_VERSION = 0x0C
CMD_VERSION_REPLY = 0x0D
CMD_CONTROL = 0x32
CMD_CONTROL_REPLY = 0x33
CMD_SELFCHECK = 0x34
CMD_SELFCHECK_REPLY = 0x35
CMD_PARAMS = 0x37
CMD_PARAMS_REPLY = 0x38
CMD_HISTORY_READY = 0x62
CMD_HISTORY_REQ = 0x63
CMD_HISTORY_DATA = 0x64
CMD_HISTORY_ACK = 0x65
CMD_NEAR_UNLOCK = 0x70
CMD_NEAR_UNLOCK_REPLY = 0x71
CMD_PAIR_PIN = 0x72
CMD_PAIR_PIN_REPLY = 0x73

DEFAULT_KEY = bytes((0x0A, 0x0B, 0x0C))

AUTH_TABLE_PATH = os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "extracted", "raw", "authentication.txt"
)


def load_auth_table(path: str = AUTH_TABLE_PATH) -> list:
    with open(path, "r", encoding="utf-8") as fh:
        return [int(tok, 16) for tok in fh.read().split()]


# ------------------------------------------------------------------ framing ---

def mac_bytes(mac: str) -> bytes:
    return bytes.fromhex(mac.replace(":", "").replace("-", "").strip())


def mac_head(mac: str) -> int:
    x = 0
    for b in mac_bytes(mac):
        x ^= b
    return (~x) & 0xFF


def xor_all(buf: bytes) -> int:
    x = 0
    for b in buf:
        x ^= b
    return x


def pack_v0(cmd: int, data: bytes = b"") -> bytes:
    if len(data) > 128:
        raise ValueError("v0 payload limited to 128 bytes")
    frame = bytes((0x55, cmd & 0xFF, len(data))) + data
    return frame + bytes(((~xor_all(frame)) & 0xFF,))


def pack_v1(head: int, cmd: int, data: bytes = b"", key: bytes = DEFAULT_KEY) -> bytes:
    r = random.randrange(0, 255)                  # Kotlin Random(255).nextInt(0, 255)
    frame = bytes((head, (cmd - r) & 0xFF, (len(data) + 1) & 0xFF)) + data + bytes((r,))
    x = xor_all(frame)
    check = (~(key[2] ^ ((x ^ key[0]) ^ key[1]))) & 0xFF
    return frame + bytes((check,))


def unpack_v0(frame: bytes) -> Optional[tuple]:
    if len(frame) < 4 or frame[0] != 0x55 or frame[2] != len(frame) - 4:
        return None
    if frame[-1] != ((~xor_all(frame[:-1])) & 0xFF):
        return None
    return frame[1], frame[3:3 + frame[2]]


def unpack_v1(frame: bytes, head: int, key: bytes = DEFAULT_KEY) -> Optional[tuple]:
    if len(frame) < 5 or frame[0] != head or frame[2] != len(frame) - 4:
        return None
    x = xor_all(frame[:-1])
    if frame[-1] != ((~(key[2] ^ ((x ^ key[0]) ^ key[1]))) & 0xFF):
        return None
    return (frame[1] + frame[-2]) & 0xFF, frame[3:3 + frame[2] - 1]


# ------------------------------------------------------------------ parsing ---

def u16(b: bytes, off: int) -> int:
    return (b[off] << 8) | b[off + 1]


def u32(b: bytes, off: int) -> int:
    return (b[off] << 24) | (b[off + 1] << 16) | (b[off + 2] << 8) | b[off + 3]


def decode_group(data: bytes) -> dict:
    """Decode a 0x38 payload (data[0] = group)."""
    if not data:
        return {}
    group = data[0]
    if group == 1:
        if len(data) < 34:
            return {"group": 1, "raw": data.hex()}
        return {
            "group": 1,
            "total_ride_distance": u32(data, 1),
            "total_ride_time": u32(data, 5),
            "trip_mileage": u32(data, 9),
            "trip_time": u32(data, 13),
            "trip_avg_speed": u16(data, 17),
            "avg_speed": u16(data, 19),
            "battery_percent": data[21],
            "remain_distance": u16(data, 22),
            "real_power": u16(data, 24),
            "rated_power": u16(data, 26),
            "voltage": u16(data, 28) / 10.0,
            "electricity": u16(data, 30) / 10.0,
            "realtime_speed": u16(data, 32),
        }
    if group == 2:
        if len(data) < 11:
            return {"group": 2, "raw": data.hex()}
        out = {
            "group": 2,
            "head_lamp": data[1],
            "auto_power_off_time": data[2],
            "unit": "km" if data[3] == 0 else "mile",
            "gear": data[4],
            "locked": bool(data[5]),
            "background_light": data[6],
            "boot_mode": data[7],
            "cruise_mode": data[8],
            "energy_recovery": data[9],
            "mood_light": data[10],
        }
        if len(data) > 11:
            out["auto_lock_of_power_off"] = data[11]
        return out
    if group == 3:
        if len(data) < 4:
            return {"group": 3, "raw": data.hex()}
        return {
            "group": 3,
            "limit_speed_1": data[1],
            "limit_speed_2": data[2],
            "limit_speed_3": data[3],
        }
    if group == 4:
        if len(data) < 27:
            return {"group": 4, "raw": data.hex()}
        return {
            "group": 4,
            "battery_remain_capacity": u16(data, 1),
            "battery_discharge_rate": data[3],
            "battery_produced": "%04d/%02d/%02d" % (u16(data, 4), data[6], data[7]),
            "battery_discharge_capacity": u16(data, 8),
            "battery_discharge_energy": u32(data, 10),
            "battery_cycle_index": u16(data, 14),
            "battery_extreme_charge_time": u32(data, 16),
            "battery_extreme_storage_time": u32(data, 20),
            "battery_over_discharge_count": u16(data, 24),
            "battery_temperature_c": (data[26] - 50) if len(data) > 26 else None,
        }
    return {"group": group, "raw": data.hex()}


def decode_firmware(data: bytes) -> dict:
    if len(data) < 9:
        return {"raw": data.hex()}
    out = {
        "meter_mode_code": data[0:3].decode("ascii", "replace"),
        "meter_version": "V%d.%d.%d" % (data[4], data[5], data[6]),
        "meter_version_code": u16(data, 7),
    }
    if len(data) > 14:
        out["controller_soft"] = "V%d.%d.%d" % (data[9], data[10], data[11])
        out["controller_hw"] = "V%d.%d.%d" % (data[12], data[13], data[14])
    if len(data) > 19:
        out["control_mode_code"] = data[15:18].decode("ascii", "replace")
        out["control_mode_version_code"] = u16(data, 18)
    return out


def decode_history(data: bytes) -> dict:
    if len(data) < 4:
        return {"raw": data.hex()}
    date = u32(data, 0)
    body = data[4:]
    trips = []
    for off in range(0, len(body) - 6, 7):
        rec = body[off:off + 7]
        trips.append(
            {
                "riding_time_s": (rec[0] << 8) | rec[1],
                "max_speed": (rec[2] << 8) | rec[3],
                "time_period": rec[4],
                "mileage": (rec[5] << 8) | rec[6],
            }
        )
    return {"riding_date": date, "trips": trips}


# ------------------------------------------------------------------- session ---

class ScooterSession:
    """One BLE session: connect, handshake, then read/write."""

    def __init__(self, mac: str, chunk: int = 20, verbose: bool = False):
        self.mac = mac
        self.head = mac_head(mac)
        self.version = 0
        self.key = bytes(DEFAULT_KEY)
        self.chunk = chunk
        self.verbose = verbose
        self.client = None
        self.buf = bytearray()
        self.queue = asyncio.Queue()
        self.table = load_auth_table()

    async def __aenter__(self):
        await self.connect()
        return self

    async def __aexit__(self, *exc):
        await self.close()

    def log(self, msg: str) -> None:
        if self.verbose:
            print("[ble]", msg, file=sys.stderr)

    async def connect(self) -> None:
        if BleakClient is None:
            raise SystemExit("bleak is not installed: pip install bleak")
        self.client = BleakClient(self.mac, timeout=20.0)
        await self.client.connect()
        await self.client.start_notify(NOTIFY_UUID, self._on_notify)
        self.log("connected to %s (head=0x%02X)" % (self.mac, self.head))

    async def close(self) -> None:
        if self.client and self.client.is_connected:
            try:
                await self.client.stop_notify(NOTIFY_UUID)
            except Exception:
                pass
            await self.client.disconnect()

    # rx --------------------------------------------------------------------
    def _on_notify(self, _char, data) -> None:
        self.buf.extend(data)
        self._pump()

    def _pump(self) -> None:
        while True:
            frame = self._extract()
            if frame is None:
                return
            self.queue.put_nowait(frame)

    def _extract(self):
        while self.buf:
            b0 = self.buf[0]
            use_v1 = self.version > 0 and b0 == self.head
            use_v0 = (not use_v1) and b0 == 0x55
            if not (use_v1 or use_v0):
                del self.buf[0]
                continue
            if len(self.buf) < 3:
                return None
            total = self.buf[2] + 4
            if total < (5 if use_v1 else 4):
                del self.buf[0]
                continue
            if len(self.buf) < total:
                return None
            cand = bytes(self.buf[:total])
            res = unpack_v1(cand, self.head, self.key) if use_v1 else unpack_v0(cand)
            if res is None:
                del self.buf[0]
                continue
            del self.buf[:total]
            return res
        return None

    async def recv(self, timeout: float = 2.0, match=None):
        loop = asyncio.get_running_loop()
        end = loop.time() + timeout
        while True:
            remain = end - loop.time()
            if remain <= 0:
                raise asyncio.TimeoutError()
            cmd, payload = await asyncio.wait_for(self.queue.get(), remain)
            self.log("< %02X %s" % (cmd, payload.hex(" ")))
            if match is None or cmd in match:
                return cmd, payload

    # tx --------------------------------------------------------------------
    async def send(self, cmd: int, data: bytes = b"") -> bytes:
        frame = pack_v1(self.head, cmd, data, self.key) if self.version > 0 else pack_v0(cmd, data)
        self.log("> %s" % frame.hex(" "))
        for off in range(0, len(frame), self.chunk):
            await self.client.write_gatt_char(
                WRITE_UUID, frame[off:off + self.chunk], response=False
            )
            await asyncio.sleep(0.02)
        return frame

    # protocol --------------------------------------------------------------
    def _auth_payload(self, sort: int) -> bytes:
        n = len(self.table)
        idx = [random.randrange(n) for _ in range(3)]
        pairs = [v for i in idx for v in (i & 0xFF, self.table[i] & 0xFF)]
        return bytes(([sort & 0xFF] + pairs) if self.version > 0 else pairs)

    async def handshake(self, auth_only: bool = False) -> None:
        self.version = 0
        self.key = bytes(DEFAULT_KEY)

        await self.send(CMD_VERSION)
        answered = False
        try:
            _, p = await self.recv(2.0, {CMD_VERSION_REPLY})
            self.version = ((p[0] << 8) | p[1]) if len(p) >= 2 else 0
            answered = True
        except asyncio.TimeoutError:
            self.version = 0
        if not answered:
            # v1-only scooters ignore v0 frames; retry with v1 framing.
            self.version = 1
            await self.send(CMD_VERSION)
            try:
                _, p = await self.recv(2.0, {CMD_VERSION_REPLY})
                self.version = ((p[0] << 8) | p[1]) if len(p) >= 2 else 0
                answered = True
            except asyncio.TimeoutError:
                self.version = 0
        self.log("protocol version %d" % self.version)

        sort = 1
        authed = False
        while sort <= 3:
            await self.send(CMD_AUTH, self._auth_payload(sort))
            _, p = await self.recv(2.0, {CMD_AUTH_REPLY})
            if not p or p[0] != 0:
                raise RuntimeError("scooter rejected authentication")
            if len(p) <= 1:              # protocol v0 answers with a single byte
                authed = True
                break
            if p[1] >= 3:                # encrypted handshake finished
                if len(p) >= 5:
                    self.key = bytes(p[2:5])
                authed = True
                break
            sort += 1
        if not authed:
            raise RuntimeError("authentication did not complete")
        if not auth_only:
            await self.sync_time()

    async def sync_time(self) -> None:
        now = dt.datetime.now()
        off = now.astimezone().utcoffset() or dt.timedelta(0)
        payload = bytes(
            (
                int(off.total_seconds() // 3600) & 0xFF,
                now.year % 2000,
                now.month,
                now.day,
                now.hour,
                now.minute,
                now.second,
            )
        )
        await self.send(CMD_TIME, payload)
        try:
            await self.recv(1.5, {CMD_TIME_REPLY})
        except asyncio.TimeoutError:
            pass

    async def firmware(self) -> dict:
        await self.send(CMD_FW)
        _, p = await self.recv(2.0, {CMD_FW_REPLY})
        return decode_firmware(p)

    async def params(self, group: int) -> dict:
        await self.send(CMD_PARAMS, bytes((group,)))
        _, p = await self.recv(2.0, {CMD_PARAMS_REPLY})
        return decode_group(p)

    async def control(self, item: int, value: int):
        await self.send(CMD_CONTROL, bytes((item & 0xFF, (value >> 8) & 0xFF, value & 0xFF)))
        try:
            _, p = await self.recv(2.0, {CMD_CONTROL_REPLY})
        except asyncio.TimeoutError:
            return None
        return {"item": p[0], "raw": p[1:].hex(" ")}

    async def self_check(self) -> dict:
        await self.send(CMD_SELFCHECK)
        _, p = await self.recv(2.0, {CMD_SELFCHECK_REPLY})
        mask = p[0] if p else 0
        return {"mask": "0x%02X" % mask, "bits": [(mask >> i) & 1 for i in range(8)]}

    async def near_unlock(self, distance: int):
        await self.send(CMD_NEAR_UNLOCK, bytes((0, distance & 0xFF)))
        try:
            _, p = await self.recv(1.5, {CMD_NEAR_UNLOCK_REPLY})
        except asyncio.TimeoutError:
            return None
        return {"ok": (p[0] == 0) if p else None}

    async def history(self, timeout: float = 5.0) -> dict:
        await self.send(CMD_HISTORY_REQ)
        _, p = await self.recv(timeout, {CMD_HISTORY_DATA})
        await self.send(CMD_HISTORY_ACK)
        return decode_history(p)

    async def raw(self, frame: bytes, timeout: float = 1.5):
        for off in range(0, len(frame), self.chunk):
            await self.client.write_gatt_char(
                WRITE_UUID, frame[off:off + self.chunk], response=False
            )
            await asyncio.sleep(0.02)
        try:
            return await self.recv(timeout)
        except asyncio.TimeoutError:
            return None


# ---------------------------------------------------------------------- cli ---

async def cmd_scan(args) -> None:
    if BleakScanner is None:
        raise SystemExit("bleak is not installed: pip install bleak")
    print("scanning for %.1f s ..." % args.timeout)
    devices = await BleakScanner.discover(timeout=args.timeout)
    for d in sorted(devices, key=lambda x: (x.name or "", x.address)):
        print("%-20s %-30s %s" % (d.address, (d.name or "?")[:30], getattr(d, "rssi", "")))


async def cmd_dump(args) -> None:
    async with ScooterSession(args.mac, args.chunk, args.verbose) as s:
        await s.handshake()
        out = {"protocol_version": s.version, "frame_key": s.key.hex()}
        for g in (1, 2, 3, 4):
            try:
                out["group%d" % g] = await s.params(g)
            except asyncio.TimeoutError:
                out["group%d" % g] = "timeout"
        try:
            out["firmware"] = await s.firmware()
        except asyncio.TimeoutError:
            out["firmware"] = "timeout"
        print(json.dumps(out, indent=2, ensure_ascii=False))


async def cmd_monitor(args) -> None:
    async with ScooterSession(args.mac, args.chunk, args.verbose) as s:
        await s.handshake()
        group = 1
        while True:
            stamp = dt.datetime.now().strftime("%H:%M:%S")
            try:
                data = await s.params(group)
                print(stamp, json.dumps(data, ensure_ascii=False), flush=True)
            except asyncio.TimeoutError:
                print(stamp, "timeout on group %d" % group, flush=True)
            group = 2 if group == 1 else 1
            await asyncio.sleep(args.interval)


async def cmd_control(args) -> None:
    async with ScooterSession(args.mac, args.chunk, args.verbose) as s:
        await s.handshake()
        reply = await s.control(args.item, args.value)
        print(json.dumps({"item": args.item, "value": args.value, "reply": reply}, ensure_ascii=False))
        await asyncio.sleep(0.4)
        try:
            print(json.dumps(await s.params(2), indent=2, ensure_ascii=False))
        except asyncio.TimeoutError:
            pass


async def cmd_near(args) -> None:
    async with ScooterSession(args.mac, args.chunk, args.verbose) as s:
        await s.handshake()
        print(json.dumps(await s.near_unlock(args.distance)))


async def cmd_history(args) -> None:
    async with ScooterSession(args.mac, args.chunk, args.verbose) as s:
        await s.handshake()
        print(json.dumps(await s.history(args.timeout), indent=2, ensure_ascii=False))


async def cmd_selfcheck(args) -> None:
    async with ScooterSession(args.mac, args.chunk, args.verbose) as s:
        await s.handshake()
        print(json.dumps(await s.self_check(), indent=2))


async def cmd_raw(args) -> None:
    frame = bytes.fromhex(args.frame.replace(" ", "").replace("0x", ""))
    async with ScooterSession(args.mac, args.chunk, args.verbose) as s:
        if not args.no_handshake:
            await s.handshake(auth_only=True)
        res = await s.raw(frame, args.timeout)
        reply = None
        if res is not None:
            reply = {
                "cmd": "0x%02X" % res[0],
                "data": res[1].hex(" "),
                "ascii": res[1].decode("latin1"),
            }
        print(json.dumps({"sent": frame.hex(" "), "reply": reply}, indent=2))


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="GOGO Connect / LEQISMART BLE reference client")
    p.add_argument("--mac", help="scooter BLE address, e.g. AA:BB:CC:DD:EE:FF")
    p.add_argument("--chunk", type=int, default=20, help="GATT write chunk size (default 20)")
    p.add_argument("-v", "--verbose", action="store_true", help="log every frame to stderr")
    sub = p.add_subparsers(dest="cmd", required=True)

    sp = sub.add_parser("scan", help="list nearby BLE devices")
    sp.add_argument("--timeout", type=float, default=8.0)
    sp.set_defaults(func=cmd_scan)

    sp = sub.add_parser("dump", help="handshake + read all parameter groups + firmware")
    sp.set_defaults(func=cmd_dump)

    sp = sub.add_parser("monitor", help="poll groups 1/2 forever")
    sp.add_argument("--interval", type=float, default=0.5)
    sp.set_defaults(func=cmd_monitor)

    sp = sub.add_parser("control", help="send CMD 0x32 (docs/01-BLE-PROTOCOL.md section 6)")
    sp.add_argument("item", type=int)
    sp.add_argument("value", type=int)
    sp.set_defaults(func=cmd_control)

    sp = sub.add_parser("near", help="set proximity-unlock distance (CMD 0x70)")
    sp.add_argument("distance", type=int)
    sp.set_defaults(func=cmd_near)

    sp = sub.add_parser("history", help="request ride history (CMD 0x63)")
    sp.add_argument("--timeout", type=float, default=5.0)
    sp.set_defaults(func=cmd_history)

    sp = sub.add_parser("selfcheck", help="run self test (CMD 0x34)")
    sp.set_defaults(func=cmd_selfcheck)

    sp = sub.add_parser("raw", help="write a raw hex frame and print the first reply")
    sp.add_argument("frame")
    sp.add_argument("--timeout", type=float, default=1.5)
    sp.add_argument("--no-handshake", action="store_true")
    sp.set_defaults(func=cmd_raw)
    return p


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    if args.cmd != "scan" and not args.mac:
        print("--mac is required for '%s'" % args.cmd, file=sys.stderr)
        return 2
    try:
        asyncio.run(args.func(args))
    except asyncio.TimeoutError:
        print("timed out waiting for the scooter", file=sys.stderr)
        return 1
    except RuntimeError as exc:
        print("error: %s" % exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())




