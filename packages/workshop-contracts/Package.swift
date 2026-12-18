// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkshopContracts",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "WorkshopContracts",
            targets: ["WorkshopContracts"]
        )
    ],
    dependencies: [
        .package(path: "../workshop-theme")
    ],
    targets: [
        .target(
            name: "WorkshopContracts",
            dependencies: [
                .product(name: "WorkshopTheme", package: "workshop-theme")
            ]
        ),
        .testTarget(
            name: "WorkshopContractsTests",
            dependencies: ["WorkshopContracts", .product(name: "WorkshopTheme", package: "workshop-theme")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
