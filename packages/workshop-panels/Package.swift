// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkshopPanels",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "WorkshopPanels",
            targets: ["WorkshopPanels"]
        )
    ],
    dependencies: [
        .package(path: "../ui-base"),
        .package(path: "../workshop-theme"),
        .package(path: "../workshop-ui"),
        .package(path: "../workshop-contracts"),
    ],
    targets: [
        .target(
            name: "WorkshopPanels",
            dependencies: [
                .product(name: "UIBase", package: "ui-base"),
                .product(name: "WorkshopTheme", package: "workshop-theme"),
                .product(name: "WorkshopUI", package: "workshop-ui"),
                .product(name: "WorkshopContracts", package: "workshop-contracts"),
            ]
        ),
        .testTarget(
            name: "WorkshopPanelsTests",
            dependencies: [
                "WorkshopPanels",
                .product(name: "WorkshopUI", package: "workshop-ui"),
                .product(name: "WorkshopTheme", package: "workshop-theme"),
                .product(name: "WorkshopContracts", package: "workshop-contracts"),
                .product(name: "UIBase", package: "ui-base"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
