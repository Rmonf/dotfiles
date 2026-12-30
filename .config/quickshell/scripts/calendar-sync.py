#!/usr/bin/env python3
"""
Lightweight multi-account Google Calendar API v3 sync helper for Quickshell.
Pure Python 3 standard library — zero external packages, zero background daemons.

Secrets and caches live untracked in ~/.local/state/quickshell/ (mode 0600):
  - google-calendar-auth.json  (OAuth client credentials + per-account refresh/access tokens)
  - calendar-cache.json        (Normalized calendar list + expanded events)

Usage:
  calendar-sync.py --setup-client-file /path/to/client_secret.json
  calendar-sync.py --setup-client <CLIENT_ID> <CLIENT_SECRET>
  calendar-sync.py --add-account          (alias: --auth, --reauth)
  calendar-sync.py --list-accounts
  calendar-sync.py --remove-account <EMAIL>
  calendar-sync.py --sync [--start YYYY-MM-DD] [--end YYYY-MM-DD]
  calendar-sync.py --create-event --account EMAIL --calendar-id ID --title TEXT --date YYYY-MM-DD [--all-day | --start-time HH:MM --end-time HH:MM] [--color-id 1..11] [--event-id ID]
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import contextlib
import datetime as dt
import fcntl
import hashlib
import html
import http.server
import json
import os
import re
import secrets
import stat
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Callable
from pathlib import Path
from typing import Any

AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_URL = "https://oauth2.googleapis.com/token"
USERINFO_URL = "https://www.googleapis.com/oauth2/v2/userinfo"
CALENDAR_API = "https://www.googleapis.com/calendar/v3"
SCOPES = " ".join([
    "https://www.googleapis.com/auth/calendar.readonly",
    "https://www.googleapis.com/auth/calendar.events",
    "https://www.googleapis.com/auth/userinfo.email",
])

HTTP_TIMEOUT = 12

# Google Calendar modern Web/Mobile event palette (colorId "1".."11")
EVENT_COLORS: dict[str, str] = {
    "1": "#7986cb",   # Lavender
    "2": "#33b679",   # Sage
    "3": "#8e24aa",   # Grape
    "4": "#e67c73",   # Flamingo
    "5": "#f6bf26",   # Banana
    "6": "#f4511e",   # Tangerine
    "7": "#039be5",   # Peacock
    "8": "#616161",   # Graphite
    "9": "#3f51b5",   # Blueberry
    "10": "#0b8043",  # Basil
    "11": "#d50000",  # Tomato
}


def state_dir() -> Path:
    base = os.environ.get("XDG_STATE_HOME") or str(Path.home() / ".local" / "state")
    return Path(base) / "quickshell"


def auth_path() -> Path:
    return state_dir() / "google-calendar-auth.json"


def cache_path() -> Path:
    return state_dir() / "calendar-cache.json"


def atomic_write_json(path: Path, payload: Any, mode: int = 0o600) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        os.chmod(fd, mode)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp_name, path)
        os.chmod(path, mode)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


class AuthUnreadableError(RuntimeError):
    """The auth file exists but cannot be read (not the same as "not set up yet")."""


class HttpError(RuntimeError):
    def __init__(self, code: int, detail: str = "", reason: str = "") -> None:
        super().__init__(f"HTTP {code}" + (f": {detail}" if detail else ""))
        self.code = code
        self.detail = detail
        self.reason = reason


class ReauthNeededError(RuntimeError):
    """Google no longer accepts this account's saved sign-in."""


def load_auth(strict: bool = False) -> dict[str, Any]:
    p = auth_path()
    if not p.exists():
        return {"client_id": "", "client_secret": "", "accounts": []}
    try:
        with p.open("r", encoding="utf-8") as f:
            data = json.load(f)
        if not isinstance(data, dict):
            raise ValueError("not a JSON object")
        data.setdefault("client_id", "")
        data.setdefault("client_secret", "")
        if not isinstance(data.get("accounts"), list):
            data["accounts"] = []
        return data
    except Exception as e:
        if strict:
            raise AuthUnreadableError(f"Cannot read {p.name}") from e
        return {"client_id": "", "client_secret": "", "accounts": []}


def load_cache() -> dict[str, Any]:
    """Last saved payload, or {} when there is none worth keeping."""
    try:
        with cache_path().open("r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        return {}
    if not isinstance(data, dict):
        return {}
    for key in ("accounts", "calendars", "events"):
        items = data.get(key)
        data[key] = [x for x in items if isinstance(x, dict)] if isinstance(items, list) else []
    return data


@contextlib.contextmanager
def file_lock(path: Path):
    """Held only while reading + rewriting path, never during network calls.

    The gcal skill takes this same lock file (.<name>.lock) for the auth file.
    """
    path.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(path.with_name(f".{path.name}.lock"), os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        os.close(fd)


def update_auth(change: Callable[[dict[str, Any]], bool], strict: bool = True) -> None:
    """Apply change() to the auth file as it is now, not as it was when this run started."""
    with file_lock(auth_path()):
        auth = load_auth(strict=strict)
        if change(auth):
            atomic_write_json(auth_path(), auth, mode=0o600)


def find_account(auth: dict[str, Any], email: str) -> dict[str, Any] | None:
    target = email.strip().lower()
    return next(
        (a for a in auth["accounts"] if isinstance(a, dict) and str(a.get("email") or "").strip().lower() == target),
        None,
    )


def http_json(url: str, *, method: str = "GET", **kwargs: Any) -> dict[str, Any]:
    """One request; reads get a single retry when Google is busy or failing."""
    try:
        return http_json_once(url, method=method, **kwargs)
    except HttpError as e:
        busy = e.code == 429 or e.code >= 500 or (e.code == 403 and "rate limit" in e.detail.lower())
        if method != "GET" or not busy:
            raise
    time.sleep(1 + secrets.randbelow(500) / 1000)
    return http_json_once(url, method=method, **kwargs)


def http_json_once(
    url: str,
    *,
    method: str = "GET",
    headers: dict[str, str] | None = None,
    form_data: dict[str, str] | None = None,
    json_body: dict[str, Any] | None = None,
) -> dict[str, Any]:
    req_headers = {"Accept": "application/json"}
    if headers:
        req_headers.update(headers)
    body = None
    if json_body is not None:
        body = json.dumps(json_body).encode("utf-8")
        req_headers["Content-Type"] = "application/json; charset=utf-8"
    elif form_data is not None:
        body = urllib.parse.urlencode(form_data).encode("utf-8")
        req_headers["Content-Type"] = "application/x-www-form-urlencoded"
    req = urllib.request.Request(url, data=body, headers=req_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT) as resp:
            raw = resp.read().decode("utf-8")
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        detail = ""
        reason = ""
        try:
            err_body = e.read().decode("utf-8", errors="replace")
            parsed = json.loads(err_body)
            if isinstance(parsed, dict):
                if isinstance(parsed.get("error"), dict):
                    detail = parsed["error"].get("message", "")
                else:
                    reason = str(parsed.get("error") or "")
                    detail = str(parsed.get("error_description") or reason)
        except Exception:
            pass
        raise HttpError(e.code, detail, reason) from e
    except urllib.error.URLError as e:
        raise RuntimeError(f"Network error: {e.reason}") from e


def default_window() -> tuple[dt.date, dt.date]:
    today = dt.date.today()
    # First day of previous month
    first_this = today.replace(day=1)
    prev_month_last = first_this - dt.timedelta(days=1)
    start = prev_month_last.replace(day=1)
    # Last day of (current month + 2) -> covers 4 full months
    year = today.year
    month = today.month + 3
    while month > 12:
        month -= 12
        year += 1
    end = dt.date(year, month, 1) - dt.timedelta(days=1)
    return start, end


def local_datetime(day: dt.date, hh: int = 0, mm: int = 0, ss: int = 0) -> dt.datetime:
    """Local wall-clock time with the UTC offset in force on that day (not today's)."""
    return dt.datetime(day.year, day.month, day.day, hh, mm, ss).astimezone()


def parse_date(s: str) -> dt.date:
    return dt.date.fromisoformat(s.strip()[:10])


def clean_description(raw: str) -> str:
    if not raw:
        return ""
    text = re.sub(r"<\s*br\s*/?\s*>", "\n", raw, flags=re.IGNORECASE)
    text = re.sub(r"</\s*(p|div|li)\s*>", "\n", text, flags=re.IGNORECASE)
    text = re.sub(r"<[^>]+>", "", text)
    text = html.unescape(text)
    lines = [ln.strip() for ln in text.splitlines()]
    cleaned = "\n".join(ln for ln in lines if ln)
    if len(cleaned) > 360:
        cleaned = cleaned[:357].rstrip() + "…"
    return cleaned


def extract_meet_link(ev: dict[str, Any]) -> str:
    if ev.get("hangoutLink"):
        return str(ev["hangoutLink"])
    conf = ev.get("conferenceData")
    if isinstance(conf, dict):
        for ep in conf.get("entryPoints", []) or []:
            if isinstance(ep, dict) and ep.get("entryPointType") == "video" and ep.get("uri"):
                return str(ep["uri"])
    return ""


def parse_rfc3339(val: str) -> dt.datetime:
    if val.endswith("Z"):
        val = val[:-1] + "+00:00"
    return dt.datetime.fromisoformat(val).astimezone()


def normalize_event(
    ev: dict[str, Any],
    account_email: str,
    cal_key: str,
    cal_name: str,
    cal_color: str,
) -> dict[str, Any] | None:
    if ev.get("status") == "cancelled":
        return None
    start_obj = ev.get("start") or {}
    end_obj = ev.get("end") or {}

    all_day = "date" in start_obj and "dateTime" not in start_obj
    if all_day:
        start_d = parse_date(start_obj["date"])
        raw_end_d = parse_date(end_obj.get("date") or start_obj["date"])
        # Google Calendar all-day end.date is exclusive
        end_d = raw_end_d - dt.timedelta(days=1) if raw_end_d > start_d else start_d
        start_dt = local_datetime(start_d)
        end_dt = local_datetime(end_d, 23, 59, 59)
        start_time = ""
        end_time = ""
    elif "dateTime" in start_obj:
        start_dt = parse_rfc3339(start_obj["dateTime"])
        end_dt = parse_rfc3339(end_obj.get("dateTime") or start_obj["dateTime"])
        start_d = start_dt.date()
        # If timed event ends at exact midnight 00:00 of the next day, keep endDate on start day
        if end_dt > start_dt and end_dt.hour == 0 and end_dt.minute == 0 and end_dt.second == 0:
            end_d = (end_dt - dt.timedelta(seconds=1)).date()
        else:
            end_d = max(start_d, end_dt.date())
        start_time = start_dt.strftime("%H:%M")
        end_time = end_dt.strftime("%H:%M")
    else:
        return None

    ev_id = str(ev.get("id") or secrets.token_hex(6))
    color_id = str(ev.get("colorId") or "").strip()
    ev_color = EVENT_COLORS.get(color_id, cal_color)
    return {
        "id": f"{cal_key}::{ev_id}",
        "calendarKey": cal_key,
        "account": account_email,
        "calendarName": cal_name,
        "color": ev_color,
        "colorId": color_id,
        "title": str(ev.get("summary") or "(No title)").strip() or "(No title)",
        "allDay": all_day,
        "startDate": start_d.isoformat(),
        "endDate": end_d.isoformat(),
        "startTime": start_time,
        "endTime": end_time,
        "startEpoch": int(start_dt.timestamp()),
        "endEpoch": int(end_dt.timestamp()),
        "location": str(ev.get("location") or "").strip(),
        "description": clean_description(str(ev.get("description") or "")),
        "htmlLink": str(ev.get("htmlLink") or ""),
        "meetLink": extract_meet_link(ev),
    }


def ensure_access_token(
    client_id: str,
    client_secret: str,
    account: dict[str, Any],
    force: bool = False,
) -> str:
    """Valid access token for account; a refreshed one is saved to the auth file."""
    now = int(time.time())
    token = str(account.get("access_token") or "")
    expires_at = int(account.get("expires_at") or 0)
    if token and expires_at > now + 120 and not force:
        return token

    refresh_token = str(account.get("refresh_token") or "")
    if not refresh_token:
        raise RuntimeError("Missing refresh token — re-run --add-account")

    try:
        data = http_json(
            TOKEN_URL,
            method="POST",
            form_data={
                "client_id": client_id,
                "client_secret": client_secret,
                "refresh_token": refresh_token,
                "grant_type": "refresh_token",
            },
        )
    except HttpError as e:
        if e.reason == "invalid_grant":
            raise ReauthNeededError("Sign-in expired — run `calendar-sync.py --reauth`") from e
        raise
    new_token = str(data.get("access_token") or "")
    if not new_token:
        raise RuntimeError("Token refresh returned no access_token")
    new_fields = {"access_token": new_token, "expires_at": now + int(data.get("expires_in") or 3600)}
    account.update(new_fields)

    def save(auth: dict[str, Any]) -> bool:
        saved = find_account(auth, str(account.get("email") or ""))
        # Removed or signed in again meanwhile: this token no longer belongs there
        if saved is None or saved.get("refresh_token") != refresh_token:
            return False
        saved.update(new_fields)
        return True

    with contextlib.suppress(AuthUnreadableError, OSError):  # The token still works for this run
        update_auth(save)
    return new_token


def with_access_token(
    client_id: str,
    client_secret: str,
    account: dict[str, Any],
    request: Callable[[str], Any],
) -> Any:
    """request(token), repeated once with a new token if Google rejects the saved one."""
    try:
        return request(ensure_access_token(client_id, client_secret, account))
    except HttpError as e:
        if e.code != 401 or e.reason:  # A reason means the token endpoint itself answered
            raise
    try:
        return request(ensure_access_token(client_id, client_secret, account, force=True))
    except HttpError as e:
        if e.code == 401 and not e.reason:
            raise ReauthNeededError("Sign-in rejected — run `calendar-sync.py --reauth`") from e
        raise


def fetch_calendar_list(access_token: str) -> list[dict[str, Any]]:
    headers = {"Authorization": f"Bearer {access_token}"}
    items: list[dict[str, Any]] = []
    page_token = ""
    while True:
        params = {"minAccessRole": "freeBusyReader", "showHidden": "false"}
        if page_token:
            params["pageToken"] = page_token
        url = f"{CALENDAR_API}/users/me/calendarList?{urllib.parse.urlencode(params)}"
        data = http_json(url, headers=headers)
        for item in data.get("items", []) or []:
            if isinstance(item, dict) and not item.get("deleted") and not item.get("hidden"):
                items.append(item)
        page_token = str(data.get("nextPageToken") or "")
        if not page_token:
            break
    return items


def fetch_calendar_events(
    access_token: str,
    account_email: str,
    cal: dict[str, Any],
    time_min: str,
    time_max: str,
) -> list[dict[str, Any]]:
    headers = {"Authorization": f"Bearer {access_token}"}
    cal_id = str(cal.get("id") or "")
    cal_key = f"{account_email}::{cal_id}"
    cal_name = str(cal.get("summaryOverride") or cal.get("summary") or cal_id)
    cal_color = str(cal.get("backgroundColor") or "#4285f4")
    encoded_id = urllib.parse.quote(cal_id, safe="")

    results: list[dict[str, Any]] = []
    page_token = ""
    while True:
        params = {
            "singleEvents": "true",
            "orderBy": "startTime",
            "timeMin": time_min,
            "timeMax": time_max,
            "maxResults": "2500",
        }
        if page_token:
            params["pageToken"] = page_token
        url = f"{CALENDAR_API}/calendars/{encoded_id}/events?{urllib.parse.urlencode(params)}"
        data = http_json(url, headers=headers)
        for ev in data.get("items", []) or []:
            if isinstance(ev, dict):
                norm = normalize_event(ev, account_email, cal_key, cal_name, cal_color)
                if norm is not None:
                    results.append(norm)
        page_token = str(data.get("nextPageToken") or "")
        if not page_token:
            break
    return results


def calendar_is_gone(e: Exception) -> bool:
    """True when Google refuses this calendar for good, so there is nothing to retry or keep."""
    if not isinstance(e, HttpError):
        return False
    if e.code == 403:
        detail = e.detail.lower()
        return not any(word in detail for word in ("limit", "quota"))
    return e.code in (404, 410)


def sync_account(
    client_id: str,
    client_secret: str,
    account: dict[str, Any],
    time_min: str,
    time_max: str,
) -> dict[str, Any]:
    email = str(account.get("email") or "account")
    try:
        raw_cals = with_access_token(client_id, client_secret, account, fetch_calendar_list)
        token = str(account["access_token"])
        calendars: list[dict[str, Any]] = []
        for cal in raw_cals:
            cal_id = str(cal.get("id") or "")
            if not cal_id:
                continue
            access_role = str(cal.get("accessRole") or "")
            calendars.append({
                "key": f"{email}::{cal_id}",
                "id": cal_id,
                "account": email,
                "name": str(cal.get("summaryOverride") or cal.get("summary") or cal_id),
                "color": str(cal.get("backgroundColor") or "#4285f4"),
                "primary": bool(cal.get("primary", False)),
                "selected": bool(cal.get("selected", True)),
                "writable": access_role in ("owner", "writer"),
            })

        events: list[dict[str, Any]] = []
        failed: dict[str, str] = {}
        if raw_cals:
            with concurrent.futures.ThreadPoolExecutor(max_workers=min(6, len(raw_cals))) as pool:
                futs = {
                    pool.submit(fetch_calendar_events, token, email, cal, time_min, time_max): info
                    for cal, info in zip((c for c in raw_cals if c.get("id")), calendars)
                }
                for fut in concurrent.futures.as_completed(futs):
                    try:
                        events.extend(fut.result())
                    except Exception as e:
                        # Skip an inaccessible subscribed calendar; report anything temporary
                        if not calendar_is_gone(e):
                            info = futs[fut]
                            failed[info["key"]] = f"{info['name']}: {e}"

        return {
            "email": email,
            "error": "",
            "reauth": False,
            "calendars": calendars,
            "events": events,
            "failed": failed,
        }
    except Exception as e:
        return {
            "email": email,
            "error": str(e),
            "reauth": isinstance(e, ReauthNeededError),
            "calendars": [],
            "events": [],
            "failed": {},
        }


def save_cache(payload: dict[str, Any], prev: dict[str, Any], started_at: float) -> dict[str, Any]:
    """Write payload unless a sync that began later already saved. Call under file_lock(cache_path())."""
    try:
        prev_started = float(prev.get("startedAt") or 0)
    except (TypeError, ValueError):
        prev_started = 0.0
    if started_at < prev_started <= time.time():
        return prev
    payload["startedAt"] = started_at
    atomic_write_json(cache_path(), payload, mode=0o600)
    return payload


def run_sync(start_arg: str | None = None, end_arg: str | None = None, write_stdout: bool = True) -> int:
    started_at = time.time()

    start_d, end_d = default_window()
    if start_arg:
        start_d = parse_date(start_arg)
    if end_arg:
        end_d = parse_date(end_arg)
    if end_d < start_d:
        end_d = start_d + dt.timedelta(days=30)

    def finish(payload: dict[str, Any]) -> int:
        if write_stdout:
            print(json.dumps(payload, ensure_ascii=False))
        return 0

    now_iso = dt.datetime.now().astimezone().isoformat()
    try:
        auth = load_auth(strict=True)
    except AuthUnreadableError as e:
        with file_lock(cache_path()):
            prev = load_cache()
            payload = {
                "status": "error",
                "hasClient": bool(prev.get("hasClient", True)),
                "syncedAt": prev.get("syncedAt") or "",
                "rangeStart": prev.get("rangeStart") or start_d.isoformat(),
                "rangeEnd": prev.get("rangeEnd") or end_d.isoformat(),
                "accounts": prev.get("accounts", []),
                "calendars": prev.get("calendars", []),
                "events": prev.get("events", []),
                "errors": [str(e)],
            }
            return finish(save_cache(payload, prev, started_at))

    client_id = str(auth.get("client_id") or "").strip()
    client_secret = str(auth.get("client_secret") or "").strip()
    accounts = [a for a in auth.get("accounts", []) if isinstance(a, dict) and a.get("refresh_token")]

    if not client_id or not client_secret or not accounts:
        payload = {
            "status": "needs_setup",
            "hasClient": bool(client_id and client_secret),
            "syncedAt": now_iso,
            "rangeStart": start_d.isoformat(),
            "rangeEnd": end_d.isoformat(),
            "accounts": [],
            "calendars": [],
            "events": [],
            "errors": [],
        }
        with file_lock(cache_path()):
            return finish(save_cache(payload, load_cache(), started_at))

    time_min = local_datetime(start_d).isoformat()
    time_max = local_datetime(end_d, 23, 59, 59).isoformat()

    with concurrent.futures.ThreadPoolExecutor(max_workers=min(4, len(accounts))) as pool:
        futs = [
            pool.submit(sync_account, client_id, client_secret, acc, time_min, time_max)
            for acc in accounts
        ]
        results = [f.result() for f in futs]

    with file_lock(cache_path()):
        prev = load_cache()
        payload = merge_results(results, prev, start_d.isoformat(), end_d.isoformat())
        return finish(save_cache(payload, prev, started_at))


def merge_results(
    results: list[dict[str, Any]],
    prev: dict[str, Any],
    range_start: str,
    range_end: str,
) -> dict[str, Any]:
    """Build the cache payload, reusing the last known data of whatever could not be fetched."""
    all_failed = all(res["error"] for res in results)
    synced_at = dt.datetime.now().astimezone().isoformat()
    if all_failed:
        # Nothing new arrived: the old data still describes the old range and time
        synced_at = ""
        if prev.get("rangeStart") and prev.get("rangeEnd") and prev.get("status") != "needs_setup":
            range_start = str(prev["rangeStart"])
            range_end = str(prev["rangeEnd"])
            synced_at = str(prev.get("syncedAt") or "")

    all_accounts: list[dict[str, Any]] = []
    all_calendars: list[dict[str, Any]] = []
    all_events: list[dict[str, Any]] = []
    errors: list[str] = []

    def in_range(ev: dict[str, Any]) -> bool:
        first = str(ev.get("startDate") or "")
        last = str(ev.get("endDate") or first)
        return first <= range_end and last >= range_start

    for res in results:
        email = res["email"]
        all_accounts.append({"email": email, "error": res["error"]})
        if res["error"]:
            errors.append(f"Reconnect account {email}: {res['error']}" if res["reauth"] else f"{email}: {res['error']}")
            all_calendars.extend(c for c in prev.get("calendars", []) if c.get("account") == email)
            all_events.extend(e for e in prev.get("events", []) if e.get("account") == email and in_range(e))
            continue
        errors.extend(f"{email}: {msg}" for msg in res["failed"].values())
        all_calendars.extend(res["calendars"])
        all_events.extend(res["events"])
        all_events.extend(e for e in prev.get("events", []) if e.get("calendarKey") in res["failed"] and in_range(e))

    # Sort calendars: preserve account-added order, primary first per account, then alphabetical
    account_rank = {res["email"].lower(): idx for idx, res in enumerate(results)}
    all_calendars.sort(key=lambda c: (
        account_rank.get(str(c.get("account") or "").lower(), len(results)),
        0 if c.get("primary") else 1,
        str(c.get("name") or "").lower(),
    ))
    # Sort events: chronological, all-day first on same day
    all_events.sort(key=lambda e: (
        str(e.get("startDate") or ""),
        0 if e.get("allDay") else 1,
        e.get("startEpoch") or 0,
        str(e.get("title") or "").lower(),
    ))

    return {
        "status": "error" if all_failed else ("partial" if errors else "ok"),
        "hasClient": True,
        "syncedAt": synced_at,
        "rangeStart": range_start,
        "rangeEnd": range_end,
        "accounts": all_accounts,
        "calendars": all_calendars,
        "events": all_events,
        "errors": errors,
    }


def cmd_setup_client(client_id: str, client_secret: str) -> int:
    def change(auth: dict[str, Any]) -> bool:
        auth["client_id"] = client_id.strip()
        auth["client_secret"] = client_secret.strip()
        return True

    update_auth(change, strict=False)
    print(f"Saved OAuth client credentials to {auth_path()} (mode 0600).")
    print("Next step: run `calendar-sync.py --add-account` for each Google account.")
    return 0


def cmd_setup_client_file(json_path: str) -> int:
    p = Path(json_path).expanduser()
    if not p.exists():
        print(f"Error: file not found: {p}", file=sys.stderr)
        return 1
    with p.open("r", encoding="utf-8") as f:
        raw = json.load(f)
    block = raw.get("installed") or raw.get("web") or raw
    cid = str(block.get("client_id") or "").strip()
    csec = str(block.get("client_secret") or "").strip()
    if not cid or not csec:
        print("Error: JSON does not contain installed.client_id / client_secret.", file=sys.stderr)
        return 1
    return cmd_setup_client(cid, csec)


def cmd_add_account() -> int:
    auth = load_auth()
    client_id = str(auth.get("client_id") or "").strip()
    client_secret = str(auth.get("client_secret") or "").strip()
    if not client_id or not client_secret:
        print("No Google OAuth Desktop client configured yet.", file=sys.stderr)
        print("Run one of these first:", file=sys.stderr)
        print("  calendar-sync.py --setup-client-file ~/Downloads/client_secret_*.json", file=sys.stderr)
        print("  calendar-sync.py --setup-client <CLIENT_ID> <CLIENT_SECRET>", file=sys.stderr)
        return 1

    oauth_state = secrets.token_urlsafe(24)
    code_verifier = secrets.token_urlsafe(48)
    code_challenge = (
        base64.urlsafe_b64encode(hashlib.sha256(code_verifier.encode("ascii")).digest())
        .decode("ascii")
        .rstrip("=")
    )

    callback_result: dict[str, str] = {}

    class CallbackHandler(http.server.BaseHTTPRequestHandler):
        timeout = 2  # Browsers open spare connections that never send anything

        def do_GET(self) -> None:  # noqa: N802
            parsed = urllib.parse.urlparse(self.path)
            if parsed.path != "/callback":
                self.send_response(404)
                self.end_headers()
                return
            qs = urllib.parse.parse_qs(parsed.query)
            if "error" in qs:
                callback_result["error"] = qs["error"][0]
                msg = "Authorization cancelled or failed. You can close this tab."
            elif qs.get("state", [""])[0] != oauth_state:
                callback_result["error"] = "Invalid OAuth state"
                msg = "Invalid OAuth state. Please retry."
            elif "code" in qs:
                callback_result["code"] = qs["code"][0]
                msg = "Google Calendar connected! You can close this tab and return to your terminal."
            else:
                self.send_response(404)
                self.end_headers()
                return

            body = (
                "<!doctype html><html><body style='font-family:sans-serif;background:#11131c;"
                "color:#e1e1ef;display:flex;align-items:center;justify-content:center;height:100vh;margin:0'>"
                f"<div style='padding:24px 32px;border-radius:16px;background:#1d1f29'>{html.escape(msg)}</div>"
                "</body></html>"
            ).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
            return

    server = http.server.HTTPServer(("127.0.0.1", 0), CallbackHandler)
    port = server.server_address[1]
    redirect_uri = f"http://127.0.0.1:{port}/callback"

    params = {
        "client_id": client_id,
        "redirect_uri": redirect_uri,
        "response_type": "code",
        "scope": SCOPES,
        "access_type": "offline",
        "prompt": "consent select_account",
        "state": oauth_state,
        "code_challenge": code_challenge,
        "code_challenge_method": "S256",
    }
    url = f"{AUTH_URL}?{urllib.parse.urlencode(params)}"
    print("Opening Google sign-in in your browser…")
    print(f"If it does not open automatically, visit:\n  {url}\n")
    try:
        subprocess.Popen(
            ["xdg-open", url],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass

    server.timeout = 1.0
    deadline = time.monotonic() + 180.0
    while "code" not in callback_result and "error" not in callback_result:
        if time.monotonic() >= deadline:
            break
        server.handle_request()
    server.server_close()

    if "error" in callback_result:
        print(f"Authorization error: {callback_result['error']}", file=sys.stderr)
        return 1
    if "code" not in callback_result:
        print("Timed out waiting for browser authorization.", file=sys.stderr)
        return 1

    token_data = http_json(
        TOKEN_URL,
        method="POST",
        form_data={
            "client_id": client_id,
            "client_secret": client_secret,
            "code": callback_result["code"],
            "code_verifier": code_verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirect_uri,
        },
    )
    access_token = str(token_data.get("access_token") or "")
    refresh_token = str(token_data.get("refresh_token") or "")
    expires_in = int(token_data.get("expires_in") or 3600)

    if not access_token:
        print("Error: token exchange returned no access_token.", file=sys.stderr)
        return 1

    # Identify account email
    email = ""
    try:
        info = http_json(USERINFO_URL, headers={"Authorization": f"Bearer {access_token}"})
        email = str(info.get("email") or "").strip()
    except Exception:
        pass
    if not email:
        try:
            prim = http_json(
                f"{CALENDAR_API}/users/me/calendarList/primary",
                headers={"Authorization": f"Bearer {access_token}"},
            )
            email = str(prim.get("id") or "").strip()
        except Exception:
            pass

    saved = False

    def change(auth: dict[str, Any]) -> bool:
        nonlocal email, saved
        email = email or f"account-{len(auth['accounts']) + 1}"
        existing = find_account(auth, email)
        record = {
            "email": email,
            "refresh_token": refresh_token or str((existing or {}).get("refresh_token") or ""),
            "access_token": access_token,
            "expires_at": int(time.time()) + expires_in,
        }
        if not record["refresh_token"]:
            return False
        if existing:
            existing.update(record)
        else:
            auth["accounts"].append(record)
        saved = True
        return True

    try:
        update_auth(change)
    except AuthUnreadableError as e:
        print(f"Error: {e}", file=sys.stderr)
        return 1
    if not saved:
        print("Error: Google did not return a refresh_token. Try revoking previous access and retrying.", file=sys.stderr)
        return 1
    print(f"Connected Google account: {email}")
    print("Syncing calendars…")
    run_sync(write_stdout=False)
    print("Sync complete! Run `--add-account` again to connect another Google account.")
    return 0


def cmd_list_accounts() -> int:
    auth = load_auth()
    print(f"Auth file: {auth_path()}")
    print(f"OAuth client configured: {'yes' if auth.get('client_id') and auth.get('client_secret') else 'no'}")
    accounts = auth.get("accounts", [])
    if not accounts:
        print("Accounts: (none)")
    else:
        print(f"Accounts ({len(accounts)}):")
        for acc in accounts:
            print(f"  - {acc.get('email', 'unknown')}")
    return 0


def cmd_remove_account(email: str) -> int:
    removed = False

    def change(auth: dict[str, Any]) -> bool:
        nonlocal removed
        account = find_account(auth, email)
        if account is not None:
            auth["accounts"].remove(account)
            removed = True
        return removed

    try:
        update_auth(change)
    except AuthUnreadableError as e:
        print(f"Error: {e}", file=sys.stderr)
        return 1
    if not removed:
        print(f"Account not found: {email}", file=sys.stderr)
        return 1
    print(f"Removed account: {email}")
    run_sync(write_stdout=False)
    return 0


def parse_hhmm(val: str) -> tuple[int, int]:
    cleaned = val.strip()
    m = re.match(r"^(\d{1,2}):(\d{2})$", cleaned)
    if not m:
        raise ValueError(f"Invalid time '{val}' (expected HH:MM)")
    hh, mm = int(m.group(1)), int(m.group(2))
    if not (0 <= hh <= 23 and 0 <= mm <= 59):
        raise ValueError(f"Time out of range: '{val}'")
    return hh, mm


def cmd_create_event(
    account_email: str,
    calendar_id: str,
    title: str,
    date_str: str,
    all_day: bool,
    start_time: str,
    end_time: str,
    color_id: str,
    range_start: str | None = None,
    range_end: str | None = None,
    event_id: str = "",
) -> int:
    def emit_error(msg: str, code: int = 1, needs_reauth: bool = False) -> int:
        print(json.dumps({"status": "error", "error": msg, "needsReauth": needs_reauth}, ensure_ascii=False))
        return code

    title_clean = (title or "").strip()
    if not title_clean:
        return emit_error("Event title cannot be empty.")

    try:
        auth = load_auth(strict=True)
    except AuthUnreadableError as e:
        return emit_error(str(e))
    client_id = str(auth.get("client_id") or "").strip()
    client_secret = str(auth.get("client_secret") or "").strip()
    if not client_id or not client_secret:
        return emit_error("Google OAuth client is not configured.")

    account = find_account(auth, account_email)
    if account is None:
        return emit_error(f"Account not found: {account_email}")

    try:
        ev_date = parse_date(date_str)
    except Exception:
        return emit_error(f"Invalid date: {date_str}")

    event_body: dict[str, Any] = {"summary": title_clean}
    if all_day:
        event_body["start"] = {"date": ev_date.isoformat()}
        event_body["end"] = {"date": (ev_date + dt.timedelta(days=1)).isoformat()}
    else:
        try:
            sh, sm = parse_hhmm(start_time)
            eh, em = parse_hhmm(end_time)
        except ValueError as e:
            return emit_error(str(e))
        start_dt = local_datetime(ev_date, sh, sm)
        # An end before the start is on the next day; an equal one means one hour (below)
        overnight = (eh, em) < (sh, sm)
        end_dt = local_datetime(ev_date + dt.timedelta(days=1) if overnight else ev_date, eh, em)
        if end_dt <= start_dt:
            end_dt = start_dt + dt.timedelta(hours=1)
        event_body["start"] = {"dateTime": start_dt.isoformat()}
        event_body["end"] = {"dateTime": end_dt.isoformat()}

    cid = (color_id or "").strip()
    if cid in EVENT_COLORS:
        event_body["colorId"] = cid

    # Google's rule for client-made IDs: base32hex characters, 5 to 1024 of them
    ev_id = (event_id or "").strip()
    if ev_id and not re.fullmatch(r"[a-v0-9]{5,1024}", ev_id):
        return emit_error("Invalid event ID.")

    encoded_cal_id = urllib.parse.quote(calendar_id.strip(), safe="")
    url = f"{CALENDAR_API}/calendars/{encoded_cal_id}/events"

    def insert(token: str) -> None:
        headers = {"Authorization": f"Bearer {token}"}
        try:
            http_json(url, method="POST", headers=headers, json_body={**event_body, "id": ev_id} if ev_id else event_body)
        except HttpError as e:
            if e.code != 409 or not ev_id:
                raise
            # An earlier attempt was saved but its answer got lost: bring that event up to date
            http_json(f"{url}/{ev_id}", method="PUT", headers=headers, json_body={**event_body, "status": "confirmed"})

    try:
        with_access_token(client_id, client_secret, account, insert)
    except ReauthNeededError as e:
        return emit_error(f"Reconnect account {account['email']}: {e}", code=2, needs_reauth=True)
    except Exception as e:
        msg = str(e)
        lower = msg.lower()
        if "http 403" in lower and ("scope" in lower or "insufficient" in lower or "permission" in lower):
            return emit_error(
                "Write scope needed — run `calendar-sync.py --reauth` for this account",
                code=2,
                needs_reauth=True,
            )
        return emit_error(msg)

    return run_sync(range_start, range_end, write_stdout=True)


def main() -> int:
    parser = argparse.ArgumentParser(description="Multi-account Google Calendar sync helper for Quickshell")
    parser.add_argument("--setup-client-file", metavar="PATH", help="Import Desktop OAuth client JSON from Google Cloud Console")
    parser.add_argument("--setup-client", nargs=2, metavar=("CLIENT_ID", "CLIENT_SECRET"), help="Set Desktop OAuth client ID & secret")
    parser.add_argument("--add-account", "--auth", "--reauth", action="store_true", dest="add_account", help="Authorize and add/re-authorize a Google account")
    parser.add_argument("--list-accounts", action="store_true", help="List connected Google accounts")
    parser.add_argument("--remove-account", metavar="EMAIL", help="Disconnect a Google account")
    parser.add_argument("--sync", action="store_true", help="Fetch calendars/events, update cache, and print JSON")
    parser.add_argument("--start", metavar="YYYY-MM-DD", help="Range start date for --sync")
    parser.add_argument("--end", metavar="YYYY-MM-DD", help="Range end date for --sync")
    parser.add_argument("--create-event", action="store_true", help="Create a Google Calendar event and re-sync")
    parser.add_argument("--account", metavar="EMAIL", default="", help="Google account email for --create-event")
    parser.add_argument("--calendar-id", metavar="ID", default="", help="Target calendar ID for --create-event")
    parser.add_argument("--title", metavar="TEXT", default="", help="Event title for --create-event")
    parser.add_argument("--date", metavar="YYYY-MM-DD", default="", help="Event date for --create-event")
    parser.add_argument("--all-day", action="store_true", help="Create an all-day event")
    parser.add_argument("--start-time", metavar="HH:MM", default="09:00", help="Start time for timed event")
    parser.add_argument("--end-time", metavar="HH:MM", default="10:00", help="End time for timed event")
    parser.add_argument("--color-id", metavar="ID", default="", help="Optional Google event colorId (1..11)")
    parser.add_argument("--event-id", metavar="ID", default="", help="Optional unique ID (a-v, 0-9) that makes repeating --create-event safe")
    parser.add_argument("--range-start", metavar="YYYY-MM-DD", help="Sync range start after --create-event")
    parser.add_argument("--range-end", metavar="YYYY-MM-DD", help="Sync range end after --create-event")

    args = parser.parse_args()

    if args.setup_client_file:
        return cmd_setup_client_file(args.setup_client_file)
    if args.setup_client:
        return cmd_setup_client(args.setup_client[0], args.setup_client[1])
    if args.add_account:
        return cmd_add_account()
    if args.list_accounts:
        return cmd_list_accounts()
    if args.remove_account:
        return cmd_remove_account(args.remove_account)
    if args.create_event:
        return cmd_create_event(
            account_email=args.account,
            calendar_id=args.calendar_id,
            title=args.title,
            date_str=args.date,
            all_day=args.all_day,
            start_time=args.start_time,
            end_time=args.end_time,
            color_id=args.color_id,
            range_start=args.range_start,
            range_end=args.range_end,
            event_id=args.event_id,
        )
    if args.sync:
        return run_sync(args.start, args.end, write_stdout=True)

    parser.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
