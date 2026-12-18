# Signed workbench bindings

`WorkshopBindings` connects a declared action to a specific provider operation and a declared stage to a declarative panel. It is an optional SwiftPM product. Import `WorkshopManifest` for the release and `WorkshopContracts` for the panel. Neither existing product depends on the extension.

## Compatibility

Keep `workshop-plugin.json`, `capabilities.json`, `release.json` and the plugin artifact byte-for-byte intact. Publish the additional file `workshop-bindings.json` alongside them. A v2 reader keeps using the original files. A reader that needs bindings must verify the new document before using any of its contributions. Missing bindings leave the corresponding actions and stages unavailable. A missing file when a digest was required, a malformed file or a failed check rejects the extension as a whole. Never infer a target from a label, matching spelling, array order or a sole available offer.

The extension schema is `workshop-bindings@1`. It does not add any fields to `workshop-plugin@2`. A plugin that needs the new behavior should require a reader that supports both schemas.

## Author a binding

Use the same Ed25519 key that signed the release. Supply the original bundle and artifact, independently trusted publisher and key records, and the current time in Unix seconds.

```swift
let operation = AuthorityOperation(contractID: "example@0.2", version: "0.2.4", operation: "list")
let action = ActionBinding(actionID: "example.notes.open", offerID: "fixture", operation: operation)
let stage = StageBinding(
    stageID: "example.notes.stage",
    panel: PluginPanel(revision: 1, root: .init("read", .button("Read notes"))),
    controls: [.init(controlID: "read", actionID: action.actionID)]
)
let file = try SignedBindings.sign(
    .init(actions: [action], stages: [stage]),
    for: release, artifact: artifact, trust: trust, at: now, using: signer
)
```

Sign once and retain the returned bytes. A fresh signature can produce a different file digest. Distribute the SHA-256 digests of the original `release.json` and the entire signed bindings file through an independently authenticated review or catalog. A changed binding requires another review even when the underlying release is unchanged. Keep a previous approved pair for rollback.

[Run the complete example](../Examples/Bindings/Sources/BindingsExample/main.swift) from the SDK root with an ephemeral key and an inert artifact.

```sh
swift run --package-path Examples/Bindings BindingsExample \
  "$(cat packages/workshop-bindings/Tests/WorkshopBindingsTests/Fixtures/provider.json)"
```

## Verify and resolve

```swift
let pins = BindingPins(releaseDigest: approvedReleaseSHA256, bindingsDigest: approvedBindingsSHA256)
let verified = try SignedBindings.verify(
    file, for: release, artifact: artifact, trust: trust, pins: pins, at: now
)
let target = verified.action(for: "example.notes.open")
let panel = verified.panel(for: "example.notes.stage")
```

- For menus, shortcuts and slash commands, pass the declared `actionID`. Each bound action selects one offer in this release. The contract, exact version and operation must match that offer and the release authorization list. The verified offer supplies the signed schema digest, transport, features and optional entrypoint. An `exec` offer must have a safe relative entrypoint. The host checks the transport, selected definition, packaged file and execution policy separately.
- For stages, use the signed inline `PluginPanel` and its supported contract. Render leaf controls with `WorkshopPanels.PanelLeaf` if appropriate. The host owns layout, accessibility, confirmation and consent. Each slot node needs a unique `PanelSlotBinding(nodeID:slotID:)` targeting a declared slot rooted in the same stage, including nested slots.
- For events, call `verified.action(forStage:event:)` on the same active release and binding pins that produced the panel. The lookup checks the revision, control and input. An unmapped control returns nil. A control routes its accepted input variants to one action. Check the intended input and applicable consent before sending any data, particularly for search and contact controls. Display strings never select actions.

A result identifies a target. The host still checks the active installation, ownership, current policy and a fresh `.invoke` grant for the exact `target.operation` and `verified.release.attestation`. Drop old routes and queued events on disable, revocation, replacement or rollback. Reverify against current trust and approved pins on restore. The SDK performs no file discovery, process launch, IPC or invocation.

## Wire format

The file uses the `SignedRelease` JSON envelope with padded Base64 `payload` and `signature`. Ed25519 covers the exact decoded payload bytes. The signing API uses sorted keys without escaped slashes. A verifier checks the original bytes before decoding the statement. Both layers use the strict bounded `ManifestJSON` reader. Unknown or duplicate keys, unsupported schemas and documents exceeding 2 MiB are rejected. The envelope limit includes Base64 expansion.

The following payload example uses a placeholder release digest. Supply the lowercase SHA-256 of the exact original release record.

```json
{
  "schema": "workshop-bindings@1",
  "releaseDigest": "<reviewed release.json SHA-256>",
  "bindings": {
    "actions": [{
      "actionID": "example.notes.open",
      "offerID": "fixture",
      "operation": {"contractID": "example@0.2", "version": "0.2.4", "operation": "list"}
    }],
    "stages": [{
      "stageID": "example.notes.stage",
      "panel": {
        "contract": "ade/panel@0.1",
        "revision": 1,
        "root": {"id": "read", "content": {"button": {"_0": "Read notes"}}, "children": []}
      },
      "controls": [{"controlID": "read", "actionID": "example.notes.open"}],
      "slots": []
    }]
  }
}
```

All four arrays are required where their containing objects appear. Use empty arrays for no bindings. Action and stage IDs are unique in their respective arrays. Control and slot references are local to one panel. The binding carries no key, trust policy, transport override or independent validity window. Those come from the verified release and the reader's trusted inputs.
