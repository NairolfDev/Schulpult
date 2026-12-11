"""Only start a worker when there is a scheduled slot or queued request."""
from datetime import datetime
import fcntl
from pathlib import Path
import sqlite3
import subprocess
from zoneinfo import ZoneInfo

state = Path("/opt/stacks/schulpult-light/state")
if not (state/"sync.sqlite3").exists():
    raise SystemExit(0)
with (state/"deploy.lock").open("a") as lock:
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        raise SystemExit(0)
    with sqlite3.connect(state/"sync.sqlite3", timeout=10) as conn:
        queued = conn.execute("SELECT 1 FROM jobs WHERE status='queued' LIMIT 1").fetchone()
        enabled = conn.execute("SELECT value FROM settings WHERE key='enabled'").fetchone()
        now = datetime.now(ZoneInfo("Europe/Vienna"))
        slot = now.strftime("%Y-%m-%d-%H")
        due = enabled and enabled[0] == "true" and 6 <= now.hour <= 20 and not conn.execute(
            "SELECT 1 FROM jobs WHERE slot=?", (slot,)).fetchone()
    if queued or due:
        subprocess.run(["docker","compose","run","--rm","--no-deps","-T","light","worker"], check=True,
                       cwd=state.parent)
