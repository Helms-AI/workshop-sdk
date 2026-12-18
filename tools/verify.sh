#!/bin/bash
# Run inside the no-network worker. Use one native test binary so LLVM sees every module.
set -euo pipefail
python3 -m unittest discover -s tests
python3 tools/release.py check
flags=(--disable-sandbox --build-system native -j 5 -Xswiftc -warnings-as-errors -Xswiftc -strict-concurrency=complete)
run_tests() {
  local package=$1
  echo "Testing $package"
  if ! swift test "${flags[@]}" --package-path "$package" --enable-code-coverage 2>&1 | tee "$TMPDIR/tests.log" >/dev/null; then
    grep -E 'error:|failed|recorded an issue' "$TMPDIR/tests.log" | head -60 || true
    tail -12 "$TMPDIR/tests.log"
    exit 1
  fi
  if ! LC_ALL=C grep -aE 'Test run with [1-9][0-9]* tests?.*passed' "$TMPDIR/tests.log"; then
    tail -25 "$TMPDIR/tests.log"
    exit 1
  fi
}
scope=${1:-all}
if [[ "$scope" == all || "$scope" == libraries || "$scope" == views ]]; then
  while read -r name; do
    case "$name" in
      workshop-ui|workshop-panels) group=views ;;
      *) group=libraries ;;
    esac
    if [[ "$scope" == all || "$scope" == "$group" ]]; then
      run_tests "packages/$name"
    fi
  done < <(python3 -c 'import json; print("\n".join(sorted({m["package"] for m in json.load(open("release.json"))["modules"]})))')
  [[ "$scope" == all ]] || exit 0
fi
[[ "$scope" == all || "$scope" == root ]] || exit 2
run_tests .
bin=$(swift build "${flags[@]}" --show-bin-path)
mkdir -p dist
python3 tools/ratchet.py "$bin"/codecov/*.json ../patch.diff dist/coverage.json
python3 tools/release.py verify-api
python3 tools/release.py package
archive=$(python3 -c 'import json; print(json.load(open("preview.json"))["archive"])')
mkdir -p "../SDK path with spaces"
unzip -q "dist/$archive" -d "../SDK path with spaces"
cd "../SDK path with spaces/workshop-sdk"
python3 tools/release.py check
bash tools/examples.sh
