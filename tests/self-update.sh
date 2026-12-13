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
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0],run_name="__main__")
PY
STUB
chmod +x "$tmp/bin/"*
ln -s /bin/true "$tmp/bin/pj"
if TARGET=0.1.0 python3 -I -B self-update.py --install; then exit 1; fi
[ ! -e "$PJ_BIN_DIR/pj" ]
rm "$tmp/bin/pj"
TARGET=0.1.0 python3 -I -B self-update.py --install >/dev/null
cp "$PJ_BIN_DIR/pj" "$tmp/original"
[ "$(pj --show-default)" = codex ]
pj -- self-update | grep -F self-update
pj self-update this project | grep -F 'self-update this project'
SCENARIO=check pj self-update --check | grep outcome=available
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
SCENARIO=offline pj self-update --rollback | grep outcome=rolled-back
cmp "$PJ_BIN_DIR/pj" "$tmp/original"
TARGET=0.3.0 pj self-update --version 0.3.0 | grep outcome=updated
ln -s /bin/true "$tmp/bin/pj"
if pj self-update; then exit 1; fi
[ "$(pj --show-default)" = codex ]
