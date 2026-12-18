// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkshopKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WorkshopKit", targets: ["WorkshopKit"]),
        .library(name: "WorkshopMCP", targets: ["WorkshopMCP"]),
    ],
    dependencies: [
        .package(path: "../workshop-contracts"),
        .package(path: "../workshop-theme"),
    ],
    targets: [
        .target(
            name: "WorkshopKit",
            dependencies: [
                .product(name: "WorkshopContracts", package: "workshop-contracts"),
                .product(name: "WorkshopTheme", package: "workshop-theme"),
            ]
        ),
        .target(name: "WorkshopMCP"),
        .testTarget(
            name: "WorkshopKitTests",
            dependencies: [
                .product(name: "WorkshopContracts", package: "workshop-contracts"),
                "WorkshopKit",
            ]
        ),
        .testTarget(name: "WorkshopMCPTests", dependencies: ["WorkshopMCP"]),
    ],
    swiftLanguageModes: [.v6]
)
