#!/bin/bash
# Run inside the no-network worker. Use one native test binary so LLVM sees every module.
set -euo pipefail
python3 -m unittest discover -s tests
python3 tools/release.py check
# Swift Testing runs suites in parallel. Concurrent increments must not be lost.
flags=(-Xswiftc -Xllvm -Xswiftc -instrprof-atomic-counter-update-all --disable-sandbox --build-system native -j 5 -Xswiftc -warnings-as-errors -Xswiftc -strict-concurrency=complete)
run_tests() {
  local package=$1
  shift
  echo "Testing $package"
  if ! swift test "${flags[@]}" "$@" --package-path "$package" --enable-code-coverage 2>&1 | tee "$TMPDIR/tests.log" >/dev/null; then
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
      workshop-ui|workshop-panels|workshop-panels-v4) group=views ;;
      *) group=libraries ;;
    esac
    if [[ "$scope" == all || "$scope" == "$group" ]]; then
      run_tests "packages/$name"
    fi
  done < <(python3 -c 'import json; print("\n".join(sorted({m["package"] for m in json.load(open("release.json"))["modules"]})))')
  [[ "$scope" == all ]] || exit 0
fi
[[ "$scope" == all || "$scope" == root ]] || exit 2
# Keep package tests parallel. Measure the combined binary in a fixed order
# because concurrent suites can still perturb LLVM's derived region counts.
run_tests . --no-parallel
bin=$(swift build "${flags[@]}" --show-bin-path)
mkdir -p dist
# Exercise the CLI entry point, including its exit statuses, and include its object
# file alongside the single Swift Testing runner in the LLVM export.
cli="$bin/workshop-manifest"
fixtures=packages/workshop-manifest/Tests/WorkshopManifestTests/Fixtures
export LLVM_PROFILE_FILE="$TMPDIR/cli-%p.profraw"
"$cli" validate "$fixtures/valid.json" > "$TMPDIR/valid.json"
"$cli" capabilities "$fixtures/provider.json" > "$TMPDIR/capabilities.json"
"$cli" migrate "$fixtures/legacy.json" "$fixtures/valid.json" > "$TMPDIR/migrated.json"
cmp "$TMPDIR/valid.json" "$TMPDIR/migrated.json"
"$cli" resolve "$fixtures/valid.json" "$fixtures/catalog.json" > "$TMPDIR/resolved.json"
reject() {
  local expected=$1
  shift
  local status=0
  "$cli" "$@" >/dev/null 2>&1 || status=$?
  [[ "$status" == "$expected" ]]
}
reject 64
reject 65 validate "$fixtures/mutable.json"
reject 65 resolve "$fixtures/incompatible.json" "$fixtures/catalog.json"
unset LLVM_PROFILE_FILE
xcrun llvm-profdata merge -sparse "$bin/codecov/default.profdata" "$TMPDIR"/cli-*.profraw -o "$TMPDIR/all.profdata"
xcrun llvm-cov export "$bin/WorkshopSDKPackageTests.xctest/Contents/MacOS/WorkshopSDKPackageTests" \
  -object "$cli" -instr-profile="$TMPDIR/all.profdata" > "$TMPDIR/all.json"
python3 tools/ratchet.py "$TMPDIR/all.json" ../patch.diff dist/coverage.json
python3 tools/release.py verify-api
python3 tools/release.py package
archive=$(python3 -c 'import json; print(json.load(open("preview.json"))["archive"])')
mkdir -p "../SDK path with spaces"
unzip -q "dist/$archive" -d "../SDK path with spaces"
cd "../SDK path with spaces/workshop-sdk"
python3 tools/release.py check
bash tools/examples.sh
swift run "${flags[@]}" --package-path Examples/Bindings BindingsExample \
  "$(cat packages/workshop-bindings/Tests/WorkshopBindingsTests/Fixtures/provider.json)"
