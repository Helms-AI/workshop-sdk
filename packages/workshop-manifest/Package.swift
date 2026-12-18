// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkshopManifest",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WorkshopManifest", targets: ["WorkshopManifest"]),
        .executable(name: "workshop-manifest", targets: ["ManifestCLI"])
    ],
    targets: [
        .target(name: "WorkshopManifest"),
        .executableTarget(name: "ManifestCLI", dependencies: ["WorkshopManifest"]),
        .testTarget(
            name: "WorkshopManifestTests",
            dependencies: ["WorkshopManifest"],
            resources: [.copy("Fixtures")]
        )
    ],
    swiftLanguageModes: [.v6]
)
