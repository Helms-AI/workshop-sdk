#!/bin/bash
# Run against a disposable copy. Keep runner credentials and existing caches outside.
set -euo pipefail
root=$(mktemp -d /private/tmp/workshop-sdk.XXXXXXXX)
trap 'bash tools/cleanup.sh "$root"' EXIT
mkdir -p "$root"/{home,tmp,workshop-sdk}
rsync -a --exclude=.git --exclude=.build --exclude=.swiftpm --exclude=dist --exclude=__pycache__ ./ "$root/workshop-sdk/"
touch "$root/patch.diff"
if git rev-parse --git-dir >/dev/null 2>&1; then
  git diff --unified=0 "${BASE_REF:-HEAD}" -- packages >"$root/patch.diff"
  previous=$(git tag --merged HEAD --sort=-v:refname --list '[0-9]*' | grep -vxF "$(python3 -c 'import json; print(json.load(open("release.json"))["version"])')" | head -1 || true)
  if [[ -n "$previous" ]]; then
    git show "$previous:API.txt" >"$root/previous-api.txt"
  fi
fi
(
  cd "$root/workshop-sdk"
  exec env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$root/home" TMPDIR="$root/tmp" \
    CFFIXED_USER_HOME="$root/home" SWIFTPM_MODULECACHE_OVERRIDE="$root/cache" \
    DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}" /usr/bin/sandbox-exec -f tools/offline.sb "$@"
)
if [[ -d "$root/workshop-sdk/dist" ]]; then
  mkdir -p dist
  cp -R "$root/workshop-sdk/dist/" dist/
fi
