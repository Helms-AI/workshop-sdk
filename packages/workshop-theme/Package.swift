// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkshopTheme",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "WorkshopTheme",
            targets: ["WorkshopTheme"]
        )
    ],
    targets: [
        .target(
            name: "WorkshopTheme"
        ),
        .testTarget(
            name: "WorkshopThemeTests",
            dependencies: ["WorkshopTheme"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
