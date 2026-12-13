#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/.config" XDG_DATA_HOME="$tmp/home/.local/share"
export PJ_WORKSPACE="$HOME/planning" PJ_BIN_DIR="$HOME/.local/bin"
PYTHON_BIN="$(command -v python3)"
export PYTHON_BIN PJ_FIXTURE="$PWD"
mkdir -p "$tmp/bin" "$PJ_BIN_DIR"
export PATH="$PJ_BIN_DIR:$tmp/bin:/usr/bin:/bin"
cat > "$tmp/bin/codex" <<'STUB'
#!/usr/bin/env bash
echo "prompt: $*"
STUB
cat > "$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -eu
[[ "$1 $2 $3" = "release verify-asset v0.2.0" && "${4##*/}" = pj_0.2.0.tar.gz && -s "$4" ]]
[[ "$5 $6" = "--repo MiguelRodo/pj" ]]
touch "$HOME/attestation-checked"
[[ "${SCENARIO:-}" != badsignature ]]
STUB
cat > "$tmp/bin/python3" <<'STUB'
#!/usr/bin/env bash
set -eu
# Exercise the installed launcher and helper with no socket access.
[ "$1" = -I ] && [ "$2" = -B ]
shift 2
exec "$PYTHON_BIN" -I -B - "$@" <<'PY'
from pathlib import Path
import hashlib, io, json, os, runpy, sys, tarfile, urllib.request
scenario = os.environ.get("SCENARIO")
version = os.environ.get("TARGET", "0.2.0")
archive = io.BytesIO()
with tarfile.open(fileobj=archive, mode="w:gz") as out:
    for name in ("pj", "install.sh", "update-managed-skills.sh", "self-update.py"):
        data = (Path(os.environ["PJ_FIXTURE"]) / name).read_bytes() + b"\n# " + version.encode() + b"\n"
        item = tarfile.TarInfo(name)
        item.size = len(data)
        out.addfile(item, io.BytesIO(data))
def fetch(url, timeout):
    assert scenario != "offline"
    if "api.github.com" in url:
        assert url.endswith("latest") or url.endswith("tags/v"+version)
        asset = {"name":"pj_"+version+".tar.gz", "state":"uploaded",
                 "digest":"sha256:"+hashlib.sha256(archive.getvalue()).hexdigest()}
        return io.BytesIO(json.dumps({"tag_name":"v"+version, "draft":False, "prerelease":scenario=="pre",
                                      "immutable":version=="0.2.0", "assets":[asset]}).encode())
    assert scenario != "check"
    assert url.endswith("/v"+version+"/pj_"+version+".tar.gz")
    if scenario == "broken":
        return io.BytesIO(b"truncated")
    return io.BytesIO(archive.getvalue())
urllib.request.urlopen = fetch
if scenario == "swap":
    replace = os.replace
    def fail_backup(src, dest):
        if Path(dest).name == "previous-release.json" and not str(src).endswith(".saved"):
            raise OSError("injected replacement failure")
        replace(src, dest)
    os.replace = fail_backup
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0],run_name="__main__")
PY
STUB
chmod +x "$tmp/bin/"*
ln -s /bin/true "$tmp/bin/pj"
if TARGET=0.1.0 python3 -I -B self-update.py --install; then exit 1; fi
[ ! -e "$PJ_BIN_DIR/pj" ]
rm "$tmp/bin/pj"
for name in pj pj-update-skills pja pjcp pjcd; do
  printf original > "$PJ_BIN_DIR/$name"
  if bash install.sh; then exit 1; fi
  [ "$(cat "$PJ_BIN_DIR/$name")" = original ]
  [ ! -e "$XDG_CONFIG_HOME/pj/install-bin-dir" ]
  rm "$PJ_BIN_DIR/$name"
done
export XDG_DATA_HOME="$HOME/data"
chmod 0775 "$HOME/.local"
if TARGET=0.1.0 python3 -I -B self-update.py --install; then exit 1; fi
chmod 0755 "$HOME/.local"
chmod 0775 "$PJ_BIN_DIR"
if TARGET=0.1.0 python3 -I -B self-update.py --install; then exit 1; fi
mv "$PJ_BIN_DIR" "$HOME/bin"
chmod 0755 "$HOME/bin"
ln -s "$HOME/bin" "$PJ_BIN_DIR"
if TARGET=0.1.0 python3 -I -B self-update.py --install; then exit 1; fi
rm "$PJ_BIN_DIR"
mkdir "$HOME/AGENTS.md"
if TARGET=0.1.0 python3 -I -B self-update.py --install; then exit 1; fi
[ ! -e "$PJ_BIN_DIR/pj" ] && [ ! -e "$XDG_CONFIG_HOME/pj/install-bin-dir" ] || exit 1
rmdir "$HOME/AGENTS.md"
(umask 002; TARGET=0.1.0 python3 -I -B self-update.py --install >/dev/null)
ln -sfn "$tmp/bin/codex" "$PJ_BIN_DIR/pja"
if bash install.sh; then exit 1; fi
[ "$(readlink "$PJ_BIN_DIR/pja")" = "$tmp/bin/codex" ]
ln -sfn "$PJ_BIN_DIR/pj" "$PJ_BIN_DIR/pja"
cp "$PJ_BIN_DIR/pj" "$tmp/original"
[ "$(pj --show-default)" = codex ]
pj -- self-update | grep -F self-update
pj self-update this project | grep -F 'self-update this project'
# Neither an alias failure nor a late record failure may advance the old version.
installed_files() {
  sha256sum "$PJ_BIN_DIR/"{pj,pj-update-skills} "$XDG_DATA_HOME/pj/"{self-update.py,update-managed-skills.sh,release-version} "$XDG_CONFIG_HOME/pj/install-bin-dir"
}
installed_files > "$tmp/installed"
ln() {
  if [[ "$1" == -s && "$3" == */pja ]]; then return 1; fi
  command ln "$@"
}
mv() {
  if [[ "${3:-}" == "$XDG_CONFIG_HOME/pj/install-bin-dir" ]]; then return 1; fi
  command mv "$@"
}
for failure in ln mv; do
  export -f "${failure?}"
  if PJ_RELEASE_VERSION=0.2.0 PJ_BIN_DIR="$HOME/bin" bash install.sh; then exit 1; fi
  unset -f "$failure"
  installed_files | cmp "$tmp/installed" -
  [ ! -e "$HOME/bin/pj" ]
  SCENARIO=check pj self-update --check | grep 'current=0.1.0 target=0.2.0 method=standalone outcome=available'
done
for scenario in broken pre badsignature; do
  if SCENARIO="$scenario" pj self-update; then exit 1; fi
  cmp "$PJ_BIN_DIR/pj" "$tmp/original"
done
[ -f "$HOME/attestation-checked" ]
rm "$HOME/attestation-checked"
pj self-update | grep outcome=updated
[ -f "$HOME/attestation-checked" ]
grep -Fx '# 0.2.0' "$XDG_DATA_HOME/pj/update-managed-skills.sh"
SCENARIO=check pj self-update | grep outcome=current
TARGET=0.1.0 pj self-update | grep outcome=ahead
data="$XDG_DATA_HOME/pj"
snapshot() {
  sha256sum "$PJ_BIN_DIR/pj" "$data/"{self-update.py,update-managed-skills.sh,release-version,previous-release.json}
}
snapshot > "$tmp/before"
if pj self-update --r; then exit 1; fi
if pj self-update --v 0.3.0; then exit 1; fi
if TARGET=0.3.0 SCENARIO=swap pj self-update; then exit 1; fi
snapshot | cmp "$tmp/before" -
SCENARIO=offline pj self-update --rollback | grep outcome=rolled-back
cmp "$PJ_BIN_DIR/pj" "$tmp/original"
TARGET=0.3.0 pj self-update --version 0.3.0 | grep outcome=updated
rm "$data/release-version"
ln -s "$tmp/missing" "$data/release-version"
if PJ_BIN_DIR="$HOME/bin" bash install.sh; then exit 1; fi
[ "$(pj --show-default)" = codex ]
[ -L "$PJ_BIN_DIR/pja" ]
rm "$data/release-version"
echo original > "$tmp/unrelated"
ln "$tmp/unrelated" "$data/release-version"
PJ_RELEASE_VERSION=dev bash install.sh >/dev/null
[ "$(cat "$tmp/unrelated")" = original ]
pj self-update --version 0.2.0 | grep outcome=updated
SCENARIO=offline pj self-update --rollback | grep target=dev
SCENARIO=offline pj self-update --rollback | grep target=0.2.0
ln -s /bin/true "$tmp/bin/pj"
if pj self-update; then exit 1; fi
[ "$(pj --show-default)" = codex ]
