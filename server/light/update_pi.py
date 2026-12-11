"""Install verified ARM64 release archives, retaining a recovery image and SQLite backup."""
from contextlib import closing
from hashlib import sha256
import fcntl
import json
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import tempfile
import time
from urllib.request import Request, urlopen

STACK = Path("/opt/stacks/schulpult-light")
STATE = STACK / "state"
DB = STATE / "sync.sqlite3"
ENV = STACK / ".env"
API = "https://api.github.com/repos/NairolfDev/Schulpult/releases?per_page=30"
ASSET = "schulpult-light-arm64.tar.gz"
TAG = re.compile(r"schulpult-light-v(\d+)\.(\d+)\.(\d+)")


def call(*args, **kwargs):
    return subprocess.check_output(args, cwd=STACK, text=True, timeout=90, **kwargs).strip()


def compose(*args):
    return call("docker", "compose", *args)


def atomic(path, content):
    temp = path.with_suffix(".new")
    temp.write_text(content)
    temp.replace(path)


def backup(path):
    with closing(sqlite3.connect(DB, timeout=10)) as original, closing(sqlite3.connect(path)) as copy:
        original.backup(copy)


def healthy():
    for _ in range(24):
        try:
            with urlopen("http://127.0.0.1:8790/health", timeout=2) as res:
                if res.status == 204:
                    return True
        except OSError:
            time.sleep(2)
    return False


def latest():
    with urlopen(Request(API, headers={"Accept":"application/vnd.github+json"}), timeout=15) as res:
        releases = json.load(res)
    choices = []
    for release in releases:
        match = TAG.fullmatch(release["tag_name"])
        if release["draft"] or release["prerelease"] or not match:
            continue
        assets = [a for a in release["assets"] if a["name"] == ASSET
                  and re.fullmatch(r"sha256:[0-9a-f]{64}", a.get("digest") or "")]
        if len(assets) == 1:
            choices.append((tuple(map(int,match.groups())),release["tag_name"],assets[0]))
    return max(choices, default=None)


def download(tag, asset, target):
    base = f"https://github.com/NairolfDev/Schulpult/releases/download/{tag}/{ASSET}"
    if asset["browser_download_url"] != base or asset["size"] > 400_000_000:
        raise RuntimeError("Unexpected Light image archive")
    digest = sha256()
    size = 0
    with urlopen(base, timeout=40) as res, target.open("wb") as file:
        while chunk := res.read(1024*1024):
            size += len(chunk)
            if size > asset["size"]:
                raise RuntimeError("Release archive exceeded expected size")
            digest.update(chunk)
            file.write(chunk)
    if size != asset["size"] or "sha256:"+digest.hexdigest() != asset["digest"]:
        raise RuntimeError("Release archive checksum mismatch")


def install():
    selected = latest()
    current = (STATE/"release").read_text().strip() if (STATE/"release").exists() else ""
    if not selected or (STATE/"failed-release").exists() and (STATE/"failed-release").read_text().strip() == selected[1]:
        return
    version, tag, asset = selected
    old_match = TAG.fullmatch(current)
    if old_match and tuple(map(int,old_match.groups())) >= version:
        return
    candidate = f"local/schulpult-light:{tag}"
    with tempfile.TemporaryDirectory(dir=STACK) as dirname:
        image = Path(dirname) / ASSET
        download(tag, asset, image)
        call("docker","load","-i",str(image))
        source = "local/schulpult-light:verified"
        if call("docker","image","inspect","--format","{{.Os}}/{{.Architecture}}",source) != "linux/arm64":
            raise RuntimeError("Release image is not ARM64")
        call("docker","tag",source,candidate)
    with (STATE/"deploy.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print("Sync busy. Update deferred.")
            return
        previous = ENV.read_text() if ENV.exists() else ""
        backup_path = STATE/"pre-update.sqlite3"
        compose("stop","light")
        try:
            backup(backup_path)
        except Exception:
            compose("up","-d","--no-deps","light")
            raise
        try:
            config = "\n".join(x for x in previous.splitlines() if not x.startswith("LIGHT_IMAGE="))
            atomic(ENV, config + f"\nLIGHT_IMAGE={candidate}\n")
            compose("up","-d","--no-deps","light")
            if not healthy():
                raise RuntimeError("Updated Light panel did not become healthy")
        except Exception:
            compose("stop","light")
            for suffix in ("-wal", "-shm"):
                Path(str(DB)+suffix).unlink(missing_ok=True)
            shutil.copyfile(backup_path,DB)
            atomic(ENV, previous)
            compose("up","-d","--no-deps","light")
            if not healthy():
                raise RuntimeError("Light rollout and rollback both failed")
            atomic(STATE/"failed-release",tag+"\n")
            raise
        atomic(STATE/"release",tag+"\n")
        print(f"Installed {tag}")


if __name__ == "__main__":
    install()
