#!/usr/bin/env python3
"""Emit display data for Widgets. Only the personal collector is reachable over SSH."""

import argparse
import datetime as dt
import json
import math
import os
from pathlib import Path
import subprocess
import time


REMOTE = ("chatgpt", "antigravity", "ollama", "openai_api", "google_api")


def number(value):
    return value if type(value) in (float, int) and math.isfinite(value) else None


def percent(value):
    value = number(value)
    return value if value is not None and 0 <= value <= 100 else None


def milliseconds(value):
    if isinstance(value, str):
        try:
            stamp = dt.datetime.fromisoformat(value)
            if stamp.tzinfo:
                return int(stamp.timestamp() * 1000)
        except (ValueError, OverflowError, OSError):
            pass
    return None


def claude_account(data):
    account = data.get("oauthAccount") or {}
    if account.get("organizationType") == "claude_team":
        return account.get("accountUuid")
    return None


def request_claude_usage(home):
    """Ask the installed CLI to refresh its own cache without starting a model turn."""
    env = {key: os.environ[key] for key in ("PATH", "LANG", "XDG_RUNTIME_DIR", "DBUS_SESSION_BUS_ADDRESS")
           if key in os.environ}
    env.update(HOME=str(home), DISABLE_AUTOUPDATER="1")
    command = [str(home / ".local/bin/claude"), "-p", "--safe-mode", "--no-session-persistence",
               "--strict-mcp-config", "--tools", "", "--verbose",
               "--input-format", "stream-json", "--output-format", "stream-json"]
    request = {"type": "control_request", "request_id": "usage",
               "request": {"subtype": "get_usage", "skip_behaviors": True}}
    # The control response contains more than the two quotas. Discard it and
    # use only the account-checked cache and its actual fetch timestamp.
    subprocess.run(command, cwd=home, env=env, input=json.dumps(request) + "\n", text=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=15)


def claude_usage(path, refresh=False):
    data = json.loads(path.read_bytes())
    account = claude_account(data)
    if not account:
        return None
    if refresh:
        request_claude_usage(path.parent)
        data = json.loads(path.read_bytes())
        if claude_account(data) != account:
            return None
    cache = data.get("cachedUsageUtilization") or {}
    checked = number(cache.get("fetchedAtMs"))
    if (cache.get("accountUuid") != account
            or not checked or not 0 < checked <= time.time() * 1000 + 60000):
        return None
    windows = []
    for key, label in (("five_hour", "5 hours"), ("seven_day", "Weekly")):
        quota = (cache.get("utilization") or {}).get(key)
        if not isinstance(quota, dict):
            continue
        used = percent(quota.get("utilization"))
        reset = milliseconds(quota.get("resets_at"))
        if used is not None and (reset or (used == 0 and not quota.get("resets_at"))):
            windows.append({"label": label, "percent": 100 - used, "reset": reset})
    return {"checked": checked, "windows": windows} if windows else None


def remote_usage(snapshot):
    providers = {}
    for row in snapshot["providers"]:
        name = row["id"]
        if name not in REMOTE:
            continue
        windows = []
        for account in row.get("accounts", []):
            for quota in account.get("windows", []):
                parts = [quota.get("label"), quota.get("window")]
                label = " · ".join(dict.fromkeys(part for part in parts if isinstance(part, str) and part))
                window = {"label": label.replace("Claude & GPT (shared)", "Claude & GPT").replace("5 Hour", "5h"),
                          "percent": percent(quota.get("remaining_percent")),
                          "reset": milliseconds(quota.get("resets_at"))}
                if quota.get("unit") in ("usd", "eur"):
                    window.update(currency="$" if quota["unit"] == "usd" else "€",
                                  remaining=number(quota.get("remaining")), limit=number(quota.get("limit")),
                                  used=number(quota.get("used")), expires=milliseconds(quota.get("expires_at")),
                                  expiring=number(quota.get("expiring_remaining")))
                windows.append(window)
        providers[name] = {"checked": milliseconds(row.get("last_success")), "windows": windows,
                           "failed": row.get("status") != "ok"}
    return {"providers": providers, "checked": milliseconds(snapshot["checked_at"])}


def fetch(refresh):
    # No local data is passed to the server, including stdin.
    command = ["ssh", "-nT", "-oBatchMode=yes", "-oConnectTimeout=5", "private",
               "provider-usage", "collect" if refresh else "status"]
    output = subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True,
                            timeout=100 if refresh else 10, check=True)
    return remote_usage(json.loads(output.stdout))


def refresh_credits(openai_only=False):
    """Run only the workstation billing reader and discard all account metadata."""
    command = [str(Path.home() / ".local/bin/provider-api-credits"), "collect"]
    if openai_only:
        command.append("--openai-only")
    output = subprocess.run([*command, "--upload"], stdin=subprocess.DEVNULL, capture_output=True,
                            timeout=210, check=True)
    rows = json.loads(output.stdout)["data"]["providers"]
    valid = []
    for name in ("openai_api", "google_api"):
        row = rows.get(name, {})
        if row.get("status") == "ok" and row.get("accounts"):
            valid.append(dict(row, id=name, last_success=row["accounts"][0].get("checked_at")))
    result = remote_usage({"checked_at": None, "providers": valid})["providers"]
    return {name: row for name, row in result.items() if row["checked"] and row["windows"]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--refresh", action="store_true", help="Refresh personal server quotas")
    mode.add_argument("--refresh-claude", action="store_true", help="Request only Claude Code's local Team reading")
    mode.add_argument("--refresh-openai", action="store_true", help="Read OpenAI API credits in the signed-in browser")
    mode.add_argument("--refresh-credits", action="store_true", help="Read OpenAI and Gemini API credits together")
    args = parser.parse_args()
    errors = (OSError, ValueError, TypeError, KeyError, AttributeError, OverflowError, subprocess.SubprocessError)
    if args.refresh_openai or args.refresh_credits:
        try:
            credits = refresh_credits(args.refresh_openai)
        except errors:
            credits = {}
        print(json.dumps({"openai": credits.get("openai_api")} if args.refresh_openai else {"credits": credits}))
        return
    try:
        local = claude_usage(Path.home() / ".claude.json", refresh=args.refresh_claude)
    except errors:
        local = None
    print(json.dumps({"claude": local}), flush=True)
    if args.refresh_claude:
        return
    try:
        result = fetch(args.refresh)
    except errors:
        result = {"offline": True}
    print(json.dumps(result))


if __name__ == "__main__":
    main()
