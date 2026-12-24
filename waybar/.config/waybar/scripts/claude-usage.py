#!/usr/bin/python3
"""Waybar module: Claude Code + Codex usage limits, activity-aware.

Data comes from the CodexBar CLI (https://github.com/steipete/CodexBar).
Results are cached (TTL below) so the module can refresh often without hammering
the endpoints; --force (on-click) bypasses the cache.

The pill only "lights up" (ok/warn/crit color + glow) while an agent CLI is
running (claude / codex / omp / pi). Otherwise it shows the numbers dimmed
(class "idle"). Text = "<icon> <claude%>/<codex%>" remaining.
"""
from __future__ import annotations

import datetime as dt
import fcntl
import html
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

ICON = "󱜙"
TTL = 300  # seconds between real endpoint hits (Anthropic 429s below ~300s)
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME") or "~/.cache").expanduser()


# ---------------------------------------------------------------- helpers
def cache_path(name: str) -> Path:
    return CACHE_DIR / f"waybar-{name}.json"


FAIL_TTL = 120  # after a failed fetch, wait this long before retrying


def read_cache(name: str):
    """Return the stored cache dict {rows, ok, at, err} or None."""
    try:
        d = json.loads(cache_path(name).read_text())
        return d if isinstance(d, dict) and "at" in d else None
    except (OSError, ValueError):
        return None


def write_cache(name: str, rows, ok: bool, err: str = "") -> None:
    try:
        cache_path(name).write_text(json.dumps({"rows": rows, "ok": ok, "at": time.time(), "err": err}))
    except OSError:
        pass


def when(raw) -> dt.datetime | None:
    """Epoch seconds or ISO 8601 -> aware datetime."""
    try:
        if isinstance(raw, (int, float)):
            return dt.datetime.fromtimestamp(raw, dt.timezone.utc)
        return dt.datetime.fromisoformat(raw.replace("Z", "+00:00"))
    except (AttributeError, ValueError, OSError):
        return None


def is_future(raw) -> bool:
    t = when(raw)
    return t is not None and t > dt.datetime.now(dt.timezone.utc)


def until(raw) -> str:
    """'en 2d 3h', 'ya', or '' when unknown."""
    t = when(raw)
    if t is None:
        return ""
    m = int((t - dt.datetime.now(dt.timezone.utc)).total_seconds()) // 60
    if m < 0:
        return "ya"
    d, rem = divmod(m, 1440)
    h, m = divmod(rem, 60)
    if d:
        return f"en {d}d {h}h"
    return f"en {h}h {m}m" if h else f"en {m}m"


# ---------------------------------------------------------------- codexbar
def fetch(provider: str, source: str) -> tuple[list[dict] | None, str]:
    exe = shutil.which("codexbar", path=os.environ.get("PATH", "") + ":" + os.path.expanduser("~/.local/bin"))
    if not exe:
        return None, "codexbar no está instalado."
    try:
        # Provider errors exit non-zero but still print JSON with an "error" object.
        out = subprocess.run([exe, "usage", "--provider", provider, "--source", source,
                              "--format", "json", "--json-only"],
                             capture_output=True, text=True, timeout=30).stdout
        entry = json.loads(out)[0]
    except subprocess.TimeoutExpired:
        return None, "codexbar no respondió a tiempo."
    except (OSError, ValueError, LookupError):
        return None, "codexbar devolvió una respuesta no válida."
    if entry.get("error"):
        return None, entry["error"].get("message") or "Error de codexbar."

    usage, pace = entry.get("usage") or {}, entry.get("pace") or {}
    windows = [(None, usage.get(k), pace.get(k)) for k in ("primary", "secondary", "tertiary")]
    windows += [(x.get("title"), x.get("window"), None)
                for x in usage.get("extraRateWindows") or [] if x.get("usageKnown", True)]
    rows: list[dict] = []
    for title, w, p in windows:
        if not w or w.get("usedPercent") is None or w.get("isSyntheticPlaceholder"):
            continue
        mins = w.get("windowMinutes") or 0
        label = title or w.get("title") or (
            "Semana (7d)" if mins == 10080 else f"Sesión ({mins // 60}h)" if mins else "Límite")
        runs_out = p and not p.get("willLastToReset") and p.get("etaSeconds")
        rows.append({"label": label, "used": min(100.0, w["usedPercent"]), "resetsAt": w.get("resetsAt"),
                     "emptyAt": time.time() + runs_out if runs_out else None})
    return (rows, "") if rows else (None, "Sin límites disponibles.")


# ---------------------------------------------------------------- activity
def active_agents() -> list[str]:
    """Which agent CLIs are running right now (excludes our own codex probe)."""
    try:
        out = subprocess.run(["ps", "-eo", "comm=,args="], capture_output=True, text=True, timeout=3).stdout
    except (OSError, subprocess.SubprocessError):
        return []
    active = set()
    for line in out.splitlines():
        comm, _, args = line.strip().partition(" ")
        if comm in ("claude", "omp", "pi"):
            active.add("Claude Code" if comm == "claude" else comm)
        # codex is a node script; match its path but not the app-server we spawn
        if "codex" in args and "codex" in comm.lower() and "app-server" not in args:
            active.add("Codex")
        elif comm == "node" and "codex.js" in args and "app-server" not in args:
            active.add("Codex")
    return sorted(active)


# ---------------------------------------------------------------- render
def get(provider: str, source: str, force: bool) -> tuple[list[dict] | None, str, bool]:
    """Return (rows, err, stale).

    Cache successes for TTL; back off failures for FAIL_TTL so a rate-limited
    endpoint is not re-hit on every 10s tick (that is what kept Claude 429ing).
    One exclusive lock across the 5 bars means a single process fetches per
    window; the rest read the cache it wrote.
    """
    name = f"codexbar-{provider}"

    def decide(c):
        if c is None:
            return None
        age = time.time() - c["at"]
        if c["ok"] and c.get("rows") and age < TTL:
            return c["rows"], "", False
        if not c["ok"] and age < FAIL_TTL:                       # backoff window
            return c.get("rows"), c.get("err", ""), bool(c.get("rows"))
        return None

    cache = read_cache(name)
    if not force:
        hit = decide(cache)
        if hit is not None:
            return hit
    lock = cache_path(name).with_suffix(".lock")
    try:
        lf = lock.open("w")
    except OSError:
        lf = None
    try:
        if lf is not None:
            fcntl.flock(lf, fcntl.LOCK_EX)
            cache = read_cache(name)                             # another bar may have refreshed
            if not force:
                hit = decide(cache)
                if hit is not None:
                    return hit
        rows, err = fetch(provider, source)
        if rows:
            write_cache(name, rows, ok=True)
            return rows, "", False
        # keep last-good rows only until their window resets; after that they are wrong
        last = [r for r in (cache or {}).get("rows") or [] if is_future(r["resetsAt"])] or None
        write_cache(name, last, ok=False, err=err)               # records attempt -> backoff
        return last, err, bool(last)
    finally:
        if lf is not None:
            fcntl.flock(lf, fcntl.LOCK_UN)
            lf.close()


def current_left(rows) -> int | None:
    return round(100 - rows[0]["used"]) if rows else None


def main() -> None:
    force = "--force" in sys.argv
    # explicit sources: "auto" may read browser cookies
    c_rows, c_err, c_stale = get("claude", "oauth", force)
    x_rows, x_err, x_stale = get("codex", "cli", force)
    active = active_agents()

    c_left, x_left = current_left(c_rows), current_left(x_rows)
    fmt = lambda v: f"{v}%" if v is not None else "–"
    text = f"{ICON} {fmt(c_left)}/{fmt(x_left)}"

    lefts = [v for v in (c_left, x_left) if v is not None]
    if not lefts:  # nothing worked at all
        emit(f"{ICON} ✕", html.escape("\n".join(x for x in (c_err, x_err) if x)) or "Uso no disponible.", "error", 0)
    worst = min(lefts)  # tightest remaining across both agents

    if active:
        cls = "crit" if worst <= 15 else "warn" if worst <= 40 else "ok"
    else:
        cls = "idle"  # not in use -> dim, no glow

    stale = c_stale or x_stale
    tip = [f"<b>Uso de agentes IA</b>{'  ⏸ (cache)' if stale else ''}"]
    for name, rows, err in (("Claude Code", c_rows, c_err), ("Codex", x_rows, x_err)):
        tip.append(f"\n<b>{name}</b>" + (f"  <i>{html.escape(err)}</i>" if err else ""))
        for r in (rows or []):
            filled = round(r["used"] / 10)
            bar = "▰" * filled + "▱" * (10 - filled)
            reset, empty = until(r["resetsAt"]), until(r["emptyAt"])
            tip.append(f"{html.escape(r['label']):<14} {bar} {round(100 - r['used'])}% libre"
                       + (f"  ·  resetea {reset}" if reset else "")
                       + (f"  ·  a este ritmo se agota {empty}" if empty else ""))
    tip.append("\n" + (f"⚡ En uso: {', '.join(active)}" if active else "⏹ Sin sesión activa"))
    emit(text + (" ⏸" if stale else ""), "\n".join(tip), cls, worst)


def emit(text: str, tooltip: str, cls: str, pct: int) -> None:
    print(json.dumps({"text": text, "tooltip": tooltip, "class": cls, "percentage": pct}))
    raise SystemExit(0)


if __name__ == "__main__":
    main()
