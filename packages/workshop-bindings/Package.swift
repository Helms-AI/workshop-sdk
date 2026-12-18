// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkshopBindings",
    platforms: [.macOS(.v14)],
    products: [.library(name: "WorkshopBindings", targets: ["WorkshopBindings"])],
    dependencies: [
        .package(path: "../workshop-manifest"),
        .package(path: "../workshop-contracts"),
    ],
    targets: [
        .target(name: "WorkshopBindings", dependencies: [
            .product(name: "WorkshopManifest", package: "workshop-manifest"),
            .product(name: "WorkshopContracts", package: "workshop-contracts"),
        ]),
        .testTarget(name: "WorkshopBindingsTests", dependencies: [
            "WorkshopBindings",
            .product(name: "WorkshopManifest", package: "workshop-manifest"),
            .product(name: "WorkshopContracts", package: "workshop-contracts"),
        ], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
