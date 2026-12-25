# Compatibility and migration

| Input | Supported use |
| --- | --- |
| Swift tools 6.0 or newer within Swift 6, macOS 14+ | Source packages, Swift 6 language mode |
| Xcode 27.2, Apple silicon | Release validation, API extraction and coverage |
| ABI epoch 2 | Current source interface. Rebuild clients that link against an older epoch. |
| Earlier bundled SDK snapshots | Migrate source using the table below. Binary compatibility is not assumed. |
| Harness SPI 0.2 and panel channels 0.1–0.3 | Keep published IDs and operations as written. |

## Code block action in SDK 0.10.27

`WorkshopUI` adds `StreamCodeAction` and the view modifier `streamCodeAction(_:)`. An application uses them to add one button, such as Run, to the finished code blocks of a `StreamingReply`. Without the modifier, code blocks look and work as before. Existing calls need no changes.

The added members change the SDK-wide interface digest. Pin the verified 0.10.27 commit and use the interface digest from its signed `preview.json`. ABI epoch 2, the v2 manifest format and signed bindings are unchanged.

## Agency pages in SDK 0.10.26

`WorkshopPanels` adds the optional host protocol `AgencyPagesPluginHost`. Existing hosts and plugins need no changes.

The added member changes the SDK-wide interface digest. Pin the verified 0.10.26 commit and use the interface digest from its signed `preview.json`. ABI epoch 2, the v2 manifest format and signed bindings are unchanged.

## Agency feed in SDK 0.10.25

`WorkshopContracts` adds `AgencyFeed` with `AgencyClient`, `AgencyTicket` and their states. `WorkshopPanels` adds the optional host protocol `AgencyPluginHost`. Existing hosts and plugins need no changes.

The added members change the SDK-wide interface digest. Pin the verified 0.10.25 commit and use the interface digest from its signed `preview.json`. ABI epoch 2, the v2 manifest format and signed bindings are unchanged.

## Transcript views in SDK 0.10.24

`WorkshopUI` adds `ToolRunView`, `ToolStepRow`, `TranscriptMarker` and `RequestCard`, with the values they draw: `ToolRun`, `ToolStep` and `RequestPrompt`. Existing calls need no changes.

The added members change the SDK-wide interface digest. Pin the verified 0.10.24 commit and use the interface digest from its signed `preview.json`. ABI epoch 2, the v2 manifest format and signed bindings are unchanged.

## Workshop themes in SDK 0.10.23

`ThemeTokens` adds two themes, `workshopDay` and `workshopNight`, and 40 members: 33 colors, three radii, one size and three durations. `ThemeTokens.all` now has six themes. In the four earlier themes, each new color, radius and duration takes the value of an existing role and `blurPanel` is 0, so their look does not change. Existing calls need no changes. A `ThemeTokens` value saved as JSON by an earlier release lacks the new members and does not decode. Save the theme's ID instead.

Three of the colors, `request`, `requestFill` and `onRequest`, belong to cards that ask the person for approval or an answer. Apply `requestColors()` to such a card, and its primary button takes them. In the four earlier themes they equal the accent colors.

The release also adds plugin connections: the data types `WorkFeed`, `WorkFeedItem`, `WorkItemID` and `SharedViewRole`, and the protocols `PluginConnectionsHost` and `SharedPluginSurfaces`. The layout connection adds `WorkbenchLayout`, `WorkbenchPlace`, `WorkbenchTitleBar`, `WorkbenchEdge`, `LayoutPluginHost` and `LayoutPluginSurfaces`. All of these protocols are optional. Existing hosts and plugins compile and run unchanged.

The added members change the SDK-wide interface digest. Pin the verified 0.10.23 commit and use the interface digest from its signed `preview.json`. ABI epoch 2, the v2 manifest format and signed bindings are unchanged.

## Transcript following in SDK 0.10.4

`FollowingScrollView` stays pinned to the newest content until the reader scrolls. Only reader input releases the pin. Layout growth and programmatic position changes no longer release it. `ScrollFollowState` adds the reader-intent members `readerScrolled(movedUp:distanceFromBottom:)`, `positionChanged(distanceFromBottom:)`, `layoutChanged(grew:distanceFromBottom:)`, `release()`, `distanceFromBottom` and `slack`. Existing calls need no changes.

The added members change the SDK-wide interface digest. Pin the verified 0.10.4 commit and use the interface digest from its signed `preview.json`. ABI epoch 2, the v2 manifest format and signed bindings are unchanged.

## Dock layouts in SDK 0.10.3

Both `DockableWorkspaceHost` initializers from 0.10.1 remain available, including the overload with a `floating:` builder. Existing calls and references to their full Swift names need no changes. To use multiple tabs on an edge, pass the corresponding `leadingEdgeTabs`, `trailingEdgeTabs` or `bottomEdgeTabs` argument. The tab selection callbacks remain optional.

If you tested an earlier 0.10.2 build, check the resolved commit. The initial candidate lacked the two original initializer names. Pin the verified 0.10.3 commit and use the interface digest from its signed `preview.json`. ABI epoch 2, the v2 manifest format and signed bindings are unchanged.

## From SDK 0.9.1

The [signed bindings extension](Bindings.md) is optional. Applications using only the existing nine libraries can keep their dependency list. The v2 manifest reader, CLI and signed release format are unchanged. The added product changes the SDK-wide interface digest and retains ABI epoch 2. Read the digest from the verified release's `preview.json`. Review and pin each supported SDK digest separately. A matching ABI alone does not approve a new digest.

For rollback, restore the previous lockfile and verified SDK archive. Disable contributions that depend on the extension when the reader cannot verify them. Keep approved binding pins alongside the associated release pin for later revalidation.

## Earlier bundled snapshots

Earlier bundled snapshots had inconsistent version stamps and no standalone supported Git tag. The initial compatibility report establishes a public baseline. Existing installations can keep their original bundled versions.

| Previous dependency | Migration |
| --- | --- |
| Local library directories or hidden linker flags | Use one root package and the same module names. Read the archive name and preview products from `preview.json`. |
| Live transport, home or workspace discovery, polling and provider process helpers | Inject `SpiContainer(providers:pins:transport:)`. Keep configuration, binding and execution in the product. Empty catalogs have no ambient providers. |
| Shared registries, receipts, trust tiers, data erasure or process management | Keep authority in the product. Pass a scoped protocol implementation and immutable values. Supply supported contracts to `HostContractCatalog` explicitly. |
| Concrete providers and service-specific MCP tools | Supply a typed handler to `AuthoringTool`. Each `AuthoringServer` owns its session. |
| System clipboard access | Inject `ClipboardWriting` or `SystemClipboard(write:)`. The default copy control is unavailable. |
| Absolute component source paths | Use the module-qualified file ID for inspection. |
| Legacy draft catalogs | Rebuild from the original typed output or text recipe and revision. New catalogs use “Workshop project”. |
| Legacy plugin builder | `WorkshopPluginBuilder.validateManifest` only lints a workshop-plugin@1 declaration. Rebuild artifacts and attest them separately. |

Compatibility names such as `@helms-ai/ade-harness@1`, `@helms-ai/ade-harness@2` and `ade/harness@1.0` carry their original spelling. Do not convert a host identifier into a public channel by stripping its version.

For an existing provider, replace discovery with an explicit catalog.

```swift
import SPIKernel

func lookup(_ providers: [SpiProviderDescriptor], using transport: any SpiTransport) -> SpiSelectionPlan {
    let catalog = SpiContainer(providers: providers, transport: transport)
    return catalog.resolve(contract: "@helms-ai/ade-harness@2", contractRange: "^2.0.0")
}
```
