// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkshopPanelsV4",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "WorkshopPanelsV4",
            targets: ["WorkshopPanelsV4"]
        )
    ],
    dependencies: [
        .package(path: "../ui-base"),
        .package(path: "../workshop-theme"),
        .package(path: "../workshop-ui"),
        .package(path: "../workshop-contracts"),
        .package(path: "../workshop-panels"),
    ],
    targets: [
        .target(
            name: "WorkshopPanelsV4",
            dependencies: [
                .product(name: "UIBase", package: "ui-base"),
                .product(name: "WorkshopTheme", package: "workshop-theme"),
                .product(name: "WorkshopUI", package: "workshop-ui"),
                .product(name: "WorkshopContracts", package: "workshop-contracts"),
                .product(name: "WorkshopPanels", package: "workshop-panels"),
            ]
        ),
        .testTarget(
            name: "WorkshopPanelsV4Tests",
            dependencies: [
                "WorkshopPanelsV4",
                .product(name: "WorkshopPanels", package: "workshop-panels"),
                .product(name: "WorkshopUI", package: "workshop-ui"),
                .product(name: "WorkshopTheme", package: "workshop-theme"),
                .product(name: "WorkshopContracts", package: "workshop-contracts"),
                .product(name: "UIBase", package: "ui-base"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
