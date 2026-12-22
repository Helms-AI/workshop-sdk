# WorkshopManifest

Inspect a plugin release as data. Swift 6 and macOS 14 or later are required. The package imports Foundation and CryptoKit. It never executes a provider, evaluates a candidate package or connects to Workshop. Build the library or the `workshop-manifest` executable from this trusted package, separately from the candidate.

## Negotiate a reader

The producer and reader must both support the exact schema identifier. This reader accepts `workshop-plugin@2` for inspection. A v1 reader must refuse v2. If only v1 is available, show migration requirements and refuse activation. Reject future schemas, duplicate keys, unknown fields, missing required fields, ambiguous ownership, unsafe relative paths and documents above 2 MiB. Use UTF-8 JSON without a BOM. Omit absent optional fields. Integer fields use decimal integers. No extension implicitly grants a capability.

For v1, supply a reviewed complete v2 supplement. The migration compares all original fields, including versions, ranges, entrypoints, degraded hints and UI owners. It requires the Workshop range `>=` the original minimum. Provide publisher identity, immutable source commit, verified digests, operations, permissions and platform metadata separately. A placeholder interface stamp requires a publisher rebuild. Never infer a tier from a repository. Migration creates a new declaration that requires review and signing. Keep the old artifact available for rollback.

For this contract, support v1 **migration** for at least 180 days and two stable SDK releases after the first public v2 release, whichever is later. Announce deprecation in release metadata and the SDK changelog. Changes to required fields, operation semantics, identity, privileges, canonical bytes or supported ranges require SDK, marketplace and protected host review. Publish a new schema or compatibility channel, add old-reader refusal and migration fixtures, and test rollback before removing a reader. Revocation still applies during this window.

## List the files a plugin adds for people and the Assistant

Two optional top-level fields name a file at the archive root. Each accepts one exact value. Leave the field out when the archive has no such file.

| Field | Value | Contents |
| --- | --- | --- |
| `thirdPartyNotices` | `THIRD_PARTY_NOTICES` | Licence notices for third-party code |
| `assistantGuide` | `ASSISTANT_GUIDE.md` | Advice for the host's Assistant about the plugin |

`validate` checks the fields, not the archive. A builder, marketplace or host must check that the file exists. Read the guide with `PluginDeclaration.readAssistantGuide(_:)`. It accepts UTF-8 text of at most 16 KiB and refuses control, invisible and bidirectional characters, except line breaks and tabs.

Treat the guide as untrusted advice from the plugin. It ranks below the host's own rules, and it never grants a permission or approves an action.

## Validate offline

Use [valid.json](Tests/WorkshopManifestTests/Fixtures/valid.json) as a consumer-only example and [provider.json](Tests/WorkshopManifestTests/Fixtures/provider.json) as a separate provider example. They are independent test cases, never two releases for one catalog entry.

```sh
cd Tests/WorkshopManifestTests/Fixtures
workshop-manifest validate valid.json
workshop-manifest migrate legacy.json valid.json
workshop-manifest capabilities provider.json
workshop-manifest resolve provider.json catalog.json
workshop-manifest resolve valid.json catalog.json
```

The last command returns a disabled optional binding. The provider validates against the pinned definition with no consumed bindings. The same commands must reject `mutable.json` at validation and `incompatible.json` at resolution. `prerelease.json` preserves the exact release candidate version. Exit 64 signals invalid usage and 65 rejects input. The command writes JSON on success and sends diagnostics to stderr.

[Discovery.swift](Sources/WorkshopManifest/Discovery.swift) accepts exact SemVer and explicit comparator sets, including caret, tilde and alternatives. Use a matching epoch in each lower bound. Channels follow the major version from 1 onward and the minor version at major zero. A prerelease needs an explicit prerelease comparator for that core. Preserve the exact string including build metadata. Keep host names such as `ade/harness@1.0` in `legacyHostIDs`. They never provide an alias for `@helms-ai/ade-harness@1` or `@helms-ai/ade-harness@2`. Tools are authoring dependencies. They never participate in runtime selection.

Supply `catalog.json` from a trusted resolver. It contains `catalogs` with exact definition bytes in Base64, authorized `pins` and eligible `providers`. Each pin binds catalog identity, public, federated or private visibility, exact contract channel and version, and SHA-256 of the original definition bytes. Never source pins from the inspected plugin. Enforce an append-only mapping of each channel and exact version to its original digest. Do not follow mutable aliases or overwrite changed bytes at the same version. Resolve grants for private and federated sources before collecting snapshots.

## Sign and inspect

`workshop-manifest sign DECLARATION ARTIFACT TRUST NEW_DIRECTORY` accepts exactly 32 raw Ed25519 private seed bytes from an isolated signing process over standard input. Keep secrets outside command arguments, working files, logs and harness configuration. Prefer the in-memory signing API in trusted release automation. `TRUST` is a separately authenticated public snapshot with `publisher`, `key` and `policyRevision`. The command refuses an existing output directory. `workshop-manifest verify DIRECTORY ARTIFACT TRUST` checks the signature and original bytes against current trusted records. Both return the signed record. Signature verification proves provenance, not permission to publish or install.

| File | Contents |
| --- | --- |
| workshop-plugin.json | Complete v2 declaration, including tool dependencies, legacy names and requested rights |
| capabilities.json | SPI 0.2 plugin and version, typed provides and consumes. Operations, schema digests and fallback details stay attached. |
| release.json | Base64 payload and Ed25519 signature over the exact payload bytes. The payload is a workshop-release-attestation@1 record. |

The three digests cover the raw manifest, capabilities and opaque artifact bytes respectively. Verify before unpacking or running anything. Keep a separately reviewed digest of the signed release record. The CLI validates metadata only. A host must separately reject unsafe archive members, symlink traversal and changes between inspection and activation.

[MarketplaceSnapshot](Sources/WorkshopManifest/MarketplaceSnapshot.swift) verifies a pinned release before creating durable installation metadata. Persist the encoded record atomically within a protected installation namespace. On restart, decode via `ManifestJSON.decode`, supply fresh authority, pins, provider selections and the reviewed release digest, then request a separate enable grant. The runtime descriptor contains the original declaration and resolved bindings. It conveys no invocation rights. Authorize every operation separately. The caller owns authenticated time, artifact storage, project scope and isolation.

Run `swift test` in this package to exercise the shared vectors, signing, denial, tampering and restart behavior. The tests use disposable temporary storage and generated keys. No private source or credentials are needed.
