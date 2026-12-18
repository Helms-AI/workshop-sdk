// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkshopUI",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "WorkshopUI",
            targets: ["WorkshopUI"]
        )
    ],
    dependencies: [
        .package(path: "../ui-base"),
        .package(path: "../workshop-theme"),
    ],
    targets: [
        .target(
            name: "WorkshopUI",
            dependencies: [
                .product(name: "UIBase", package: "ui-base"),
                .product(name: "WorkshopTheme", package: "workshop-theme"),
            ]
        ),
        .testTarget(
            name: "WorkshopUITests",
            dependencies: [
                "WorkshopUI",
                .product(name: "UIBase", package: "ui-base"),
                .product(name: "WorkshopTheme", package: "workshop-theme"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
