#!/bin/bash
# Provision one anonymous consumer and test each exact pin in the requested order.
set -euo pipefail
if (( $# == 0 )); then echo 'Supply an exact version or commit' >&2; exit 2; fi
root=$(mktemp -d /private/tmp/workshop-public.XXXXXXXX)
trap 'bash tools/cleanup.sh "$root"' EXIT
mkdir -p "$root"/{home,tmp,consumer,tools}
cp -R Examples/Sources "$root/consumer/"
cp -R Fixtures "$root/"
cp tools/{offline.sb,examples.sh} "$root/tools/"
clean=(env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$root/home" TMPDIR="$root/tmp"
  CFFIXED_USER_HOME="$root/home" SWIFTPM_MODULECACHE_OVERRIDE="$root/cache"
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0
  DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}")
for pin in "$@"; do
  python3 -c 'import sys; from tools.release import consumer; print(consumer(sys.argv[1]))' "$pin" > "$root/consumer/Package.swift"
  (
    cd "$root"
    "${clean[@]}" swift package --disable-netrc --disable-keychain --package-path consumer resolve
    "${clean[@]}" python3 - "$pin" <<'PY'
import json
import sys
from pathlib import Path
pins = json.loads(Path("consumer/Package.resolved").read_text())["pins"]
if len(pins) != 1 or pins[0]["identity"] != "workshop-sdk":
    raise ValueError("unexpected transitive package")
state = pins[0]["state"]
if sys.argv[1] != state.get("version", state["revision"]):
    raise ValueError("resolution did not match pin")
print(state["revision"])
PY
    "${clean[@]}" sandbox-exec -f tools/offline.sb bash tools/examples.sh consumer
  )
done
