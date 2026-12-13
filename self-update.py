"""Verify a pj release and update only installer-owned scripts."""
import argparse
import fcntl
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
from urllib.request import urlopen

REPO = "MiguelRodo/pj"
STABLE = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")
HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "pj"
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "pj"
SCRIPTS = ("pj", "update-managed-skills.sh", "self-update.py")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def download(url):
    with urlopen(url, timeout=60) as response:
        data = response.read(8 * 1024 * 1024 + 1)
    require(0 < len(data) <= 8 * 1024 * 1024, "unexpected response size")
    return data


def release(requested):
    selector = "tags/v" + requested if requested else "latest"
    meta = json.loads(download(f"https://api.github.com/repos/{REPO}/releases/{selector}"))
    tag = meta["tag_name"]
    version = tag[1:]
    require(tag.startswith("v") and STABLE.fullmatch(version)
            and not meta["draft"] and not meta["prerelease"]
            and (not requested or version == requested), "expected a published stable release")
    name = f"pj_{version}.tar.gz"
    assets = [a for a in meta["assets"] if a["name"] == name]
    require(len(assets) == 1 and assets[0]["state"] == "uploaded", "missing or duplicate release archive")
    digest = assets[0]["digest"]
    require(digest and re.fullmatch("sha256:[a-f0-9]{64}", digest), "invalid archive SHA-256")
    return version, f"https://github.com/{REPO}/releases/download/{tag}/{name}", digest[7:], meta.get("immutable", False)


def unpack(version, url, digest, immutable, install):
    raw = download(url)
    require(hashlib.sha256(raw).hexdigest() == digest, "archive SHA-256 mismatch")
    if immutable:
        gh = shutil.which("gh")
        if gh:
            with tempfile.TemporaryDirectory() as folder:
                asset = Path(folder, f"pj_{version}.tar.gz")
                asset.write_bytes(raw)
                subprocess.run([gh, "release", "verify-asset", f"v{version}", str(asset),
                                "--repo", REPO], check=True)
        else:
            print("pj: gh unavailable, checked only the GitHub API SHA-256", file=sys.stderr)
    wanted = set(SCRIPTS)
    if install:
        wanted.add("install.sh")
    files = {}
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as archive:
        for item in archive:
            if item.name in wanted:
                require(item.isfile() and 0 < item.size <= 2000000 and item.name not in files,
                        f"invalid archive member {item.name}")
                files[item.name] = archive.extractfile(item).read()
    require(set(files) == wanted, "incomplete release or release predates self-update")
    return files


def owned(path, directory=False):
    info = path.lstat()
    kind = stat.S_ISDIR(info.st_mode) if directory else stat.S_ISREG(info.st_mode) and info.st_nlink == 1
    require(kind and info.st_uid == os.getuid() and info.st_mode & 0o222 == 0o200,
            f"unsafe ownership, link or permissions at {path}")


def replace(files):
    # Stage on each destination filesystem, then unwind completed swaps on error.
    staged = {}
    saved = {}
    try:
        for path, data in files.items():
            with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
                staged[path] = Path(f.name)
                f.write(data)
                os.fchmod(f.fileno(), stat.S_IMODE(path.stat().st_mode) if path.exists() else 0o600)
        for path, tmp in staged.items():
            if path.exists():
                backup = tmp.with_name(tmp.name + ".saved")
                os.link(path, backup)
                saved[path] = backup
            os.replace(tmp, path)
    except BaseException:
        for path, backup in saved.items():
            if path.exists() and backup.samefile(path):
                backup.unlink()
            else:
                os.replace(backup, path)
        raise
    finally:
        for tmp in staged.values():
            tmp.unlink(missing_ok=True)
    for backup in saved.values():
        backup.unlink()


def update(args, launcher):
    current = target = "unknown"
    outcome = "failed"
    try:
        require(os.getuid() != 0, "use the original installer or rebuild the image without elevation")
        if args.install:
            bindir = Path(os.environ.get("PJ_BIN_DIR") or HOME / ".local/bin").expanduser()
        else:
            bindir = launcher.parent
        local = HOME / ".local"
        if os.path.lexists(local) and (local in DATA.parents or local in bindir.parents):
            owned(local, True)
        if args.install:
            require(not os.path.lexists(CONFIG / "install-bin-dir"), "existing installation; use pj self-update")
            require(bindir.is_absolute() and bindir.resolve() == bindir and HOME.resolve() in bindir.parents,
                    "choose a physical user bin directory below HOME")
            for directory in (bindir, DATA):
                if os.path.lexists(directory):
                    owned(directory, True)
            for name in ("self-update.py", "update-managed-skills.sh", "release-version", "previous-release.json"):
                if os.path.lexists(DATA / name):
                    owned(DATA / name)
            for name in ("pj", "pja", "pjcd", "pjcp", "pj-update-skills"):
                require(not os.path.lexists(bindir / name), f"existing {bindir / name}; inspect it first")
        else:
            recorded = Path((CONFIG / "install-bin-dir").read_text().strip())
            require(recorded.is_absolute() and recorded / "pj" == launcher and launcher.resolve() == launcher,
                    "expected the recorded standalone pj launcher")
            owned(recorded, True)
            owned(DATA, True)
            paths = {name: DATA / name for name in SCRIPTS}
            paths["pj"] = launcher
            marker = DATA / "release-version"
            rollback = DATA / "previous-release.json"
            if os.path.lexists(rollback):
                owned(rollback)
            for path in [*paths.values(), marker]:
                owned(path)
            current = marker.read_text().strip() or "dev"
            require(STABLE.fullmatch(current) or args.version or args.rollback, "unversioned install; select --version X.Y.Z")
        for directory in os.get_exec_path():
            other = Path(directory) / "pj"
            require(not os.path.lexists(other) or other.absolute() == launcher,
                    f"resolve conflicting pj at {other} before installing")
        if args.rollback:
            saved = json.loads(rollback.read_bytes())
            target = saved["version"]
            incoming = {name: bytes.fromhex(saved["files"][name]) for name in SCRIPTS}
            require((target == "dev" or STABLE.fullmatch(target)) and all(hashlib.sha256(b).hexdigest() == saved["hashes"][name]
                    for name, b in incoming.items()), "invalid rollback data")
        else:
            target, url, digest, immutable = release(args.version)
            if current == target:
                outcome = "current"
                return
            if not args.install and not args.version and tuple(map(int, current.split("."))) > tuple(map(int, target.split("."))):
                outcome = "ahead"
                return
            if args.check:
                outcome = "available"
                return
            incoming = unpack(target, url, digest, immutable, args.install)
        if args.install:
            with tempfile.TemporaryDirectory() as folder:
                for name, data in incoming.items():
                    Path(folder, name).write_bytes(data)
                subprocess.run(["bash", str(Path(folder, "install.sh"))], check=True,
                               env=dict(os.environ, PJ_RELEASE_VERSION=target, PJ_BIN_DIR=str(bindir)))
            outcome = "installed"
            return
        previous = {name: path.read_bytes() for name, path in paths.items()}
        backup = {"version": current, "files": {name: data.hex() for name, data in previous.items()},
                  "hashes": {name: hashlib.sha256(data).hexdigest() for name, data in previous.items()}}
        files = {path: incoming[name] for name, path in paths.items()}
        files[marker] = (target + "\n").encode()
        files[rollback] = json.dumps(backup).encode()
        replace(files)
        outcome = "rolled-back" if args.rollback else "updated"
    finally:
        print(f"pj current={current} target={target} method=standalone outcome={outcome}")


def main():
    parser = argparse.ArgumentParser(prog="pj self-update", allow_abbrev=False)
    parser.add_argument("--install", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--launcher", type=Path, help=argparse.SUPPRESS)
    parser.add_argument("--version", metavar="X.Y.Z")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--rollback", action="store_true")
    args = parser.parse_args()
    if (args.install == bool(args.launcher) or (args.rollback and (args.version or args.check or args.install))
            or (args.version is not None and not STABLE.fullmatch(args.version))):
        parser.error("expected [--check] [--version X.Y.Z] or --rollback")
    if args.install:
        update(args, None)
    else:
        lock = os.open(DATA, os.O_RDONLY)
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            update(args, args.launcher.absolute())
        finally:
            os.close(lock)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, KeyError, tarfile.TarError, subprocess.CalledProcessError) as error:
        sys.exit(f"pj: {error}")
