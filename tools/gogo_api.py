#!/usr/bin/env python3
"""
gogo_api.py — reference client for the GOGO Connect backend (app.phantomgogo.com).

Reverse-engineered from com.dt.smart.gogo 1.1.5 (see docs/02-ACCOUNT-API.md).

    pip install requests
    python gogo_api.py captcha
    python gogo_api.py login --email you@example.com --password secret --save token.json
    python gogo_api.py user      --token token.json
    python gogo_api.py bikes     --token token.json
    python gogo_api.py realtime  --token token.json --bike <bikeId>
    python gogo_api.py trips     --token token.json --date 2026-11-01

Only use this with an account you own. Logging in / registering is exactly what the official
app does; no captcha or rate-limit bypass is implemented.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from typing import Any, Optional

try:
    import requests
except ImportError:  # pragma: no cover
    requests = None  # type: ignore

BASE_URL = "https://app.phantomgogo.com"


class ApiError(RuntimeError):
    def __init__(self, code: Any, message: Any, http_status: int = 0):
        super().__init__("API error %s: %s" % (code, message))
        self.code = code
        self.message = message
        self.http_status = http_status


class GogoApi:
    """Thin wrapper around the Retrofit interface the app uses."""

    def __init__(self, token: Optional[str] = None, base: str = BASE_URL, timeout: float = 20.0):
        if requests is None:
            raise SystemExit("requests is not installed: pip install requests")
        self.base = base.rstrip("/")
        self.token = token
        self.timeout = timeout
        self.session = requests.Session()
        self.session.headers.update(
            {"Accept": "application/json", "User-Agent": "GOGO-Connect/1.1.5 (gogo_api.py)"}
        )

    # ------------------------------------------------------------------ core
    def _headers(self) -> dict:
        return {"Authorization": "Bearer " + self.token} if self.token else {}

    def call(self, method: str, path: str, **kwargs) -> Any:
        url = "%s/%s" % (self.base, path.lstrip("/"))
        resp = self.session.request(
            method.upper(), url, headers=self._headers(), timeout=self.timeout, **kwargs
        )
        try:
            body = resp.json()
        except ValueError:
            raise ApiError("HTTP_%d" % resp.status_code, resp.text[:200], resp.status_code)
        if not isinstance(body, dict):
            raise ApiError("HTTP_%d" % resp.status_code, "unexpected body", resp.status_code)
        if body.get("code") != 200:
            raise ApiError(body.get("code"), body.get("message"), resp.status_code)
        return body.get("data")

    # -------------------------------------------------------------- accounts
    def login(self, email=None, password=None, phone=None, code=None, type_=1, version=0) -> str:
        data = self.call(
            "POST",
            "user/login",
            json={
                "email": email,
                "password": password,
                "phone": phone,
                "code": code,
                "type": type_,
                "version": version,
            },
        )
        self.token = (data or {}).get("token")
        return self.token

    def captcha(self) -> dict:
        return self.call("GET", "captchaImage")

    def sms_send(self, phone: str, captcha_text: str, uuid: str, type_: str = "2", version: int = 0) -> Any:
        return self.call(
            "POST",
            "user/sms/send",
            json={"phone": phone, "code": captcha_text, "uuid": uuid, "type": type_, "version": version},
        )

    def register_email(self, email: str, password: str, code=None, version: int = 0) -> Any:
        return self.call(
            "POST",
            "user/send-register-email",
            json={"email": email, "password": password, "code": code, "version": version},
        )

    def register_phone(self, phone: str, password: str, code: str, version: int = 0) -> Any:
        return self.call(
            "POST",
            "user/mobile/register",
            json={"phone": phone, "password": password, "code": code, "version": version},
        )

    def verify_phone(self, phone: str, code: str, version: int = 0) -> Any:
        return self.call("POST", "user/verify/mobile", json={"phone": phone, "code": code, "version": version})

    def forget_password(self, email: str) -> Any:
        return self.call("GET", "user/send-forget-password-email/%s" % email)

    def reset_password_phone(self, phone: str, code: str, password: str, version: int = 0) -> Any:
        return self.call(
            "PUT",
            "user/password/mobile",
            json={"phone": phone, "code": code, "password": password, "version": version},
        )

    def change_password(self, old_password: str, password: str, version: int = 0) -> Any:
        return self.call(
            "PUT",
            "user/password/old",
            json={"oldPassword": old_password, "password": password, "version": version},
        )

    def user(self, version: int = 1) -> dict:
        return self.call("GET", "user", params={"version": version})

    def update_user(self, payload: dict, version: int = 0) -> Any:
        body = dict(payload)
        body["version"] = version
        return self.call("PUT", "user", json=body)

    def logout(self, email=None, name=None, phone=None) -> Any:
        return self.call("POST", "user/logout", json={"email": email, "name": name, "phone": phone})

    # -------------------------------------------------------------- scooters
    def bikes(self) -> list:
        return self.call("GET", "bike/user/list")

    def bike_realtime(self, bike_id: str) -> dict:
        return self.call("GET", "bike/real/time/%s" % bike_id)

    def bike_models(self) -> list:
        return self.call("GET", "bike/model/info/list")

    def model_conf(self, model_id: str) -> list:
        return self.call("GET", "model/conf", params={"modelId": model_id})

    def model_photo(self, model_code: str) -> dict:
        return self.call("GET", "model/%s" % model_code)

    def unit_update(self, mac: str) -> Any:
        return self.call("POST", "unit/update", json={"mac": mac})

    # ------------------------------------------------------------------ trips
    def trips(self, date: str, page: int = 1, limit: int = 20) -> dict:
        return self.call("GET", "bike/track/not", params={"date": date, "p": page, "l": limit})

    def trips_detail(self, date_millis: int) -> list:
        return self.call("GET", "bike/track/not/detail", params={"date": date_millis})

    def trips_recent(self, time_millis: int) -> list:
        return self.call("GET", "bike/track/not/recent", params={"timeMillis": time_millis})

    def medals(self) -> dict:
        return self.call("GET", "bike/track/not/data")

    def rank(self, page: int = 1, limit: int = 20, sort: int = 0, date: str = "", diff_num: int = 0) -> dict:
        return self.call(
            "GET",
            "bike/rank",
            params={"p": page, "l": limit, "sort": sort, "date": date, "diffNum": diff_num},
        )

    def messages(self, page: int = 1, limit: int = 20) -> dict:
        return self.call("GET", "msg/list", params={"p": page, "l": limit})

    def faq(self, page: int = 1, limit: int = 20) -> dict:
        return self.call("GET", "fqa/list", params={"p": page, "l": limit})


# ------------------------------------------------------------------ token io ---

def load_token(path: Optional[str]) -> Optional[str]:
    if not path:
        return os.environ.get("GOGO_TOKEN")
    with open(path, "r", encoding="utf-8") as fh:
        raw = fh.read().strip()
    if raw.startswith("{"):
        return json.loads(raw).get("token")
    return raw or None


def save_token(path: Optional[str], token: str, email: Optional[str] = None) -> None:
    if not path:
        return
    with open(path, "w", encoding="utf-8") as fh:
        json.dump({"token": token, "email": email, "base": BASE_URL}, fh, indent=2)
    print("token saved to %s" % path, file=sys.stderr)


def show(obj: Any) -> None:
    print(json.dumps(obj, indent=2, ensure_ascii=False))


# ---------------------------------------------------------------------- cli ---

def main(argv=None) -> int:
    p = argparse.ArgumentParser(description="GOGO Connect backend reference client")
    p.add_argument("--token", help="token file (json or plain text), or set $GOGO_TOKEN")
    p.add_argument("--base", default=BASE_URL, help="override API base URL")
    sub = p.add_subparsers(dest="cmd", required=True)

    sp = sub.add_parser("captcha", help="GET captchaImage")
    sp.set_defaults(func=lambda api, a: show(api.captcha()))

    sp = sub.add_parser("login", help="email-password or phone-SMS login")
    sp.add_argument("--email")
    sp.add_argument("--password")
    sp.add_argument("--phone")
    sp.add_argument("--code", help="SMS code (phone login)")
    sp.add_argument("--type", type=int, default=1)
    sp.add_argument("--save", help="write the token to this file")
    sp.add_argument("--no-verify", action="store_true", help="skip GET user after login")

    def _login(api, a):
        token = api.login(email=a.email, password=a.password, phone=a.phone, code=a.code, type_=a.type)
        if not a.no_verify:
            show(api.user())
        print("token: %s" % token)
        save_token(a.save, token, a.email or a.phone)

    sp.set_defaults(func=_login)

    sp = sub.add_parser("register-email", help="POST user/send-register-email")
    sp.add_argument("--email", required=True)
    sp.add_argument("--password", required=True)
    sp.add_argument("--code")
    sp.set_defaults(func=lambda api, a: show(api.register_email(a.email, a.password, a.code)))

    sp = sub.add_parser("register-phone", help="POST user/mobile/register")
    sp.add_argument("--phone", required=True)
    sp.add_argument("--password", required=True)
    sp.add_argument("--code", required=True)
    sp.set_defaults(func=lambda api, a: show(api.register_phone(a.phone, a.password, a.code)))

    sp = sub.add_parser("sms", help="POST user/sms/send (needs captcha text + uuid)")
    sp.add_argument("--phone", required=True)
    sp.add_argument("--captcha", required=True, help="text shown in the captcha image")
    sp.add_argument("--uuid", required=True)
    sp.add_argument("--type", default="2")
    sp.set_defaults(func=lambda api, a: show(api.sms_send(a.phone, a.captcha, a.uuid, a.type)))

    sp = sub.add_parser("verify-phone", help="POST user/verify/mobile")
    sp.add_argument("--phone", required=True)
    sp.add_argument("--code", required=True)
    sp.set_defaults(func=lambda api, a: show(api.verify_phone(a.phone, a.code)))

    sp = sub.add_parser("forget-password", help="GET user/send-forget-password-email/{email}")
    sp.add_argument("--email", required=True)
    sp.set_defaults(func=lambda api, a: show(api.forget_password(a.email)))

    sp = sub.add_parser("reset-password", help="PUT user/password/mobile")
    sp.add_argument("--phone", required=True)
    sp.add_argument("--code", required=True)
    sp.add_argument("--password", required=True)
    sp.set_defaults(func=lambda api, a: show(api.reset_password_phone(a.phone, a.code, a.password)))

    sp = sub.add_parser("change-password", help="PUT user/password/old")
    sp.add_argument("--old", required=True)
    sp.add_argument("--password", required=True)
    sp.set_defaults(func=lambda api, a: show(api.change_password(a.old, a.password)))

    sp = sub.add_parser("user", help="GET user?version=1")
    sp.set_defaults(func=lambda api, a: show(api.user()))

    sp = sub.add_parser("bikes", help="GET bike/user/list")
    sp.set_defaults(func=lambda api, a: show(api.bikes()))

    sp = sub.add_parser("realtime", help="GET bike/real/time/{bikeId}")
    sp.add_argument("--bike", required=True)
    sp.set_defaults(func=lambda api, a: show(api.bike_realtime(a.bike)))

    sp = sub.add_parser("models", help="GET bike/model/info/list")
    sp.set_defaults(func=lambda api, a: show(api.bike_models()))

    sp = sub.add_parser("model-conf", help="GET model/conf?modelId=")
    sp.add_argument("--model", required=True)
    sp.set_defaults(func=lambda api, a: show(api.model_conf(a.model)))

    sp = sub.add_parser("trips", help="GET bike/track/not?date=")
    sp.add_argument("--date", required=True, help="yyyy-MM-dd")
    sp.add_argument("--page", type=int, default=1)
    sp.add_argument("--limit", type=int, default=20)
    sp.set_defaults(func=lambda api, a: show(api.trips(a.date, a.page, a.limit)))

    sp = sub.add_parser("medals", help="GET bike/track/not/data")
    sp.set_defaults(func=lambda api, a: show(api.medals()))

    sp = sub.add_parser("rank", help="GET bike/rank")
    sp.add_argument("--date", default="")
    sp.add_argument("--sort", type=int, default=0)
    sp.set_defaults(func=lambda api, a: show(api.rank(date=a.date, sort=a.sort)))

    sp = sub.add_parser("messages", help="GET msg/list")
    sp.set_defaults(func=lambda api, a: show(api.messages()))

    sp = sub.add_parser("faq", help="GET fqa/list")
    sp.set_defaults(func=lambda api, a: show(api.faq()))

    sp = sub.add_parser("unit-update", help="POST unit/update for a MAC")
    sp.add_argument("--mac", required=True)
    sp.set_defaults(func=lambda api, a: show(api.unit_update(a.mac)))

    sp = sub.add_parser("logout", help="POST user/logout (doubles as delete-account)")
    sp.add_argument("--email")
    sp.add_argument("--name")
    sp.add_argument("--phone")
    sp.set_defaults(func=lambda api, a: show(api.logout(a.email, a.name, a.phone)))

    args = p.parse_args(argv)
    api = GogoApi(token=load_token(args.token), base=args.base)
    try:
        args.func(api, args)
    except ApiError as exc:
        print("error: %s" % exc, file=sys.stderr)
        return 1
    except requests.RequestException as exc:  # type: ignore[union-attr]
        print("network error: %s" % exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())


