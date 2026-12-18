#!/bin/bash
# Run inside the no-network worker. Use one native test binary so LLVM sees every module.
set -euo pipefail
python3 -m unittest discover -s tests
python3 tools/release.py check
flags=(--disable-sandbox --build-system native -j 5 -Xswiftc -warnings-as-errors -Xswiftc -strict-concurrency=complete)
run_tests() {
  local package=$1
  echo "Testing $package"
  if ! swift test "${flags[@]}" --package-path "$package" --enable-code-coverage >"$TMPDIR/tests.log" 2>&1; then
    grep -E 'error:|failed|recorded an issue' "$TMPDIR/tests.log" | head -60 || true
    tail -12 "$TMPDIR/tests.log"
    exit 1
  fi
  grep 'Test run with' "$TMPDIR/tests.log"
}
run_tests .
bin=$(swift build "${flags[@]}" --show-bin-path)
mkdir -p dist
python3 tools/ratchet.py "$bin"/codecov/*.json ../patch.diff dist/coverage.json
python3 tools/release.py verify-api
while read -r name; do
  run_tests "packages/$name"
done < <(python3 -c 'import json; print("\n".join(sorted({m["package"] for m in json.load(open("release.json"))["modules"]})))')
python3 tools/release.py package
archive=$(python3 -c 'import json; print(json.load(open("preview.json"))["archive"])')
mkdir -p "../SDK path with spaces"
unzip -q "dist/$archive" -d "../SDK path with spaces"
cd "../SDK path with spaces/workshop-sdk"
python3 tools/release.py check
bash tools/examples.sh
