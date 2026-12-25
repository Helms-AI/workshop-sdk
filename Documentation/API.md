# Authoring with Workshop SDK

The SwiftPM identity is `workshop-sdk`. Each library has the same module and product name. Select products individually. The root manifest builds directly from the package directories, so an external dependency never needs a second source checkout.

Most packages choose from the libraries below. An app that loads plugin code into its own process uses `WorkshopSDK` instead, and so does each of those plugins. It is one dynamic library with every module except `WorkshopMCP`. The app ships a single copy, so a type is the same type on both sides. Use it for every package in that app: mixing it with the separate libraries adds a second copy. The `sharedModules` list in `release.json` names its modules.

| Library | Use | Direct SDK dependencies |
| --- | --- | --- |
| UIBase | Component descriptors, paging, layout state, injected clipboard | None |
| WorkshopTheme | Resolved colors, spacing, typography and SwiftUI environment values | None |
| SPIKernel | Version selection, wire types and injected ports | None |
| WorkshopContracts | Requests, replies, contributions and immutable inspection values | WorkshopTheme |
| WorkshopUI | SwiftUI primitives, composition, streaming and docking layouts | UIBase, WorkshopTheme |
| WorkshopPanels | Views for declarative panels and search, and the native view contract for plugins that ship inside Workshop | UIBase, WorkshopTheme, WorkshopUI, WorkshopContracts |
| WorkshopKit | Panel builders, typed publications, draft validation and command data | WorkshopContracts, WorkshopTheme |
| WorkshopManifest | Offline v2 declaration, discovery and release inspection | None |
| WorkshopMCP | In-memory JSON-RPC authoring sessions | None |
| WorkshopBindings | [Signed actions, panels, controls and slots](Bindings.md) | WorkshopManifest, WorkshopContracts |

The [release definition](../release.json) is the machine-readable dependency inventory. Frameworks come from Apple's SDK. Swift Testing is used only by tests. No external fonts, theme packages, scripts or plugin executables need to be installed. The Swift theme constants include Helms AI's generated values under the SDK license.

## Start with a panel

[PanelExample](../Examples/Sources/PanelExample/main.swift) builds a section, encodes and decodes it, then checks a slot. Assign unique IDs within one document and increment the revision when its content changes. Check `PluginPanel.valid` and `accepts(_:)` before processing an event. Keep state in your own provider. Consumers receive a document, never a native callback.

Use `Panel.text` for text that is too long for a label. It holds up to 4,000 characters and may contain line breaks. The host shows it as plain text, never as Markdown or HTML. A panel that uses it carries `ade/panel@0.4`, so a host on an older SDK refuses that panel.

## Add native views to Workshop

`PluginSurfaces` lets a plugin supply a main view, a dock panel and a Settings page that share one lifetime. A bundle names a class that conforms to `PluginSurfacesEntry` as its principal class. The host passes a `PluginSurfaceHost`, which can bring the main view forward, move it into a window and ask to open a link. It grants no permission.

A host can also conform to `PluginConnectionsHost`. Cast the host to find out. It then shares four things:

- `workFeed` is a read-only copy of the project's work, with what waits for the person first in `needsPerson`. Check its `health`: a stale copy shows the last known work.
- `openWork(_:)` asks Workshop to show a piece of work. Workshop keeps its own approval card, so a plugin never answers for the person.
- `offers(_:)` and `sharedView(_:for:)` find a view that another enabled plugin lends, such as a review page. The answer is `nil` when no plugin lends it.
- `saveState(_:as:)` and `savedState(_:)` keep small choices, such as settings, between launches. Each plugin sees only its own.

To lend a view, conform the surfaces to `SharedPluginSurfaces` and name its roles. A plugin must still work when the host has no connections and when no other plugin is on.

A host that conforms to `LayoutPluginHost` also lets a plugin describe the window. `places` lists where the person can go. Conform the surfaces to `LayoutPluginSurfaces` and return a `WorkbenchLayout` with the title bar, the order of the places and the Assistant's edge. Workshop draws the result. It keeps the current place in view, and brings its own layout back when the plugin is turned off.

A host that conforms to `AgencyPluginHost` also shares what the person's agency knows. `agencyFeed` is a read-only copy of its clients and tickets, in the agency's own words. Check its `connection` first: a stale copy shows the last known facts. `connectAgency()` asks Workshop to start the sign-in, and `openAgencyTicket(_:)` shows a ticket where the person can act. A plugin never signs in and never answers for the person.

A host that conforms to `AgencyPagesPluginHost` also shows the agency's own pages. `agencyPages` is a view that Workshop signs in and draws in the person's theme, or `nil` before the sign-in. While a plugin shows it, `openAgencyTicket(_:)` opens the ticket there. The person acts on the agency's page itself. The plugin can't read the page or press anything on it.

Workshop loads only bundles that ship inside the app and are signed with it. Every other plugin contributes a declarative panel and runs outside the app. Link such a bundle against the app, so both use the same copy of the SDK.

## Show a conversation

`WorkshopUI` draws conversation data that you have already worded. `ToolRunView` folds a run of `ToolStep` values into one line and opens to its steps. `ToolStepRow` draws one step. `TranscriptMarker` marks a change such as a new mode. `RequestCard` shows a waiting question and reports the id of the chosen action. The card grants nothing and does not prove who asks. Check each answer in your own product before you act on it.

`StreamingReply` gives each finished code block Wrap and Copy buttons. Pass a `SystemClipboard(write:)` to turn Copy on. The default has no clipboard, so Copy stays off. To add one button of your own, such as Run, apply `streamCodeAction(_:)` with a `StreamCodeAction`. It gets the exact code of the block the person pressed. Give `unavailableReason` to turn the button off and say why.

## Publish a contract

[ProviderExample](../Examples/Sources/ProviderExample/main.swift) pairs an `ExtensionPoint<String, Int>` with a main-actor handler. The publication checks the operation, contract and request ID before calling the handler. It echoes the ID in the reply. The sample rejects a delete request. See the [request fixture](../Fixtures/request.json) and [wire schema](../Schemas/request.schema.json).

Use `SpiContainer(providers:pins:transport:)` to supply an immutable catalog. Pins associate a contract ID with a provider ID. The default transport can return explicitly injected static values. An unavailable provider or unsupported transport cannot start a process. Treat fallback presentation data and capability descriptors as untrusted until the consuming product has independently authorized the requested operation.

A local policy simulation can report an allow decision. It cannot issue a grant. An invitation structure check cannot establish the signature or identity of the issuer. Verify both independently in the consuming product.

## Contribute a command

[CommandExample](../Examples/Sources/CommandExample/main.swift) turns a bounded expression into a checked `ProjectCommand`. The result proposes an ordered set of distinct steps. A consuming product decides which ones to offer. See the [command fixture](../Fixtures/command.json) and [schema](../Schemas/command.schema.json).

## Test an MCP session

```swift
import WorkshopMCP

struct Input: Decodable, Sendable { let title: String }
struct Output: Encodable, Sendable { let count: Int }

@MainActor func makeSession() throws -> AuthoringServer {
    let tool = try AuthoringTool(name: "count", description: "Count characters", required: ["title"]) {
        (input: Input) in Output(count: input.title.count)
    }
    return try AuthoringServer(name: "Example", version: "1", tools: [tool])
}
```

Pass a complete JSON-RPC frame to `receive(_:)` per call. Initialize and send the initialized notification before listing or calling tools. Use a new server for each test. Required and optional fields are strings. Typed handlers return objects and can throw `AuthoringIssue.unavailable`. No connection, routing table, or state persists across sessions. [Session tests](../packages/workshop-kit/Tests/WorkshopMCPTests/AuthoringServerTests.swift) include failure frames.

[API.txt](../API.txt) records compiler-visible declarations and conformance relationships used for compatibility checks. Its SHA-256 is available as `WorkshopSDKRelease.interfaceDigest` and in [preview.json](../preview.json).

## Inspect a release

Use [WorkshopManifest](../packages/workshop-manifest/README.md) for `workshop-plugin@2`, offline discovery, explicit migration and release signatures. The `workshop-manifest` executable is available at both package roots. The historical versions and synthetic digests under [Fixtures](../packages/workshop-manifest/Tests/WorkshopManifestTests/Fixtures) exercise compatibility. Obtain the installed SDK identity from `preview.json` or `WorkshopSDKRelease` when authoring a new release.

```sh
fixtures=packages/workshop-manifest/Tests/WorkshopManifestTests/Fixtures
swift run workshop-manifest validate "$fixtures/valid.json"
swift run workshop-manifest migrate "$fixtures/legacy.json" "$fixtures/valid.json"
swift run workshop-manifest resolve "$fixtures/valid.json" "$fixtures/catalog.json"
```

The CLI accepts only caller-supplied inputs. The signing command accepts a temporary seed through standard input and writes a fresh output directory. It never enrolls a publisher. Provide the verification trust snapshot independently from the release being checked. The plugin's signed `release.json` and this SDK repository's build definition have different purposes.

## Ask for the person's attention

Call `requestingAttention(_:)` on a `NotificationRequest` when a question, an approval, a finished task or a failure needs the person. The kind decides the urgency. Give each request a correlation ID of 1 to 128 bytes that is unique within your plugin, and a `NotificationTarget` that names the surface to open. Post the same ID again to replace the request. Call `NotificationsPort.withdraw(correlationID:by:)` once it is resolved, so that a stale notification disappears. The host must check the caller's identity, because a scope is only a claim. Requests without attention behave as before. [Attention tests](../packages/spi-kernel/Tests/SPIKernelTests/NotificationAttentionTests.swift) cover the plugin seam, ownership and older implementations.

## Create and link projects

Three ports in `SPIKernel` prepare a project for a host to register. Each lists every provider, then sends a request only to the one that a person picked. They check requests before sending them and replies before returning them.

- `ProjectSourcePort` lists project sources and their wizard steps, and creates or adopts a folder. With no source installed it offers the built-in local folder, which the host adopts itself.
- `ProjectTemplatePort` lists templates and returns their files as data. It refuses paths that leave the project, touch `.git` or collide on macOS. The host must still check for links in the folder when it writes the files.
- `SCMProviderPort` now also lists organizations, creates repositories and links remotes. A new repository is private unless the request says otherwise. The host must ask the person before it sends `createRepository`.

## Continue a reply after a restart

`ReplyResuming` in `WorkshopContracts` lets an Assistant plugin decide which cut-off replies continue after the host restarts. The plugin supplies a `ReplyResumingProvider`. The host opens it once, reports when replies start and end, and claims an offer before it sends anything, so that a crash cannot continue the same reply twice. `RecoveryReason` is a closed list with fixed messages, so nobody can send hidden text of their own. A message approves nothing. The host must still ask the person before any action that needs confirmation.
