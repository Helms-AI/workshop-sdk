# Release and recovery

## Verify a proposed release

Use Xcode 27.2 on Apple silicon. The repository-level `release.json` defines the SDK version, ABI epoch, minimum tools, module names and graph. To change a public interface, build the root package with `swift build --build-system native`, then run `python3 tools/release.py snapshot`. Review the API change and generated stamp together. For a version-only update use `python3 tools/release.py generate`. The module declarations, type relationships and product graph have separate checks. A digest is not a signature.

Run `BASE_REF=origin/main tools/isolated.sh bash tools/verify.sh`. The wrapper provisions a disposable SDK copy and prior public API snapshot. Within it, the macOS sandbox denies networking, user directories, keychain access, Workshop services and other processes' information. An empty environment supplies only system tools and disposable cache paths. SwiftPM's nested manifest sandbox is disabled inside that outer boundary. A source scan also rejects prohibited access patterns, including attempted calls that handle their own errors. Build and test the root, test each package independently, and run the examples from the unpacked zip. The native SwiftPM build engine produces a combined LLVM coverage report for all targets. Swift 6.4 warns that the engine is deprecated. Recheck the file inventory before changing engines.

The coverage policy in `.coverage-thresholds.json` uses raw counts. Files with no LLVM map are charged as uncovered lines, and missing function instrumentation is an error. LLVM does not supply Swift statement counts and currently reports zero branch sites. They stay null. The default branch promotes higher measured baselines. API comparison uses the previous reachable release tag. A removed declaration or conformance blocks packaging until a reviewer approves the exact migration. Record the new version, comparison hash from the failure, and SDK review PR URL on one space-separated line in `BREAKING-REVIEW`. Verify the linked approval before merge. A new binary interface requires an epoch change.

## Publish and verify

After merging the verified PR and baseline promotion, tag the exact main commit with the version from `release.json`. Push only that new tag. The workflow validates ancestry and version, tests again, computes checksums, signs provenance using the SDK repository's GitHub Actions identity, and creates a new release. It does not overwrite an existing release. Keep the source commit, archive digest and provenance bundle together. Tags are lookup keys. Pin the commit and verify downloaded bytes independently.

From an empty directory, download the zip, checksums and provenance bundle. Check the signer repository and workflow, match the source digest to the reviewed commit, and test the examples before promoting a pin.

```sh
gh attestation verify workshop-sdk-*.zip --bundle provenance.jsonl \
  --repo Helms-AI/workshop-sdk --signer-workflow Helms-AI/workshop-sdk/.github/workflows/sdk.yml
grep '  workshop-sdk-.*\.zip$' SHA256SUMS | shasum -a 256 -c -
```

## Revoke or roll back

1. Stop promoting the affected tag. Record its exact commit and SHA-256 digests. Publish a security advisory and mark the release withdrawn. Reject those digests in distribution catalogs and invalidate affected signing authority.
2. Identify the last unaffected release in the consumer's verified history. Recheck its provenance and checksums, restore the exact package requirement and lockfile, and rebuild in a fresh cache. For local packages, repoint the dependency to a separately verified extraction.
3. Run all three examples and the consumer suite before re-enabling distribution. Keep older supported releases available. Never retag a release or substitute a file under an existing checksum.
4. If no earlier standalone release exists, disable that integration and keep the last known good application build. Publish a corrected version with a new tag after review. Confirm the compromised digest remains denied.

## Test an external upgrade and rollback

Run `tools/remote.sh` with the previous exact release, the candidate and the previous release again, in that order. A full commit SHA also works before a tag is available. The tool creates a consumer with a new home directory, disables credential helpers, checks for a single resolved package, then denies network access while building and running the panel, provider and command. For the first release, use the verified extraction commit as the earlier pin.

## Initial distribution history

The `0.9.0` source tag remains available for reproducing the original build. Its parallel coverage report fluctuated below the promoted baseline, blocking archive signing. It is not an approved offline distribution. The `0.9.1` workflow uses atomic LLVM profile updates and explicit boundary tests. It runs each package's tests in parallel and measures the combined suite serially. It preserves the `0.9.0` API and ABI. Use the signed release assets for distribution.
