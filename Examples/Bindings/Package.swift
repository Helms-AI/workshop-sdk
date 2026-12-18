// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BindingConsumer",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "workshop-sdk", path: "../..")],
    targets: [
        .executableTarget(name: "BindingsExample", dependencies: [
            .product(name: "WorkshopBindings", package: "workshop-sdk"),
            .product(name: "WorkshopManifest", package: "workshop-sdk"),
            .product(name: "WorkshopContracts", package: "workshop-sdk"),
        ])
    ],
    swiftLanguageModes: [.v6]
)
