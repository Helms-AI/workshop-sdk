# Workshop SDK

Build Swift panels, SPI providers and command contributions on macOS without installing Workshop. The SDK has no external SwiftPM dependencies. A client supplies its own transport and state.

## Add the SDK

Target macOS 14 or newer in a Swift 6 package. Use one exact dependency at the repository root and choose the products your target imports.

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Reviews",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/Helms-AI/workshop-sdk.git", exact: "0.10.17")
    ],
    targets: [
        .executableTarget(name: "Reviews", dependencies: [
            .product(name: "WorkshopContracts", package: "workshop-sdk"),
            .product(name: "WorkshopKit", package: "workshop-sdk")
        ])
    ],
    swiftLanguageModes: [.v6]
)
```

Save this as `Sources/Reviews/main.swift` and run `swift run Reviews`.

```swift
import WorkshopContracts
import WorkshopKit

let summary = try Panel.build(revision: 1, root: Panel.label("summary", "Two open reviews"))
print(summary.contract, summary.valid)
```

Commit your application's `Package.resolved` to retain the exact source revision. For a commit pin, use `.package(url: …, revision: "<verified commit>")` in place of the version requirement.

## Validate a plugin

Use the `WorkshopManifest` library or run `swift run workshop-manifest validate path/to/workshop-plugin.json` from the SDK directory. The [manifest guide](packages/workshop-manifest/README.md) covers signing, verification and migration.

## Bind actions and panels

Add the optional `WorkshopBindings` library to sign and verify explicit routes from actions to provider operations and from stages to declarative panels. The [binding guide](Documentation/Bindings.md) includes a runnable Swift example. Existing v2 declarations and release files stay unchanged.

## Work offline

Download the SDK zip and `SHA256SUMS` from the [same release](https://github.com/Helms-AI/workshop-sdk/releases). Verify the signed provenance while connected. Once the archive is verified, the compiler and SDK are sufficient.

```sh
gh attestation verify workshop-sdk-*.zip --repo Helms-AI/workshop-sdk
grep '  workshop-sdk-.*\.zip$' SHA256SUMS | shasum -a 256 -c -
unzip workshop-sdk-*.zip
cd workshop-sdk
swift run --package-path Examples PanelExample
swift run --package-path Examples ProviderExample
swift run --package-path Examples CommandExample
```

For your own project, change the dependency to `.package(name: "workshop-sdk", path: "/path/to/workshop-sdk")`. The explicit name works even when the containing directory is renamed. Link the same products in both forms.

[API guide](Documentation/API.md) · [Migration and compatibility](Documentation/Migration.md) · [Release and recovery](Documentation/Releases.md) · [MIT license](LICENSE)
